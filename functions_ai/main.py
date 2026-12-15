""""My character" generation for Dear Darling.

The app files `myCharacterJobs/{jobId}` with the cropped photo (the person
only) and how it pays: `monthly` (subscribers, once per subscription
renewal period) or `seeds` (10 sunflower seeds). This function charges,
runs the tested pipeline from tool/outfit_lab (lab_core.py is a copy of
it), stores the finished 640x640 PNG, lists it in
`myCharacters/{characterId}` and pushes the result. The photo is deleted
from the job either way and is never written anywhere else. Payment is
checked before drawing but taken only after the finished picture is
stored, so a failed generation costs the user nothing.
"""
import base64
import io
import os
import secrets
import string
import urllib.parse
import urllib.request
import json
from datetime import datetime, timedelta, timezone

from firebase_admin import firestore, initialize_app, messaging, storage
from firebase_admin import functions as admin_functions
from firebase_functions import firestore_fn, https_fn, options, tasks_fn
from firebase_functions.params import SecretParam
from PIL import Image, ImageOps

os.environ.setdefault('OUTFIT_WORK', os.path.join(os.path.dirname(__file__), 'assets'))
import lab_core as lab  # noqa: E402  (needs OUTFIT_WORK first)
import seeds  # noqa: E402

BUCKET = 'dearly-cf730.firebasestorage.app'
initialize_app(options={'storageBucket': BUCKET})

RUNWARE_API_KEY = SecretParam('RUNWARE_API_KEY')
REVENUECAT_SECRET_KEY = SecretParam('REVENUECAT_SECRET_KEY')

SEED_COST = 10
MONTHLY_FREE = 1
# TESTING ONLY: True makes every generation free (nothing is charged or
# refunded). Keep False in production; the app has a matching switch
# (MyCharacterController.freeTest).
FREE_TEST = False
# RevenueCat entitlements that mean "subscribed": Android, App Store.
ENTITLEMENTS = ('premium', 'dearly_pro')
MONTHLY_PRODUCT = 'premium_monthly'  # store product id of the monthly plan
KST = timezone(timedelta(hours=9))


class Rejected(Exception):
    def __init__(self, code):
        super().__init__(code)
        self.code = code


def _calendar_month():
    """Legacy quota key (YYYY-MM in KST); only used to carry old uses over."""
    return datetime.now(KST).strftime('%Y-%m')


def _fetch_subscriber(uid):
    req = urllib.request.Request(
        f'https://api.revenuecat.com/v1/subscribers/{urllib.parse.quote(uid)}',
        headers={'Authorization': f'Bearer {REVENUECAT_SECRET_KEY.value}'})
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.loads(r.read()).get('subscriber', {})


def _active_period(sub):
    """Active subscription period key = RevenueCat entitlement purchase_date
    (updates on each renewal). Returns (active, period_key)."""
    now = datetime.now(timezone.utc)
    for name in ENTITLEMENTS:
        ent = (sub.get('entitlements') or {}).get(name)
        if not ent:
            continue
        exp = ent.get('expires_date')
        active = exp is None or datetime.fromisoformat(
            exp.replace('Z', '+00:00')) > now
        if not active:
            continue
        period = ent.get('purchase_date') or exp
        if period:
            return True, period
        return True, name
    # The monthly plan itself, as the app also checks: on Google Play the
    # product can be active with no entitlement attached in RevenueCat (it
    # is reported as "premium_monthly" or "premium_monthly:<base plan>").
    for product, row in (sub.get('subscriptions') or {}).items():
        if not product.split(':')[0].startswith(MONTHLY_PRODUCT):
            continue
        if row.get('refunded_at'):
            continue
        exp = row.get('expires_date')
        active = exp is None or datetime.fromisoformat(
            exp.replace('Z', '+00:00')) > now
        if active:
            return True, row.get('purchase_date') or exp or product
    return False, None


def _quota_used(db, uid, period):
    """Uses for this billing period. New docs: {period, used}. Old docs had
    calendar YYYY-MM counters — carry that count into the current period once."""
    ref = db.collection('myCharacterQuota').document(uid)
    doc = ref.get().to_dict() or {}
    if doc.get('period') == period:
        return int(doc.get('used') or 0)
    carried = int(doc.get(_calendar_month()) or 0)
    if carried:
        ref.set({'period': period, 'used': carried}, merge=True)
        return carried
    return 0


