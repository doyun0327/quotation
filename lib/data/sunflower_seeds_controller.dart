import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/cloud_consent.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// IAP packs that add sunflower seeds (consumable product ids in the stores /
/// RevenueCat). Prices differ by country, so they always come from the
/// store through RevenueCat ([BillingController.seedPrice]), never from here.
enum SunflowerSeedPack {
  ten(productId: 'seeds_10', amount: 10),
  twenty(productId: 'seeds_20', amount: 20);

  const SunflowerSeedPack({required this.productId, required this.amount});

  final String productId;
  final int amount;

  static const all = [ten, twenty];

  static SunflowerSeedPack? byProductId(String id) {
    for (final pack in all) {
      if (pack.productId == id) return pack;
    }
    return null;
  }
}

/// Soft currency for special-pack characters only (2 seeds each).
///
/// Signed in, the account's balance in Firestore is the real one and this
/// phone keeps a copy plus the changes it has not sent yet:
/// - [_pendingTx]: store purchases credited here, by transaction id. The
///   account keeps the ids it has counted, so a purchase seen on two phones
///   is counted once.
/// - [_pendingDelta]: seeds spent here while the account could not be
///   reached (and, once, a signed-out balance from before this version).
/// Syncing adds those to the account's balance and takes the result, so a
/// phone with an old, higher copy can no longer bring spent seeds back.
///
/// Seeds come from the store's transaction list ([creditStoreTransactions]),
/// so a purchase still lands when the app closed right after paying or the
/// payment was approved later.
class SunflowerSeedsController extends ChangeNotifier {
  SunflowerSeedsController() {
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) {
        unawaited(_forgetAccountBalance());
        return;
      }
      unawaited(sync());
    });
  }

  /// Signed out: the account's seeds stay with the account. This phone keeps
  /// only what it has not sent yet (seeds bought while signed out count).
  Future<void> _forgetAccountBalance() async {
    if (!_loaded) return;
    final own = _withPending(0);
    final next = own < 0 ? 0 : own;
    if (next == _balance) return;
    _balance = next;
    notifyListeners();
    await _persistLocal();
  }

  static const costPerCharacter = 2;
  static const _balanceKey = 'sunflower_seeds_balance';
  static const _pendingDeltaKey = 'sunflower_seeds_pending_delta';
  static const _pendingTxKey = 'sunflower_seeds_pending_tx';
  static const _creditedTxKey = 'sunflower_seeds_credited_tx';
  static const _ledgerSinceKey = 'sunflower_seeds_ledger_since';
  static const _cloudBalanceField = 'sunflowerSeeds';
  static const _cloudUnlockedField = 'seedUnlockedCharacters';
  static const _cloudTxField = 'seedTransactions';

  final _db = FirebaseFirestore.instance;
  StreamSubscription<User?>? _authSub;

  int _balance = 0;
  int _pendingDelta = 0;
  final Map<String, int> _pendingTx = {};
  final Set<String> _creditedTx = {};

  /// Purchases before this phone first ran this version were already added
  /// by the old code right after paying; only later ones are credited from
  /// the transaction list.
  DateTime _ledgerSince = DateTime.now();

  Future<void>? _loading;
  bool _loaded = false;

  int get balance => _balance;
  bool get isLoaded => _loaded;

  /// The account to sync with, or null when there is none to use.
  static String? get _cloudUid {
    if (!CloudConsent.accepted) return null;
    return FirebaseAuth.instance.currentUser?.uid;
  }

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    // main loads the consent after this; syncing needs it now.
    await CloudConsent.load();
    _balance = (prefs.getInt(_balanceKey) ?? 0).clamp(0, 1 << 30);
    if (prefs.containsKey(_pendingDeltaKey)) {
      _pendingDelta = prefs.getInt(_pendingDeltaKey) ?? 0;
    } else {
      // First run of this version. Signed in, the old code kept the account
      // up to date, so nothing is owed to it. Signed out, every seed here
      // is new to the account it later signs in to. Getting this wrong
      // would add the balance to the account twice, so make sure the
      // consent and the signed-in user are known first (main loads the
      // consent later, and Firebase can restore the user a moment late).
      if (CloudConsent.accepted && FirebaseAuth.instance.currentUser == null) {
        try {
          await FirebaseAuth.instance
              .authStateChanges()
              .first
              .timeout(const Duration(seconds: 3));
        } catch (_) {}
      }
      _pendingDelta = _cloudUid == null ? _balance : 0;
    }
    _pendingTx
      ..clear()
      ..addAll(_readIntMap(prefs.getString(_pendingTxKey)));
    _creditedTx
      ..clear()
      ..addAll(_readStringList(_decode(prefs.getString(_creditedTxKey))));
    final since = prefs.getInt(_ledgerSinceKey);
    if (since == null) {
      await prefs.setInt(_ledgerSinceKey, _ledgerSince.millisecondsSinceEpoch);
    } else {
      _ledgerSince = DateTime.fromMillisecondsSinceEpoch(since);
    }
    await _persistLocal();
    _loaded = true;
    notifyListeners();
    unawaited(sync());
  }

  Future<void> _persistLocal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_balanceKey, _balance);
    await prefs.setInt(_pendingDeltaKey, _pendingDelta);
    await prefs.setString(_pendingTxKey, jsonEncode(_pendingTx));
    await prefs.setString(_creditedTxKey, jsonEncode(_creditedTx.toList()));
  }

  /// Adds seeds for store purchases not counted yet. Safe to call with the
  /// same transactions again (every customer-info update does). Returns the
  /// seeds added.
  ///
  /// [justBought]: the purchase that just finished. It is new for sure, so
  /// it skips the date check (a phone clock set ahead would otherwise make
  /// it look older than [_ledgerSince]).
  Future<int> creditStoreTransactions(
    Iterable<StoreTransaction> transactions, {
    bool justBought = false,
  }) async {
    await load();
    var added = 0;
    var changed = false;
    for (final tx in transactions) {
      final pack = SunflowerSeedPack.byProductId(tx.productIdentifier);
      final id = tx.transactionIdentifier;
      if (pack == null || id.isEmpty) continue;
      // Marked before any await, so the purchase result and the store's
      // update arriving together still count it once.
      if (!_creditedTx.add(id)) continue;
      changed = true;
      final date = DateTime.tryParse(tx.purchaseDate);
      if (!justBought && date != null && date.isBefore(_ledgerSince)) {
        continue;
      }
      _pendingTx[id] = pack.amount;
      _balance += pack.amount;
      added += pack.amount;
    }
    if (!changed) return 0;
    if (added > 0) notifyListeners();
    await _persistLocal();
    if (added > 0) unawaited(sync());
    return added;
  }

  /// Spends [costPerCharacter] seeds to unlock a character: a special-pack
  /// one, or a standard one once the free video unlocks are used up.
  /// Returns an error code: `not_special`, `owned`, `insufficient`, or null.
  Future<String?> buyCharacter(AppCharacter character) async {
    if (characterController.isUsable(character)) return 'owned';
    if (!characterController.canUnlockWithSeeds(character)) {
      return 'not_special';
    }
    await load();

    final uid = _cloudUid;
    if (uid != null && await sync()) {
      try {
        final left = await _db.runTransaction<int?>((tx) async {
          final ref = _db.collection('users').doc(uid);
          final data = (await tx.get(ref)).data() ?? {};
          final bal = (data[_cloudBalanceField] as num?)?.toInt() ?? 0;
          final unlocked = <String>{
            ..._readStringList(data[_cloudUnlockedField]),
            ...characterController.seedUnlockedIds,
          };
          // Another phone of this account already bought it: no charge.
          if (unlocked.contains(character.id)) return bal;
          if (bal < costPerCharacter) return null;
          unlocked.add(character.id);
          tx.set(ref, {
            _cloudBalanceField: bal - costPerCharacter,
            _cloudUnlockedField: unlocked.toList(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          return bal - costPerCharacter;
        });
        if (left == null) return 'insufficient';
        _balance = _withPending(left);
        notifyListeners();
        await _persistLocal();
        await characterController.unlockWithSeeds(character);
        return null;
      } catch (e) {
        debugPrint('SunflowerSeeds.buyCharacter cloud: $e');
        // Spend here and tell the account on the next sync.
      }
    }

    if (_balance < costPerCharacter) return 'insufficient';
    _balance -= costPerCharacter;
    _pendingDelta -= costPerCharacter;
    notifyListeners();
    await _persistLocal();
    await characterController.unlockWithSeeds(character);
    unawaited(sync());
    return null;
  }

  int _withPending(int accountBalance) =>
      accountBalance +
      _pendingDelta +
      _pendingTx.values.fold<int>(0, (total, amount) => total + amount);

  Future<bool>? _syncing;
  bool _syncAgain = false;

  /// Sends what changed here to the account and takes its balance. True when
  /// the account is up to date; false when there is none or it failed (the
  /// changes stay here for the next try).
  Future<bool> sync() {
    _syncAgain = true;
    return _syncing ??= _drainSync().whenComplete(() => _syncing = null);
  }

  Future<bool> _drainSync() async {
    var ok = false;
    while (_syncAgain) {
      _syncAgain = false;
      ok = await _syncOnce();
    }
    return ok;
  }

  Future<bool> _syncOnce() async {
    if (!_loaded) return false;
    final uid = _cloudUid;
    if (uid == null) return false;
    // What this round sends. Changes made while it runs wait for the next.
    final sentDelta = _pendingDelta;
    final sentTx = Map<String, int>.of(_pendingTx);
    try {
      final result = await _db.runTransaction((tx) async {
        final ref = _db.collection('users').doc(uid);
        final data = (await tx.get(ref)).data() ?? {};
        final cloudBal = (data[_cloudBalanceField] as num?)?.toInt();
        final counted = <String>{..._readStringList(data[_cloudTxField])};
        final unlocked = <String>{
          ..._readStringList(data[_cloudUnlockedField]),
          ...characterController.seedUnlockedIds,
        };
        // Only this phone's unsent changes go to the account, never the
        // copy of a balance: that copy may be another account's (signed out
        // and in with a different one on this phone).
        var bought = 0;
        sentTx.forEach((id, amount) {
          if (!counted.contains(id)) bought += amount;
        });
        var next = (cloudBal ?? 0) + bought + sentDelta;
        if (next < 0) next = 0;
        counted.addAll(sentTx.keys);
        tx.set(ref, {
          _cloudBalanceField: next,
          _cloudTxField: counted.toList(),
          _cloudUnlockedField: unlocked.toList(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        return (balance: next, counted: counted, unlocked: unlocked);
      });
      _pendingDelta -= sentDelta;
      for (final id in sentTx.keys) {
        _pendingTx.remove(id);
      }
      _creditedTx.addAll(result.counted);
      final before = _balance;
      _balance = _withPending(result.balance);
      await _persistLocal();
      await characterController.addSeedUnlocked(result.unlocked);
      if (_balance != before) notifyListeners();
      return true;
    } catch (e) {
      debugPrint('SunflowerSeeds.sync: $e');
      return false;
    }
  }

  static dynamic _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static Map<String, int> _readIntMap(String? raw) {
    final decoded = _decode(raw);
    if (decoded is! Map) return const {};
    return {
      for (final entry in decoded.entries)
        if (entry.key is String && entry.value is num)
          entry.key as String: (entry.value as num).toInt(),
    };
  }

  static List<String> _readStringList(dynamic raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is String && item.isNotEmpty) item,
    ];
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}

final sunflowerSeedsController = SunflowerSeedsController();
