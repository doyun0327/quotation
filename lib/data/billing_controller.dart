import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:quotation/config/revenuecat_config.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/membership_controller.dart';
import 'package:quotation/data/sunflower_seeds_controller.dart';

/// Play and App Store product id. Import this into RevenueCat and attach it to [kPremiumEntitlementId].
const kPremiumMonthlyProductId = 'premium_monthly';

/// RevenueCat entitlement identifier. Must match the dashboard exactly.
/// The App Store project attaches premium_monthly to `dearly_pro`; Android
/// keeps `premium`.
String get kPremiumEntitlementId =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
        ? 'dearly_pro'
        : 'premium';

/// What a monthly purchase came to, for what the screen shows next.
enum SubscribeOutcome {
  /// Premium is on.
  done,

  /// Paid, but the store or RevenueCat has not confirmed it yet.
  verifying,

  /// The store is waiting for the payment (e.g. a slow card approval).
  pending,

  /// Closed without buying.
  canceled,

  /// Did not go through; see the code.
  failed,
}

class BillingController extends ChangeNotifier {
  StreamSubscription<User?>? _authSub;
  Future<String?>? _configuring;
  bool _configured = false;
  bool _busy = false;
  String? _loggedInUid;
  String? lastError;

  bool get isBusy => _busy;

  /// Latest purchase/renewal time of the active premium entitlement.
  /// Used as the billing-period key for the free my-hamster quota.
  String? _premiumPeriodKey;
  String? get premiumPeriodKey => _premiumPeriodKey;

  Future<void> initialize() async {
    final code = await _ensureConfigured();
    if (code != null) {
      lastError = code;
      debugPrint('RevenueCat initialize: $code');
    }
  }

  /// How long to wait after a purchase for the plan to show up as active.
  static const _verifyTimeout = Duration(seconds: 10);

  /// Monthly purchase with what happened, for the subscribe screens.
  /// A purchase that is paid but not active yet within [_verifyTimeout] is
  /// [SubscribeOutcome.verifying], never a failure: the customer-info
  /// listener turns premium on when RevenueCat confirms it.
  Future<({SubscribeOutcome outcome, String? code})> subscribeMonthly() async {
    _lastPurchaseState = null;
    final code = await buyMonthly();
    final state = _lastPurchaseState;
    if (state == 'canceled') return (outcome: SubscribeOutcome.canceled, code: null);
    if (state == 'pending') return (outcome: SubscribeOutcome.pending, code: null);
    if (code == 'verifying') {
      return (outcome: SubscribeOutcome.verifying, code: null);
    }
    if (code != null) return (outcome: SubscribeOutcome.failed, code: code);
    if (!membershipController.isPremium) {
      return (outcome: SubscribeOutcome.canceled, code: null);
    }
    return (outcome: SubscribeOutcome.done, code: null);
  }

  /// Set by [buyMonthly] for [subscribeMonthly]: 'canceled' or 'pending'.
  String? _lastPurchaseState;

  /// Waits up to [_verifyTimeout] for premium, checking RevenueCat again in
  /// case the update listener is slow.
  Future<bool> _waitForPremium() async {
    if (membershipController.isPremium) return true;
    final done = Completer<void>();
    void listener() {
      if (membershipController.isPremium && !done.isCompleted) done.complete();
    }

    membershipController.addListener(listener);
    try {
      final deadline = DateTime.now().add(_verifyTimeout);
      while (!done.isCompleted && DateTime.now().isBefore(deadline)) {
        await Future.any([
          done.future,
          Future<void>.delayed(const Duration(seconds: 2)),
        ]);
        if (done.isCompleted) break;
        try {
          _apply(await Purchases.getCustomerInfo());
        } catch (_) {}
      }
    } finally {
      membershipController.removeListener(listener);
    }
    return membershipController.isPremium;
  }