def _check(db, uid, pay, period):
    """Before drawing: can this request be paid? Nothing is taken yet (the
    charge comes only after the finished picture is stored). Raises Rejected.
    For monthly pay, [period] must already be the active billing period key."""
    if FREE_TEST:
        return
    if pay == 'monthly':
        if not period:
            raise Rejected('not_subscribed')
        if _quota_used(db, uid, period) >= MONTHLY_FREE:
            raise Rejected('monthly_used')
    else:
        snap = seeds.wallet_ref(db, uid).get()
        if snap.exists:
            balance = int((snap.to_dict() or {}).get('balance') or 0)
        else:  # wallet not opened yet: its opening balance is the old field
            balance = int((db.collection('users').document(uid).get().to_dict() or {}).get('sunflowerSeeds') or 0)
        if balance < SEED_COST:
            raise Rejected('not_enough_seeds')


def _charge_done(db, uid, pay, period):
    """After the picture is stored: takes the period use or the seeds. One
    generation per user runs at a time (the lock), so what _check saw still
    holds; if seeds were spent elsewhere meanwhile, what is left is taken."""
    if FREE_TEST:
        return
    if pay == 'monthly':
        if not period:
            return
        ref = db.collection('myCharacterQuota').document(uid)

        @firestore.transactional
        def run(tx):
            data = ref.get(transaction=tx).to_dict() or {}
            if data.get('period') == period:
                tx.set(ref, {'period': period, 'used': firestore.Increment(1)},
                       merge=True)
            else:
                tx.set(ref, {'period': period, 'used': 1}, merge=True)

        run(db.transaction())
    else:
        seeds.take_upto(db, uid, SEED_COST)


# One generation at a time per user: a second request while one is drawing
# is turned away (it would pass the check before the first one is paid).
LOCK_MINUTES = 60  # covers time waiting in line plus drawing


def _lock(tx, db, uid, job_id):
    ref = db.collection('myCharacterLocks').document(uid)
    cur = ref.get(transaction=tx).to_dict() or {}
    at = cur.get('at')
    if cur.get('jobId') not in (None, job_id) and at is not None \
            and datetime.now(timezone.utc) - at < timedelta(minutes=LOCK_MINUTES):
        return False
    tx.set(ref, {'jobId': job_id, 'at': datetime.now(timezone.utc)})
    return True


def _unlock(db, uid, job_id):
    ref = db.collection('myCharacterLocks').document(uid)

    @firestore.transactional
    def run(tx):
        if (ref.get(transaction=tx).to_dict() or {}).get('jobId') == job_id:
            tx.delete(ref)
    try:
        run(db.transaction())
    except Exception as e:  # noqa: BLE001  (it expires by itself)
        print('unlock failed', e)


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


# Why a generation failed, as the app and the push explain it.
#   photo_blocked: the AI service refused the photo (its safety rules)
#   photo_unreadable: the photo could not be opened
#   drawing: the drawing came out wrong (our own checks), try again
#   server: anything else (network, service down)
_BLOCKED_WORDS = ('safety', 'moderation', 'nsfw', 'prohibited', 'blocked', 'policy',
                  'inappropriate', 'content filter', 'sensitive', 'violat', 'unsafe')


def _failure_reason(e):
    text = str(e).lower()
    if any(w in text for w in _BLOCKED_WORDS):
        return 'photo_blocked'
    if isinstance(e, (OSError, ValueError)) and ('image' in text or 'identify' in text):
        return 'photo_unreadable'
    if 'changed the height' in text:
        return 'drawing'
    return 'server'


