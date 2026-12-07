import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:quotation/ads/ad_consent.dart';
import 'package:quotation/ads/ad_units.dart';

/// Rewarded ad used to unlock a shop character.
class InterstitialAds {
  static RewardedAd? _ready;

  /// The load in flight; completes true when an ad is ready.
  static Completer<bool>? _loading;

  /// A failed load tries again by itself, waiting longer each time, so the
  /// next tap usually finds an ad ready.
  static Timer? _retry;
  static int _failures = 0;
  static const _retryDelays = [
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
  ];

  /// Starts loading one ad if none is ready or loading. The future completes
  /// when that load ends: true when an ad is ready.
  static Future<bool> preload() {
    if (_ready != null) return Future.value(true);
    final inFlight = _loading;
    if (inFlight != null) return inFlight.future;
    final loading = _loading = Completer<bool>();
    _retry?.cancel();
    unawaited(_load(loading));
    return loading.future;
  }

  static Future<void> _load(Completer<bool> loading) async {
    void finish(bool ok) {
      if (identical(_loading, loading)) _loading = null;
      if (!loading.isCompleted) loading.complete(ok);
    }

    if (!await AdConsent.canShowAds()) {
      finish(false);
      return;
    }
    RewardedAd.load(
      adUnitId: AdUnits.rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _ready = ad;
          _failures = 0;
          finish(true);
        },
        onAdFailedToLoad: (error) {
          _ready = null;
          debugPrint('RewardedAds: $error');
          _scheduleRetry();
          finish(false);
        },
      ),
    );
  }

  static void _scheduleRetry() {
    final delay = _retryDelays[_failures.clamp(0, _retryDelays.length - 1)];
    _failures++;
    _retry?.cancel();
    _retry = Timer(delay, () => unawaited(preload()));
  }

  /// A rewarded ad is loaded and can be shown now.
  static bool get isReady => _ready != null;

  /// Waits up to [timeout] for an ad, loading one now if needed.
  /// True when one is ready to show.
  static Future<bool> ensureLoaded({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (_ready != null) return true;
    try {
      return await preload().timeout(timeout);
    } on TimeoutException {
      // The load keeps going; a later tap can still use it.
      return _ready != null;
    }
  }

  /// Shows one rewarded ad. True only after the reward is granted.
  static Future<bool> show() async {
    final ad = _ready;
    if (ad == null) {
      unawaited(preload());
      return false;
    }
    _ready = null;
    final done = Completer<bool>();
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (shown) {
        shown.dispose();
        unawaited(preload());
        if (!done.isCompleted) done.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (shown, error) {
        shown.dispose();
        debugPrint('RewardedAds show: $error');
        unawaited(preload());
        if (!done.isCompleted) done.complete(false);
      },
    );
    await ad.show(
      onUserEarnedReward: (shown, reward) {
        earned = true;
      },
    );
    return done.future;
  }
}