  /// Opens the monthly subscription sheet through RevenueCat.
  /// Returns an error code, `verifying` when it was paid but is not active
  /// yet, or null when it is active or the user cancelled.
  Future<String?> buyMonthly() async {
    if (_busy) return null;
    _busy = true;
    lastError = null;
    notifyListeners();
    try {
      final setup = await _ensureConfigured();
      if (setup != null) {
        lastError = setup;
        return lastError;
      }
      final offerings = await _offeringsOrNull();
      final package = offerings == null ? null : _monthlyPackage(offerings);
      final PurchaseResult result;
      if (package != null) {
        result = await Purchases.purchase(PurchaseParams.package(package));
      } else {
        final products = await Purchases.getProducts([
          kPremiumMonthlyProductId,
        ]);
        final product = _monthlyProduct(products);
        if (product == null) {
          lastError = 'not_found';
          debugPrint(
            'Missing monthly package for $kPremiumMonthlyProductId. '
            'current=${offerings?.current?.identifier} '
            'offerings=${offerings?.all.keys.toList()}',
          );
          return lastError;
        }
        final option = product.defaultOption;
        result = await Purchases.purchase(
          option == null
              ? PurchaseParams.storeProduct(product)
              : PurchaseParams.subscriptionOption(option),
        );
      }
      _apply(result.customerInfo);
      // The store took the payment; RevenueCat can need a few more seconds.
      if (!await _waitForPremium()) return 'verifying';
      return null;
    } on PlatformException catch (error) {
      final code = _purchaseErrorCode(error);
      if (code == 'canceled' || code == 'pending') {
        _lastPurchaseState = code;
        return null;
      }
      if (code == 'already') {
        // The store account owns it: attach it to this user so it stays on
        // after the next launch, instead of only flipping premium here.
        try {
          await Purchases.syncPurchasesForResult();
          _apply(await Purchases.getCustomerInfo());
        } catch (e) {
          debugPrint('buyMonthly already: $e');
        }
        if (!membershipController.isPremium) {
          membershipController.setPremium(true);
        }
        return null;
      }
      lastError = code;
      debugPrint('buyMonthly: ${error.code} ${error.message}');
      return lastError;
    } catch (error) {
      lastError = 'failed';
      debugPrint('buyMonthly: $error');
      return lastError;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  String? _monthlyPrice;
  Future<void>? _loadingMonthlyPrice;

  /// Store price of the monthly plan (e.g. "₩2,900"), or null until loaded.
  /// Shown before the purchase sheet, as store policy asks.
  String? get monthlyPrice => _monthlyPrice;

  Future<void> loadMonthlyPrice() {
    if (_monthlyPrice != null) return Future.value();
    return _loadingMonthlyPrice ??= _fetchMonthlyPrice().whenComplete(
      () => _loadingMonthlyPrice = null,
    );
  }

  Future<void> _fetchMonthlyPrice() async {
    if (await _ensureConfigured() != null) return;
    try {
      final offerings = await _offeringsOrNull();
      final package = offerings == null ? null : _monthlyPackage(offerings);
      var price = package?.storeProduct.priceString;
      if (price == null) {
        final product = _monthlyProduct(
          await Purchases.getProducts([kPremiumMonthlyProductId]),
        );
        price = product?.priceString;
      }
      if (price == null || price.isEmpty) return;
      _monthlyPrice = price;
      notifyListeners();
    } catch (error) {
      debugPrint('loadMonthlyPrice: $error');
    }
  }

  final Map<String, String> _packPrices = {};
  final Map<String, String> _seedPrices = {};

  /// Store price for [pack] (e.g. "₩900"), or null until it has loaded.
  String? packPrice(CharacterPack pack) => _packPrices[pack.productId];

  /// Store price for a sunflower seed pack, or null until loaded.
  String? seedPrice(SunflowerSeedPack pack) => _seedPrices[pack.productId];

  /// Loads pack prices from the store so the special tab can show them.
  Future<void> loadPackPrices() async {
    if (await _ensureConfigured() != null) return;
    try {
      final products = await Purchases.getProducts(
        [for (final pack in CharacterPack.all) pack.productId],
        productCategory: ProductCategory.nonSubscription,
      );
      for (final product in products) {
        _packPrices[product.identifier] = product.priceString;
      }
      notifyListeners();
    } catch (error) {
      debugPrint('loadPackPrices: $error');
    }
  }

  /// Loads sunflower seed consumable prices for the shop top-up sheet.
  Future<void> loadSeedPrices() async {
    if (await _ensureConfigured() != null) return;
    try {
      final products = await Purchases.getProducts(
        [for (final pack in SunflowerSeedPack.all) pack.productId],
        productCategory: ProductCategory.nonSubscription,
      );
      for (final product in products) {
        _seedPrices[product.identifier] = product.priceString;
      }
      notifyListeners();
    } catch (error) {
      debugPrint('loadSeedPrices: $error');
    }
  }

  /// Buys a sunflower seed consumable and credits [SunflowerSeedsController].
  /// Returns null only when the seeds were added. Otherwise a code:
  /// `canceled`, `pending` or `busy` (nothing bought, no error to show), or
  /// an error code for [AppStrings.billingError].
  Future<String?> buySeeds(SunflowerSeedPack pack) async {
    if (_busy) return 'busy';
    _busy = true;
    lastError = null;
    notifyListeners();
    try {
      final setup = await _ensureConfigured();
      if (setup != null) {
        lastError = setup;
        return lastError;
      }
      final products = await Purchases.getProducts(
        [pack.productId],
        productCategory: ProductCategory.nonSubscription,
      );
      StoreProduct? product;
      for (final p in products) {
        if (p.identifier == pack.productId) product = p;
      }
      if (product == null) {
        lastError = 'not_found';
        debugPrint('buySeeds: missing product ${pack.productId}');
        return lastError;
      }
      final result = await Purchases.purchase(
        PurchaseParams.storeProduct(product),
      );
      // Counted by transaction id: the store's own update ([_apply]) may
      // bring the same purchase too, and it still lands only once.
      await sunflowerSeedsController.creditStoreTransactions([
        result.storeTransaction,
      ], justBought: true);
      return null;
    } on PlatformException catch (error) {
      final code = _purchaseErrorCode(error);
      // Not errors to show, but not a purchase either: the caller must not
      // say seeds were added.
      if (code == 'canceled' || code == 'pending') return code;
      lastError = code;
      debugPrint('buySeeds: ${error.code} ${error.message}');
      return lastError;
    } catch (error) {
      lastError = 'failed';
      debugPrint('buySeeds: $error');
      return lastError;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// One-time purchase of a character pack (non-consumable). Returns an error
  /// code, or null when it was bought, already owned, or the user cancelled.
  Future<String?> buyPack(CharacterPack pack) async {
    if (_busy) return null;
    _busy = true;
    lastError = null;
    notifyListeners();
    try {
      final setup = await _ensureConfigured();
      if (setup != null) {
        lastError = setup;
        return lastError;
      }
      final products = await Purchases.getProducts(
        [pack.productId],
        productCategory: ProductCategory.nonSubscription,
      );
      StoreProduct? product;
      for (final p in products) {
        if (p.identifier == pack.productId) product = p;
      }
      if (product == null) {
        lastError = 'not_found';
        debugPrint('buyPack: missing product ${pack.productId}');
        return lastError;
      }
      final result =
          await Purchases.purchase(PurchaseParams.storeProduct(product));
      _apply(result.customerInfo);
      if (!characterController.ownsPack(pack)) {
        // Store confirmed the purchase but the info lagged; trust the result.
        await characterController.addOwnedPacks([pack.id]);
      }
      return null;
    } on PlatformException catch (error) {
      final code = _purchaseErrorCode(error);
      if (code == 'canceled' || code == 'pending') return null;
      if (code == 'already') {
        await characterController.addOwnedPacks([pack.id]);
        return null;
      }
      lastError = code;
      debugPrint('buyPack: ${error.code} ${error.message}');
      return lastError;
    } catch (error) {
      lastError = 'failed';
      debugPrint('buyPack: $error');
      return lastError;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Restores a plan bought on this store account (App Review requires this).
  /// Returns an error code, `not_found` when nothing is active, or null.
  Future<String?> restorePurchases() async {
    if (_busy) return null;
    _busy = true;
    lastError = null;
    notifyListeners();
    try {
      final setup = await _ensureConfigured();
      if (setup != null) {
        lastError = setup;
        return lastError;
      }
      final info = await Purchases.restorePurchases();
      // Restoring already read the store's purchases for this user, so the
      // result is final: apply it as is instead of starting another check.
      _syncedUsers.add(info.originalAppUserId);
      _apply(info);
      final premium = _hasPremium(info);
      final bought = {
        ...info.allPurchasedProductIdentifiers,
        for (final tx in info.nonSubscriptionTransactions) tx.productIdentifier,
      };
      final anyPack = CharacterPack.all.any(
        (pack) =>
            characterController.ownsPack(pack) ||
            bought.contains(pack.productId) ||
            info.entitlements.active.containsKey('pack_${pack.id}'),
      );
      if (!premium && !anyPack) {
        debugPrint(
          'restore_none: user=${info.originalAppUserId} '
          'subs=${info.activeSubscriptions} '
          'entitlements=${info.entitlements.active.keys.toList()} '
          'all=${info.allPurchasedProductIdentifiers}',
        );
        lastError = 'restore_none';
        return lastError;
      }
      return null;
    } on PlatformException catch (error) {
      lastError = _purchaseErrorCode(error);
      debugPrint('restorePurchases: ${error.code} ${error.message}');
      return lastError;
    } catch (error) {
      lastError = 'failed';
      debugPrint('restorePurchases: $error');
      return lastError;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<String?> _ensureConfigured() {
    if (!RevenueCatConfig.isSupportedPlatform) return Future.value('unavailable');
    if (!RevenueCatConfig.isConfigured) return Future.value('missing_key');
    if (_configured) return Future.value(null);
    return _configuring ??= _configure();
  }

  Future<String?> _configure() async {
    try {
      if (kDebugMode) {
        await Purchases.setLogLevel(LogLevel.debug);
      }
      await Purchases.configure(
        PurchasesConfiguration(RevenueCatConfig.apiKey),
      );
      Purchases.addCustomerInfoUpdateListener(_apply);
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        if (user == null) return;
        unawaited(_logIn(user.uid));
      });
      _configured = true;
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        await _logIn(uid);
      } else {
        _apply(await Purchases.getCustomerInfo());
      }
      return null;
    } catch (error) {
      _configuring = null;
      debugPrint('Purchases.configure: $error');
      return 'unavailable';
    }
  }

  Future<void> _logIn(String uid) async {
    if (!_configured || _loggedInUid == uid) return;
    debugPrint('[billing] logIn $_loggedInUid -> $uid');
    _loggedInUid = uid;
    try {
      final result = await Purchases.logIn(uid);
      _apply(result.customerInfo);
    } catch (error) {
      _loggedInUid = null;
      debugPrint('Purchases.logIn: $error');
    }
  }

  /// RevenueCat offerings, or null when they cannot be loaded (for example an
  /// offering still lists a product removed from the store). The caller then
  /// asks the store for [kPremiumMonthlyProductId] directly.
  Future<Offerings?> _offeringsOrNull() async {
    try {
      return await Purchases.getOfferings();
    } catch (error) {
      debugPrint('[billing] offerings unavailable, using the product: $error');
      return null;
    }
  }

  Package? _monthlyPackage(Offerings offerings) {
    final ordered = <Offering>[
      if (offerings.current != null) offerings.current!,
      for (final offering in offerings.all.values)
        if (offering.identifier != offerings.current?.identifier) offering,
    ];
    for (final offering in ordered) {
      final monthly = offering.monthly;
      if (monthly != null) return monthly;
      for (final package in offering.availablePackages) {
        final productId = package.storeProduct.identifier;
        final packageId = package.identifier;
        if (_isMonthlyProduct(productId) ||
            packageId == r'$rc_monthly' ||
            packageId == 'monthly') {
          return package;
        }
      }
    }
    return null;
  }

  StoreProduct? _monthlyProduct(List<StoreProduct> products) {
    for (final product in products) {
      if (_isMonthlyProduct(product.identifier)) return product;
    }
    return products.isEmpty ? null : products.first;
  }

  bool _isMonthlyProduct(String id) {
    return id == kPremiumMonthlyProductId ||
        id.startsWith('$kPremiumMonthlyProductId:');
  }

  /// App user ids already checked against the store's own purchases since
  /// they last had premium.
  final Set<String> _syncedUsers = {};
  bool _syncing = false;

  bool _hasPremium(CustomerInfo info) {
    if (info.entitlements.active.containsKey(kPremiumEntitlementId)) {
      return true;
    }
    // Android reports subscriptions as "premium_monthly:<base plan>".
    if (info.activeSubscriptions.any(_isMonthlyProduct)) return true;
    return info.entitlements.active.values
        .any((e) => _isMonthlyProduct(e.productIdentifier));
  }

  /// The store account can own the plan while RevenueCat looks at a user id
  /// it was not bought under (anonymous start, a new Firebase sign-in), or
  /// has not heard of the latest renewal yet. Before locking premium, ask
  /// RevenueCat to read the store's purchases for this id once.
  ///
  /// On iPhone too: unlike restorePurchases, a sync reads what is on the
  /// phone and does not ask for the Apple password.
  bool _needsStoreSync(CustomerInfo info) =>
      !_syncedUsers.contains(info.originalAppUserId);

  /// The store check did not get an answer (offline, a server problem), so
  /// it says nothing about the plan.
  static bool _isNoAnswer(Object error) {
    if (error is! PlatformException) return false;
    try {
      return const {
        PurchasesErrorCode.networkError,
        PurchasesErrorCode.offlineConnectionError,
        PurchasesErrorCode.apiEndpointBlocked,
        PurchasesErrorCode.storeProblemError,
        PurchasesErrorCode.operationAlreadyInProgressError,
        PurchasesErrorCode.unexpectedBackendResponseError,
        PurchasesErrorCode.unknownBackendError,
      }.contains(PurchasesErrorHelper.getErrorCode(error));
    } catch (_) {
      return false;
    }
  }

  Future<void> _syncStorePurchases(String userId) async {
    debugPrint('[billing] auto sync for $userId');
    _syncedUsers.add(userId);
    _syncing = true;
    CustomerInfo? info;
    var noAnswer = false;
    try {
      await Purchases.syncPurchasesForResult();
      info = await Purchases.getCustomerInfo();
    } catch (error) {
      debugPrint('syncPurchases: $error');
      noAnswer = _isNoAnswer(error);
    } finally {
      _syncing = false;
    }
    if (info != null) {
      _apply(info);
    } else if (noAnswer) {
      // Leave premium as it is and check again with the next update or launch.
      _syncedUsers.remove(userId);
    } else {
      membershipController.setPremium(false);
    }
  }

  @visibleForTesting
  void applyForTest(CustomerInfo info) => _apply(info);

  void _apply(CustomerInfo info) {
    final premium = _hasPremium(info);
    final ent = info.entitlements.active[kPremiumEntitlementId] ??
        info.entitlements.all[kPremiumEntitlementId];
    final EntitlementInfo? periodEnt = () {
      if (ent != null && ent.isActive) return ent;
      for (final e in info.entitlements.active.values) {
        if (_isMonthlyProduct(e.productIdentifier)) return e;
      }
      return null;
    }();
    // No entitlement attached to the plan (seen on Google Play): the plan's
    // own latest purchase date is the period, as the server reads it.
    String? planPeriod() {
      for (final id in info.activeSubscriptions) {
        if (_isMonthlyProduct(id)) return info.allPurchaseDates[id];
      }
      return null;
    }

    final nextPeriod = periodEnt?.latestPurchaseDate ?? planPeriod();
    final periodChanged = _premiumPeriodKey != nextPeriod;
    if (periodChanged) {
      _premiumPeriodKey = nextPeriod;
    }
    debugPrint(
      '[billing] apply premium=$premium was=${membershipController.isPremium} '
      'user=${info.originalAppUserId} firebase=${FirebaseAuth.instance.currentUser?.uid} '
      'rcLoggedIn=$_loggedInUid syncing=$_syncing '
      'synced=${_syncedUsers.contains(info.originalAppUserId)} '
      'subs=${info.activeSubscriptions} '
      'period=$nextPeriod '
      'ent=${ent == null ? 'none' : 'active=${ent.isActive} exp=${ent.expirationDate} '
          'willRenew=${ent.willRenew} sandbox=${ent.isSandbox} '
          'unsub=${ent.unsubscribeDetectedAt} billingIssue=${ent.billingIssueDetectedAt}'} '
      'request=${info.requestDate}',
    );
    if (premium) {
      // When this plan runs out, the store is asked again before locking.
      _syncedUsers.remove(info.originalAppUserId);
      membershipController.setPremium(true);
    } else if (_syncing) {
      // Updates during the store check do not lock; its result decides.
    } else if (!_needsStoreSync(info)) {
      membershipController.setPremium(false);
      if (_premiumPeriodKey != null) {
        _premiumPeriodKey = null;
      }
    } else {
      // Keep the current state until the store has been checked, so a paid
      // plan does not flash locked.
      unawaited(_syncStorePurchases(info.originalAppUserId));
    }
    if (periodChanged) notifyListeners();
    // Bought packs (non-consumables) stay in the purchase history forever.
    final bought = {
      ...info.allPurchasedProductIdentifiers,
      for (final tx in info.nonSubscriptionTransactions) tx.productIdentifier,
    };
    unawaited(characterController.addOwnedPacks([
      for (final pack in CharacterPack.all)
        if (bought.contains(pack.productId) ||
            info.entitlements.active.containsKey('pack_${pack.id}'))
          pack.id,
    ]));
    // Seed purchases not counted yet: the app closed right after paying, or
    // a pending payment was approved later.
    unawaited(
      sunflowerSeedsController.creditStoreTransactions(
        info.nonSubscriptionTransactions,
      ),
    );
  }

  /// Store/RevenueCat error → a code [AppStrings.billingError] has a message
  /// for, so each cause tells the person what went wrong.
  String _purchaseErrorCode(PlatformException error) {
    try {
      switch (PurchasesErrorHelper.getErrorCode(error)) {
        case PurchasesErrorCode.purchaseCancelledError:
          return 'canceled';
        case PurchasesErrorCode.paymentPendingError:
          return 'pending';
        case PurchasesErrorCode.productAlreadyPurchasedError:
          return 'already';
        case PurchasesErrorCode.storeProblemError:
          return 'store_problem';
        case PurchasesErrorCode.purchaseNotAllowedError:
          return 'not_allowed';
        case PurchasesErrorCode.purchaseInvalidError:
          return 'payment_invalid';
        case PurchasesErrorCode.networkError:
        case PurchasesErrorCode.offlineConnectionError:
        case PurchasesErrorCode.productRequestTimeout:
        case PurchasesErrorCode.apiEndpointBlocked:
          return 'network';
        case PurchasesErrorCode.operationAlreadyInProgressError:
          return 'in_progress';
        case PurchasesErrorCode.ineligibleError:
          return 'ineligible';
        case PurchasesErrorCode.receiptAlreadyInUseError:
        case PurchasesErrorCode.receiptInUseByOtherSubscriberError:
        case PurchasesErrorCode.purchaseBelongsToOtherUser:
          return 'other_account';
        case PurchasesErrorCode.invalidReceiptError:
        case PurchasesErrorCode.missingReceiptFileError:
        case PurchasesErrorCode.signatureVerificationFailed:
        case PurchasesErrorCode.unexpectedBackendResponseError:
        case PurchasesErrorCode.unknownBackendError:
        case PurchasesErrorCode.customerInfoError:
          return 'verify_failed';
        case PurchasesErrorCode.productNotAvailableForPurchaseError:
        case PurchasesErrorCode.configurationError:
          return 'not_found';
        default:
          return 'failed';
      }
    } catch (_) {
      return 'failed';
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    if (_configured) {
      Purchases.removeCustomerInfoUpdateListener(_apply);
    }
    super.dispose();
  }
}

final billingController = BillingController();