_PUSH_TEXT = {
    'ko': {
        'done': ('내 햄찌가 완성됐어요', '상점 > 내 햄찌에서 확인해 보세요 💙'),
        'photo_blocked': ('햄찌를 만들지 못했어요', '이 사진은 AI 안전 기준에 걸려 쓸 수 없어요. 다른 사진으로 해 주세요. 해씨나 무료 생성 횟수는 차감되지 않았어요'),
        'photo_unreadable': ('햄찌를 만들지 못했어요', '사진을 읽지 못했어요. 다른 사진으로 해 주세요. 해씨나 무료 생성 횟수는 차감되지 않았어요'),
        'drawing': ('햄찌를 만들지 못했어요', '그림이 잘 나오지 않았어요. 다시 시도해 주세요. 해씨나 무료 생성 횟수는 차감되지 않았어요'),
        'server': ('햄찌를 만들지 못했어요', '잠시 문제가 있었어요. 다시 시도해 주세요. 해씨나 무료 생성 횟수는 차감되지 않았어요'),
    },
    'en': {
        'done': ('Your hamster is ready', 'See it in Shop > Mine 💙'),
        'photo_blocked': ("Couldn't make your hamster", "This photo didn't pass the AI service's safety rules. Try another one. No seeds or free creations were used"),
        'photo_unreadable': ("Couldn't make your hamster", "We couldn't read the photo. Try another one. No seeds or free creations were used"),
        'drawing': ("Couldn't make your hamster", "The drawing didn't come out right. Please try again. No seeds or free creations were used"),
        'server': ("Couldn't make your hamster", "Something went wrong for a moment. Please try again. No seeds or free creations were used"),
    },
    'ja': {
        'done': ('ハムスターができました', 'ショップ > マイキャラで確認してください 💙'),
        'photo_blocked': ('ハムスターを作成できませんでした', 'この写真はAIの安全基準により使えません。別の写真でお試しください。種や無料作成の回数は消費されていません'),
        'photo_unreadable': ('ハムスターを作成できませんでした', '写真を読み込めませんでした。別の写真でお試しください。種や無料作成の回数は消費されていません'),
        'drawing': ('ハムスターを作成できませんでした', 'うまく描けませんでした。もう一度お試しください。種や無料作成の回数は消費されていません'),
        'server': ('ハムスターを作成できませんでした', '一時的な問題が起きました。もう一度お試しください。種や無料作成の回数は消費されていません'),
    },
}


def _push(db, uid, kind, extra):
    user = db.collection('users').document(uid).get().to_dict() or {}
    texts = _PUSH_TEXT.get(user.get('locale')) or _PUSH_TEXT['ko']
    key = 'done' if kind == 'my_character_done' else extra.get('reason', 'server')
    title, body = texts.get(key) or texts['server']
    tokens = _tokens(user)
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
    # Phone photos are often stored sideways with an EXIF "rotate" tag. The
    # app shows them upright and the box is drawn on that, so turn the pixels
    # upright first; otherwise the box lands on the wrong part, sideways.
    img = ImageOps.exif_transpose(img)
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


# How many pictures are drawn at the same time, across all users. More
# requests wait in the Cloud Tasks queue (status 'queued') and start as soon
# as a slot frees up, in order. Raise in steps of 50 as usage grows.
DRAW_AT_ONCE = 50
DRAW_TIMEOUT = 540


@firestore_fn.on_document_created(
    document='myCharacterJobs/{jobId}',
    secrets=[REVENUECAT_SECRET_KEY],
    memory=options.MemoryOption.MB_512,
    timeout_sec=60,
    max_instances=50,
)
def make_my_character(event: firestore_fn.Event[firestore_fn.DocumentSnapshot | None]) -> None:
    """A new request: one per user at a time, checked (nothing taken yet),
    then put in line for drawing."""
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
            return 'skip'
        if uid and not _lock(tx, db, uid, ref.id):
            tx.update(ref, {'status': 'rejected', 'reason': 'busy', 'photo': firestore.DELETE_FIELD,
                            'finishedAt': firestore.SERVER_TIMESTAMP})
            return 'busy'
        tx.update(ref, {'status': 'charging'})
        return 'go'
    if claim(db.transaction()) != 'go':
        return

    period = None
    try:
        if not uid or pay not in ('monthly', 'seeds') or not photo:
            raise Rejected('bad_request')
        if pay == 'monthly' and not FREE_TEST:
            active, period = _active_period(_fetch_subscriber(uid))
            if not active or not period:
                raise Rejected('not_subscribed')
        _check(db, uid, pay, period)
    except Rejected as r:
        ref.update({'status': 'rejected', 'reason': r.code, 'photo': firestore.DELETE_FIELD,
                    'finishedAt': firestore.SERVER_TIMESTAMP})
        _unlock(db, uid, ref.id)
        return
    except Exception as e:
        ref.update({'status': 'rejected', 'reason': 'check_failed', 'error': str(e)[:300],
                    'photo': firestore.DELETE_FIELD, 'finishedAt': firestore.SERVER_TIMESTAMP})
        _unlock(db, uid, ref.id)
        return

    queued = {'status': 'queued', 'queuedAt': firestore.SERVER_TIMESTAMP}
    if period:
        queued['period'] = period
    ref.update(queued)
    try:
        # Task functions read the request body's 'data' field.
        admin_functions.task_queue('drawmycharacter').enqueue({'data': {'jobId': ref.id}})
    except Exception as e:
        print(f'enqueue {ref.id}: {e}')
        ref.update({'status': 'failed', 'reason': 'server', 'error': f'enqueue: {e}'[:300],
                    'photo': firestore.DELETE_FIELD, 'finishedAt': firestore.SERVER_TIMESTAMP})
        _push(db, uid, 'my_character_failed', {'jobId': ref.id, 'reason': 'server'})
        _unlock(db, uid, ref.id)


