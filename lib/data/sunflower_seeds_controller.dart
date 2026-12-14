import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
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

/// Sunflower seeds: open characters (2 each) and photo hamsters (10).
///
/// With an account (signed in, cloud consent given) the server keeps the
/// balance in `seedWallets/{uid}`, which this app can read but not write.
/// Store purchases are added by the server after RevenueCat confirms them
/// ([sync], the `seeds_sync` function), and seeds are spent through the
/// server too (`seeds_buy_character`; photo hamsters in their own job).
/// Nothing on the phone can change that balance.
///
/// Without an account the seeds stay on this phone only ([_balance] and the
/// purchases credited here), as before.
class SunflowerSeedsController extends ChangeNotifier {
  SunflowerSeedsController() {
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      _listenWallet();
      if (user == null) {
        unawaited(_forgetAccountBalance());
        return;
      }
      unawaited(sync());
    });
  }

  final _functions = FirebaseFunctions.instanceFor(region: 'us-central1');
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _walletSub;
  String? _walletUid;

  /// Follows the server wallet: every change made by the server (a
  /// purchase credited, a hamster paid or refunded) shows up here.
  void _listenWallet() {
    final uid = _cloudUid;
    if (uid == _walletUid) return;
    _walletSub?.cancel();
    _walletSub = null;
    _walletUid = uid;
    if (uid == null) return;
    _walletSub = _db.collection('seedWallets').doc(uid).snapshots().listen((
      snap,
    ) {
      final data = snap.data();
      if (data == null) return; // not opened yet: the next sync opens it
      _applyWallet(data);
    }, onError: (e) => debugPrint('seedWallet: $e'));
  }

  void _applyWallet(Map<String, dynamic> data) {
    final next = ((data['balance'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30);
    final unlocked = _readStringList(data['unlocked']);
    unawaited(characterController.addSeedUnlocked(unlocked));
    if (next == _balance) return;
    _balance = next;
    notifyListeners();
    unawaited(_persistLocal());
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
          await FirebaseAuth.instance.authStateChanges().first.timeout(
            const Duration(seconds: 3),
          );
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
    _listenWallet();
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
    // With an account the server counts purchases (it asks RevenueCat).
    if (_cloudUid != null) {
      final before = _balance;
      await sync();
      return (_balance - before).clamp(0, 1 << 30);
    }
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

    // With an account only the server can spend: `offline` when it cannot
    // be reached (nothing is spent then).
    if (_cloudUid != null) {
      try {
        final res = await _functions
            .httpsCallable('seeds_buy_character')
            .call<Map<String, dynamic>>({'characterId': character.id});
        _applyWallet(Map<String, dynamic>.from(res.data));
        await characterController.unlockWithSeeds(character);
        return null;
      } on FirebaseFunctionsException catch (e) {
        debugPrint('seeds_buy_character: ${e.code} ${e.message}');
        if (e.message == 'insufficient') return 'insufficient';
        return 'offline';
      } catch (e) {
        debugPrint('seeds_buy_character: $e');
        return 'offline';
      }
    }

    if (_balance < costPerCharacter) return 'insufficient';
    _balance -= costPerCharacter;
    notifyListeners();
    await _persistLocal();
    await characterController.unlockWithSeeds(character);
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
    _listenWallet();
    if (_cloudUid == null) return false;
    try {
      final res = await _functions
          .httpsCallable('seeds_sync')
          .call<Map<String, dynamic>>();
      _applyWallet(Map<String, dynamic>.from(res.data));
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
    _walletSub?.cancel();
    super.dispose();
  }
}

final sunflowerSeedsController = SunflowerSeedsController();
