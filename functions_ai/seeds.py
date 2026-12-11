"""Sunflower seeds, kept by the server only.

The balance lives in `seedWallets/{uid}`, which the app can read but never
write (firestore.rules). Seeds come in only from store purchases that
RevenueCat confirms for this account (the RevenueCat app user id is the
Firebase uid), and go out only through the server: a character unlock here,
a photo hamster in main.py.

A wallet is opened from the account's old, app-written fields
(`users/{uid}`: sunflowerSeeds, seedTransactions, seedUnlockedCharacters)
the first time it is needed. Those fields are frozen by the rules from the
same release on, so that copy is the last one the app could influence.
"""
import json
import re
import urllib.parse
import urllib.request

from firebase_admin import firestore

# Store product id -> seeds. Same ids on Google Play and the App Store.
PACKS = {'seeds_10': 10, 'seeds_20': 20}
CHARACTER_COST = 2

# Ids the seeds can open: shop characters, never a photo hamster, the
# default or the share-event reward.
_CHARACTER_ID = re.compile(r'^[A-Za-z0-9_-]{1,40}$')
_NOT_FOR_SALE = {'basic', 'bul', 'e1'}  # e1: share-event reward


class SeedError(Exception):
    def __init__(self, code):
        super().__init__(code)
        self.code = code


def wallet_ref(db, uid):
    return db.collection('seedWallets').document(uid)


def _read_list(value):
    return [v for v in value if isinstance(v, str) and v] if isinstance(value, list) else []


def _opened(tx, db, uid):
    """The wallet as a dict, created from the old fields when missing."""
    ref = wallet_ref(db, uid)
    snap = ref.get(transaction=tx)
    if snap.exists:
        data = snap.to_dict() or {}
        return {
            'balance': max(int(data.get('balance') or 0), 0),
            'counted': _read_list(data.get('counted')),
            'unlocked': _read_list(data.get('unlocked')),
        }
    old = db.collection('users').document(uid).get(transaction=tx).to_dict() or {}
    return {
        'balance': max(int(old.get('sunflowerSeeds') or 0), 0),
        'counted': _read_list(old.get('seedTransactions')),
        'unlocked': _read_list(old.get('seedUnlockedCharacters')),
    }


def _save(tx, db, uid, wallet):
    tx.set(wallet_ref(db, uid), {
        'balance': wallet['balance'],
        'counted': wallet['counted'],
        'unlocked': wallet['unlocked'],
        'updatedAt': firestore.SERVER_TIMESTAMP,
    })


def store_purchases(uid, revenuecat_key):
    """Seed purchases RevenueCat has for this account: a list of
    (ids, amount), where ids holds every id the purchase is known by
    (RevenueCat's and the store's), so one counted under either is skipped."""
    req = urllib.request.Request(
        f'https://api.revenuecat.com/v1/subscribers/{urllib.parse.quote(uid)}',
        headers={'Authorization': f'Bearer {revenuecat_key}'})
    with urllib.request.urlopen(req, timeout=20) as r:
        sub = json.loads(r.read()).get('subscriber', {})
    out = []
    for product, rows in (sub.get('non_subscriptions') or {}).items():
        amount = PACKS.get(product)
        if not amount:
            continue
        for row in rows or []:
            ids = {str(row.get(k)) for k in ('id', 'store_transaction_id') if row.get(k)}
            if ids:
                out.append((ids, amount))
    return out


def sync(db, uid, revenuecat_key):
    """Credits confirmed purchases not counted yet. Returns the wallet."""
    purchases = store_purchases(uid, revenuecat_key)

    @firestore.transactional
    def run(tx):
        w = _opened(tx, db, uid)
        counted = set(w['counted'])
        for ids, amount in purchases:
            if ids & counted:
                continue
            w['balance'] += amount
            counted |= ids
        w['counted'] = sorted(counted)
        _save(tx, db, uid, w)
        return w
    return run(db.transaction())


def buy_character(db, uid, character_id):
    """Spends CHARACTER_COST seeds on a shop character. Already owned costs
    nothing. Raises SeedError('bad_character' | 'insufficient')."""
    if (not isinstance(character_id, str) or not _CHARACTER_ID.match(character_id)
            or character_id.startswith('my_') or character_id in _NOT_FOR_SALE):
        raise SeedError('bad_character')

    @firestore.transactional
    def run(tx):
        w = _opened(tx, db, uid)
        if character_id not in w['unlocked']:
            if w['balance'] < CHARACTER_COST:
                raise SeedError('insufficient')
            w['balance'] -= CHARACTER_COST
            w['unlocked'].append(character_id)
        _save(tx, db, uid, w)
        return w
    return run(db.transaction())


def take(tx, db, uid, amount):
    """Inside a caller's transaction: takes [amount] seeds or raises
    SeedError('insufficient')."""
    w = _opened(tx, db, uid)
    if w['balance'] < amount:
        raise SeedError('insufficient')
    w['balance'] -= amount
    _save(tx, db, uid, w)


def take_upto(db, uid, amount):
    """Takes [amount] seeds, or what is left if fewer (never below 0)."""
    @firestore.transactional
    def run(tx):
        w = _opened(tx, db, uid)
        w['balance'] = max(w['balance'] - amount, 0)
        _save(tx, db, uid, w)
    run(db.transaction())


def give_back(db, uid, amount):
    @firestore.transactional
    def run(tx):
        w = _opened(tx, db, uid)
        w['balance'] += amount
        _save(tx, db, uid, w)
    run(db.transaction())