@tasks_fn.on_task_dispatched(
    retry_config=options.RetryConfig(max_attempts=3, min_backoff_seconds=10),
    rate_limits=options.RateLimits(max_concurrent_dispatches=DRAW_AT_ONCE),
    secrets=[RUNWARE_API_KEY],
    memory=options.MemoryOption.GB_1,
    timeout_sec=DRAW_TIMEOUT,
    max_instances=DRAW_AT_ONCE,
)
def drawmycharacter(req: tasks_fn.CallableRequest) -> None:
    """Draws one queued request, stores it, and only then charges."""
    job_id = (req.data or {}).get('jobId')
    if not job_id:
        return
    db = firestore.client()
    ref = db.collection('myCharacterJobs').document(job_id)

    # Only a queued job starts. A retry of a run that died mid-way (the
    # instance was stopped) finds it 'running' for too long: close it.
    @firestore.transactional
    def start(tx):
        cur = ref.get(transaction=tx).to_dict() or {}
        status = cur.get('status')
        if status == 'queued':
            tx.update(ref, {'status': 'running', 'startedAt': firestore.SERVER_TIMESTAMP})
            return 'go', cur
        started = cur.get('startedAt')
        if status == 'running' and started is not None and \
                datetime.now(timezone.utc) - started > timedelta(seconds=DRAW_TIMEOUT + 30):
            tx.update(ref, {'status': 'failed', 'reason': 'server', 'error': 'run stopped',
                            'photo': firestore.DELETE_FIELD, 'finishedAt': firestore.SERVER_TIMESTAMP})
            return 'stale', cur
        return 'skip', cur
    state, job = start(db.transaction())
    uid, pay = job.get('uid'), job.get('pay')
    # New jobs store period; in-flight ones may still have month (YYYY-MM).
    period = job.get('period') or job.get('month')
    if state == 'stale':
        _push(db, uid, 'my_character_failed', {'jobId': job_id, 'reason': 'server'})
        _unlock(db, uid, job_id)
        return
    if state != 'go':
        return

    try:
        os.environ['RUNWARE_API_KEY'] = RUNWARE_API_KEY.value
        image, log = lab.generate(_cropped(bytes(job.get('photo')), job.get('crop')))
        buf = io.BytesIO()
        image.save(buf, format='PNG', optimize=True)
        character_id = _new_character_id()
        url = _upload(uid, character_id, buf.getvalue())
        # The picture is fully drawn and stored: only now is it paid for.
        _charge_done(db, uid, pay, period)
        db.collection('myCharacters').document(character_id).set({
            'uid': uid, 'url': url, 'jobId': job_id,
            'createdAt': firestore.SERVER_TIMESTAMP,
        })
        ref.update({'status': 'done', 'characterId': character_id, 'url': url,
                    'costUsd': log.get('total_usd'), 'glasses': log.get('glasses'),
                    'photo': firestore.DELETE_FIELD, 'finishedAt': firestore.SERVER_TIMESTAMP})
        _push(db, uid, 'my_character_done', {'characterId': character_id, 'jobId': job_id})
    except Exception as e:
        # Nothing was taken: the charge only happens after the picture is
        # stored, and a failure before that never reaches it.
        reason = _failure_reason(e)
        ref.update({'status': 'failed', 'reason': reason, 'error': str(e)[:300],
                    'photo': firestore.DELETE_FIELD, 'finishedAt': firestore.SERVER_TIMESTAMP})
        _push(db, uid, 'my_character_failed', {'jobId': job_id, 'reason': reason})
    finally:
        _unlock(db, uid, job_id)


# ------------------------------------------------------------ sunflower seeds
def _caller(req):
    if req.auth is None:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAUTHENTICATED, 'sign in first')
    return req.auth.uid


