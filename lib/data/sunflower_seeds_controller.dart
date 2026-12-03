import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/cloud_consent.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// IAP packs that add sunflower seeds (consumable product ids in the stores /
/// RevenueCat).
enum SunflowerSeedPack {
  ten(productId: 'seeds_10', amount: 10, fallbackPrice: '₩1,000'),
  twenty(productId: 'seeds_20', amount: 20, fallbackPrice: '₩1,900');

  const SunflowerSeedPack({
    required this.productId,
    required this.amount,
    required this.fallbackPrice,
  });

  final String productId;
  final int amount;
  final String fallbackPrice;

  static const all = [ten, twenty];
}

/// Soft currency for special-pack characters only (2 seeds each).
class SunflowerSeedsController extends ChangeNotifier {
  SunflowerSeedsController() {
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) return;
      unawaited(pullFromCloud());
    });
  }

  static const costPerCharacter = 2;
  static const _balanceKey = 'sunflower_seeds_balance';
  static const _cloudBalanceField = 'sunflowerSeeds';
  static const _cloudUnlockedField = 'seedUnlockedCharacters';

  final _db = FirebaseFirestore.instance;
  StreamSubscription<User?>? _authSub;

  int _balance = 0;
  bool _loaded = false;

  int get balance => _balance;
  bool get isLoaded => _loaded;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _balance = prefs.getInt(_balanceKey) ?? 0;
    if (_balance < 0) _balance = 0;
    _loaded = true;
    notifyListeners();
    unawaited(pullFromCloud());
  }

  Future<void> _persistLocal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_balanceKey, _balance);
  }

  /// Adds seeds after a successful consumable purchase.
  Future<void> addSeeds(int amount) async {
    if (amount <= 0) return;
    _balance += amount;
    notifyListeners();
    await _persistLocal();
    await _pushBalanceToCloud();
  }

  /// Spends [costPerCharacter] seeds to unlock a special-pack character.
  /// Returns an error code: `not_special`, `owned`, `insufficient`, or null.
  Future<String?> buyCharacter(AppCharacter character) async {
    if (character.pack == null) return 'not_special';
    if (characterController.isUsable(character)) return 'owned';
    if (_balance < costPerCharacter) return 'insufficient';

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && CloudConsent.accepted) {
      try {
        final ok = await _db.runTransaction<bool>((tx) async {
          final ref = _db.collection('users').doc(uid);
          final snap = await tx.get(ref);
          final data = snap.data() ?? {};
          final cloudBal = (data[_cloudBalanceField] as num?)?.toInt() ?? 0;
          final localBal = _balance;
          // Prefer the higher of cloud/local so a grant that has not synced
          // yet is not lost; never go below what we need.
          final bal = cloudBal > localBal ? cloudBal : localBal;
          if (bal < costPerCharacter) return false;
          final unlocked = <String>{
            ..._readStringList(data[_cloudUnlockedField]),
            ...characterController.seedUnlockedIds,
          };
          if (unlocked.contains(character.id)) {
            tx.set(
              ref,
              {
                _cloudBalanceField: bal,
                _cloudUnlockedField: unlocked.toList(),
                'updatedAt': FieldValue.serverTimestamp(),
              },
              SetOptions(merge: true),
            );
            return true;
          }
          unlocked.add(character.id);
          tx.set(
            ref,
            {
              _cloudBalanceField: bal - costPerCharacter,
              _cloudUnlockedField: unlocked.toList(),
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          return true;
        });
        if (!ok) return 'insufficient';
        await pullFromCloud();
        await characterController.unlockWithSeeds(character);
        return null;
      } catch (e) {
        debugPrint('SunflowerSeeds.buyCharacter cloud: $e');
        // Fall through to local spend.
      }
    }

    _balance -= costPerCharacter;
    notifyListeners();
    await _persistLocal();
    await characterController.unlockWithSeeds(character);
    unawaited(_pushBalanceToCloud());
    return null;
  }

  Future<void> pullFromCloud() async {
    if (!CloudConsent.accepted) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final snap = await _db.collection('users').doc(uid).get();
      final data = snap.data();
      if (data == null) return;
      final cloudBal = (data[_cloudBalanceField] as num?)?.toInt();
      final unlocked = _readStringList(data[_cloudUnlockedField]);
      var changed = false;
      if (cloudBal != null && cloudBal > _balance) {
        _balance = cloudBal;
        changed = true;
        await _persistLocal();
      } else if (cloudBal != null && cloudBal < _balance) {
        // Local is ahead (just bought seeds); push up.
        unawaited(_pushBalanceToCloud());
      } else if (cloudBal == null && _balance > 0) {
        unawaited(_pushBalanceToCloud());
      }
      if (unlocked.isNotEmpty) {
        await characterController.addSeedUnlocked(unlocked);
      }
      if (changed) notifyListeners();
    } catch (e) {
      debugPrint('SunflowerSeeds.pullFromCloud: $e');
    }
  }

  Future<void> _pushBalanceToCloud() async {
    if (!CloudConsent.accepted) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await _db.collection('users').doc(uid).set(
        {
          _cloudBalanceField: _balance,
          _cloudUnlockedField: characterController.seedUnlockedIds.toList(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('SunflowerSeeds.push: $e');
    }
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
