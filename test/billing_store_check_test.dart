import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:quotation/data/billing_controller.dart';
import 'package:quotation/data/membership_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What RevenueCat knows of [user], with or without the monthly plan.
Map<String, dynamic> _info(String user, {required bool plan}) => {
  'entitlements': {
    'all': <String, dynamic>{},
    'active': <String, dynamic>{},
    'verification': 'NOT_REQUESTED',
  },
  'allPurchaseDates': {if (plan) 'premium_monthly': '2026-12-01T00:00:00Z'},
  'activeSubscriptions': [if (plan) 'premium_monthly'],
  'allPurchasedProductIdentifiers': [if (plan) 'premium_monthly'],
  'nonSubscriptionTransactions': <dynamic>[],
  'firstSeen': '2026-11-01T00:00:00Z',
  'originalAppUserId': user,
  'allExpirationDates': <String, dynamic>{},
  'requestDate': '2026-12-24T00:00:00Z',
  'subscriptionsByProductIdentifier': <String, dynamic>{},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BillingController billing;
  late int storeChecks;
  late Map<String, dynamic> Function() store;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    billing = BillingController();
    storeChecks = 0;
    membershipController.setPremium(true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('purchases_flutter'), (
          call,
        ) async {
          if (call.method == 'syncPurchasesForResult') storeChecks++;
          return store();
        });
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<void> hears(String user, {required bool plan}) async {
    billing.applyForTest(CustomerInfo.fromJson(_info(user, plan: plan)));
    await pumpEventQueue();
  }

  PlatformException error(PurchasesErrorCode code) =>
      PlatformException(code: '${code.index}');

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    group(platform.name, () {
      setUp(() => debugDefaultTargetPlatformOverride = platform);

      test('a new account keeps a plan the store still has', () async {
        final seen = <bool>[];
        void listener() => seen.add(membershipController.isPremium);
        membershipController.addListener(listener);
        addTearDown(() => membershipController.removeListener(listener));
        store = () => _info('new', plan: true);
        await hears('new', plan: false);
        expect(storeChecks, 1);
        expect(membershipController.isPremium, isTrue);
        // Never locked in between either.
        expect(seen, isNot(contains(false)));
      });

      test('after a reinstall the plan comes back by itself', () async {
        membershipController.setPremium(false);
        store = () => _info('new', plan: true);
        await hears('new', plan: false);
        expect(membershipController.isPremium, isTrue);
      });

      test('a plan that really ended locks, asking the store once', () async {
        store = () => _info('a', plan: false);
        await hears('a', plan: false);
        expect(membershipController.isPremium, isFalse);
        await hears('a', plan: false);
        expect(storeChecks, 1);
      });

      test('every late renewal is checked, not only the first', () async {
        store = () => _info('a', plan: true);
        for (var month = 1; month <= 3; month++) {
          await hears('a', plan: false);
          expect(storeChecks, month);
          expect(membershipController.isPremium, isTrue);
        }
      });

      test('offline: stays as it was and asks again later', () async {
        store = () => throw error(PurchasesErrorCode.networkError);
        await hears('a', plan: false);
        expect(membershipController.isPremium, isTrue);
        store = () => _info('a', plan: false);
        await hears('a', plan: false);
        expect(storeChecks, 2);
        expect(membershipController.isPremium, isFalse);
      });

      test('a plan that belongs to someone else locks', () async {
        store = () => throw error(PurchasesErrorCode.receiptAlreadyInUseError);
        await hears('a', plan: false);
        expect(membershipController.isPremium, isFalse);
      });
    });
  }
}