def _wallet_reply(w):
    return {'balance': w['balance'], 'unlocked': w['unlocked']}


@https_fn.on_call(secrets=[REVENUECAT_SECRET_KEY], max_instances=20)
def seeds_sync(req: https_fn.CallableRequest) -> dict:
    """Credits store purchases RevenueCat confirms and returns the wallet.
    The app calls it after a purchase and whenever it wants the balance."""
    uid = _caller(req)
    try:
        return _wallet_reply(seeds.sync(firestore.client(), uid, REVENUECAT_SECRET_KEY.value))
    except Exception as e:  # noqa: BLE001
        print(f'seeds_sync {uid}: {e}')
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAVAILABLE, 'try again')


@https_fn.on_call(max_instances=20)
def seeds_buy_character(req: https_fn.CallableRequest) -> dict:
    """Spends seeds on one shop character ({characterId})."""
    uid = _caller(req)
    character_id = (req.data or {}).get('characterId')
    try:
        return _wallet_reply(seeds.buy_character(firestore.client(), uid, character_id))
    except seeds.SeedError as e:
        code = (https_fn.FunctionsErrorCode.FAILED_PRECONDITION if e.code == 'insufficient'
                else https_fn.FunctionsErrorCode.INVALID_ARGUMENT)
        raise https_fn.HttpsError(code, e.code)


# ------------------------------------------------------------- hand edits
def _to_grid(img):
    """640x640 (or 160x160) picture -> the 160-cell grid, one pixel per cell
    (the centre of each 4x4 block), alpha either fully on or off."""
    img = img.convert('RGBA')
    if img.size != (lab.GRID, lab.GRID):
        img = img.resize((lab.GRID, lab.GRID), Image.NEAREST)
    px = img.load()
    for y in range(lab.GRID):
        for x in range(lab.GRID):
            c = px[x, y]
            px[x, y] = c[:3] + (255,) if c[3] >= 128 else (0, 0, 0, 0)
    return img


def apply_edit_locks(current, edited, keep):
    """The edit, except what may not change: the face and ears (the locked
    cells keep the current picture, glasses included) and the height (no
    cell above the current top row or below the current bottom row)."""
    out = edited.copy()
    op, cp, kp = out.load(), current.load(), keep.load()
    box = current.getchannel('A').getbbox()
    top, bottom = (box[1], box[3]) if box else (0, lab.GRID)
    for y in range(lab.GRID):
        for x in range(lab.GRID):
            if kp[x, y]:
                op[x, y] = cp[x, y]
            elif y < top or y >= bottom:
                op[x, y] = (0, 0, 0, 0)
    return out


@https_fn.on_call(max_instances=20, memory=options.MemoryOption.MB_512)
def edit_my_character(req: https_fn.CallableRequest) -> dict:
    """Saves the owner's hand edit of one of their photo characters
    ({characterId, png: base64 of the 160x160 grid}). Returns the new url;
    every phone sees the url change and downloads the new picture."""
    uid = _caller(req)
    data = req.data or {}
    character_id = data.get('characterId')
    if not isinstance(character_id, str) or not character_id.startswith('my_'):
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, 'character')
    raw = data.get('png')
    if not isinstance(raw, str) or len(raw) > 400_000:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, 'png')
    db = firestore.client()
    ref = db.collection('myCharacters').document(character_id)
    doc = ref.get()
    if not doc.exists or (doc.to_dict() or {}).get('uid') != uid:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.PERMISSION_DENIED, 'not yours')
    try:
        edited = _to_grid(Image.open(io.BytesIO(base64.b64decode(raw))))
        blob = storage.bucket().blob(f'myCharacters/{uid}/{character_id}.png')
        current = _to_grid(Image.open(io.BytesIO(blob.download_as_bytes())))
    except Exception as e:  # noqa: BLE001
        print(f'edit_my_character {uid} {character_id}: {e}')
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, 'png')
    keep = Image.open(os.path.join(os.environ['OUTFIT_WORK'], 'keep_grid.png')).convert('L')
    final = apply_edit_locks(current, edited, keep)
    buf = io.BytesIO()
    lab.grid_to_640(final).save(buf, format='PNG', optimize=True)
    url = _upload(uid, character_id, buf.getvalue())
    ref.update({'url': url, 'editedAt': firestore.SERVER_TIMESTAMP})
    return {'url': url}
