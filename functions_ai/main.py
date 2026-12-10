""""My character" generation for Dear Darling.

The app files `myCharacterJobs/{jobId}` with the cropped photo (the person
only) and how it pays: `monthly` (subscribers, once a month) or `seeds`
(6 sunflower seeds). This function charges, runs the tested pipeline from
tool/outfit_lab (lab_core.py is a copy of it), stores the finished 640x640
PNG, lists it in `myCharacters/{characterId}` and pushes the result. The
photo is deleted from the job either way and is never written anywhere else.
A failed generation gives the seeds or the monthly use back.
"""
import io
import os
import secrets
import string
import urllib.parse
import urllib.request
import json
from datetime import datetime, timedelta, timezone

from firebase_admin import firestore, initialize_app, messaging, storage
from firebase_functions import firestore_fn, options
from firebase_functions.params import SecretParam
from PIL import Image

os.environ.setdefault('OUTFIT_WORK', os.path.join(os.path.dirname(__file__), 'assets'))
import lab_core as lab  # noqa: E402  (needs OUTFIT_WORK first)

BUCKET = 'dearly-cf730.firebasestorage.app'
initialize_app(options={'storageBucket': BUCKET})

RUNWARE_API_KEY = SecretParam('RUNWARE_API_KEY')
REVENUECAT_SECRET_KEY = SecretParam('REVENUECAT_SECRET_KEY')

SEED_COST = 6
MONTHLY_FREE = 1
# TESTING ONLY: True makes every generation free (nothing is charged or
# refunded). Set back to False and redeploy before the feature ships;
# the app has a matching switch (MyCharacterController.freeTest).
FREE_TEST = True
# RevenueCat entitlements that mean "subscribed": Android, App Store.
ENTITLEMENTS = ('premium', 'dearly_pro')
KST = timezone(timedelta(hours=9))


class Rejected(Exception):
    def __init__(self, code):
        super().__init__(code)
        self.code = code


def _month():
    return datetime.now(KST).strftime('%Y-%m')


def _subscribed(uid):
    req = urllib.request.Request(
        f'https://api.revenuecat.com/v1/subscribers/{urllib.parse.quote(uid)}',
        headers={'Authorization': f'Bearer {REVENUECAT_SECRET_KEY.value}'})
    with urllib.request.urlopen(req, timeout=20) as r:
        sub = json.loads(r.read()).get('subscriber', {})
    now = datetime.now(timezone.utc)
    for name in ENTITLEMENTS:
        ent = (sub.get('entitlements') or {}).get(name)
        if not ent:
            continue
        exp = ent.get('expires_date')
        if exp is None:
            return True
        if datetime.fromisoformat(exp.replace('Z', '+00:00')) > now:
            return True
    return False


def _charge(db, uid, pay, month):
    """Takes the monthly use or the seeds, or raises Rejected."""
    if FREE_TEST:
        return
    if pay == 'monthly':
        if not _subscribed(uid):
            raise Rejected('not_subscribed')
        ref = db.collection('myCharacterQuota').document(uid)

        @firestore.transactional
        def take(tx):
            used = ((ref.get(transaction=tx).to_dict() or {}).get(month) or 0)
            if used >= MONTHLY_FREE:
                raise Rejected('monthly_used')
            tx.set(ref, {month: used + 1}, merge=True)
        take(db.transaction())
    else:
        ref = db.collection('users').document(uid)

        @firestore.transactional
        def take(tx):
            bal = int((ref.get(transaction=tx).to_dict() or {}).get('sunflowerSeeds') or 0)
            if bal < SEED_COST:
                raise Rejected('not_enough_seeds')
            tx.set(ref, {'sunflowerSeeds': bal - SEED_COST, 'updatedAt': firestore.SERVER_TIMESTAMP}, merge=True)
        take(db.transaction())


def _refund(db, uid, pay, month):
    if FREE_TEST:
        return
    if pay == 'monthly':
        db.collection('myCharacterQuota').document(uid).set(
            {month: firestore.Increment(-1)}, merge=True)
    else:
        db.collection('users').document(uid).set(
            {'sunflowerSeeds': firestore.Increment(SEED_COST), 'updatedAt': firestore.SERVER_TIMESTAMP},
            merge=True)


def _upload(uid, character_id, png):
    token = secrets.token_hex(16)
    path = f'myCharacters/{uid}/{character_id}.png'
    blob = storage.bucket().blob(path)
    blob.metadata = {'firebaseStorageDownloadTokens': token}
    blob.upload_from_string(png, content_type='image/png')
    return (f'https://firebasestorage.googleapis.com/v0/b/{BUCKET}/o/'
            f'{urllib.parse.quote(path, safe="")}?alt=media&token={token}')


def _tokens(user):
    tokens = {t for t in (user.get('fcmDevices') or {}).values() if isinstance(t, str) and t}
    tokens |= {t for t, on in (user.get('fcmTokens') or {}).items() if on}
    return list(tokens)


def _push(db, uid, kind, extra):
    texts = {
        'my_character_done': ('내 햄찌가 완성됐어요', '상점 > 내 캐릭터에서 확인해 보세요'),
        'my_character_failed': ('햄찌를 만들지 못했어요', '사용한 해씨나 이번 달 생성 횟수는 돌려드렸어요. 다시 시도해 주세요'),
    }
    title, body = texts[kind]
    tokens = _tokens(db.collection('users').document(uid).get().to_dict() or {})
    if not tokens:
        return
    message = messaging.MulticastMessage(
        tokens=tokens,
        data={'type': kind, 'title': title, 'body': body, **{k: str(v) for k, v in extra.items()}},
        # Android shows this one itself when the app is in the background
        # (the app's handler only knows room notices).
        notification=messaging.Notification(title=title, body=body),
        android=messaging.AndroidConfig(
            priority='high',
            notification=messaging.AndroidNotification(icon='ic_stat_notify', channel_id='together_widget')),
        apns=messaging.APNSConfig(
            headers={'apns-push-type': 'alert', 'apns-priority': '10'},
            payload=messaging.APNSPayload(aps=messaging.Aps(
                alert=messaging.ApsAlert(title=title, body=body), sound='default'))),
    )
    try:
        messaging.send_each_for_multicast(message)
    except Exception as e:  # a push problem never undoes a finished job
        print('push failed', e)


def _cropped(photo, crop):
    """The person box the user drew (0..1 of the photo); whole photo if
    missing or tiny."""
    img = Image.open(io.BytesIO(photo))
    img = img.convert('RGB')
    try:
        x, y, w, h = (float(crop[k]) for k in ('x', 'y', 'w', 'h'))
    except (TypeError, KeyError, ValueError):
        return img
    x, y = max(0.0, min(1.0, x)), max(0.0, min(1.0, y))
    w, h = max(0.0, min(1.0 - x, w)), max(0.0, min(1.0 - y, h))
    if w < 0.05 or h < 0.05:
        return img
    W, H = img.size
    return img.crop((round(x * W), round(y * H), round((x + w) * W), round((y + h) * H)))


def _new_character_id():
    alphabet = string.ascii_lowercase + string.digits
    return 'my_' + ''.join(secrets.choice(alphabet) for _ in range(16))


@firestore_fn.on_document_created(
    document='myCharacterJobs/{jobId}',
    secrets=[RUNWARE_API_KEY, REVENUECAT_SECRET_KEY],
    memory=options.MemoryOption.GB_1,
    timeout_sec=540,
    max_instances=10,
)
def make_my_character(event: firestore_fn.Event[firestore_fn.DocumentSnapshot | None]) -> None:
    snap = event.data
    if snap is None:
        return
    ref = snap.reference
    job = snap.to_dict() or {}
    uid, pay, photo = job.get('uid'), job.get('pay'), job.get('photo')
    db = firestore.client()

    # Run once even if the event is delivered twice.
    @firestore.transactional
    def claim(tx):
        cur = (ref.get(transaction=tx).to_dict() or {})
        if cur.get('status') != 'requested':
            return False
        tx.update(ref, {'status': 'charging'})
        return True
    if not claim(db.transaction()):
        return

    month = _month()
    try:
        if not uid or pay not in ('monthly', 'seeds') or not photo:
            raise Rejected('bad_request')
        _charge(db, uid, pay, month)
    except Rejected as r:
        ref.update({'status': 'rejected', 'reason': r.code, 'photo': firestore.DELETE_FIELD,
                    'finishedAt': firestore.SERVER_TIMESTAMP})
        return
    except Exception as e:
        ref.update({'status': 'rejected', 'reason': 'check_failed', 'error': str(e)[:300],
                    'photo': firestore.DELETE_FIELD, 'finishedAt': firestore.SERVER_TIMESTAMP})
        return

    ref.update({'status': 'running', 'month': month, 'startedAt': firestore.SERVER_TIMESTAMP})
    try:
        os.environ['RUNWARE_API_KEY'] = RUNWARE_API_KEY.value
        image, log = lab.generate(_cropped(bytes(photo), job.get('crop')))
        buf = io.BytesIO()
        image.save(buf, format='PNG', optimize=True)
        character_id = _new_character_id()
        url = _upload(uid, character_id, buf.getvalue())
        db.collection('myCharacters').document(character_id).set({
            'uid': uid, 'url': url, 'jobId': ref.id,
            'createdAt': firestore.SERVER_TIMESTAMP,
        })
        ref.update({'status': 'done', 'characterId': character_id, 'url': url,
                    'costUsd': log.get('total_usd'), 'glasses': log.get('glasses'),
                    'photo': firestore.DELETE_FIELD, 'finishedAt': firestore.SERVER_TIMESTAMP})
        _push(db, uid, 'my_character_done', {'characterId': character_id, 'jobId': ref.id})
    except Exception as e:
        _refund(db, uid, pay, month)
        ref.update({'status': 'failed', 'error': str(e)[:300], 'photo': firestore.DELETE_FIELD,
                    'finishedAt': firestore.SERVER_TIMESTAMP})
        _push(db, uid, 'my_character_failed', {'jobId': ref.id})
