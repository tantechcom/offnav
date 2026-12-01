import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../config/admob_ad_units.dart';

class AdsService {
  AdsService._();
  static final AdsService instance = AdsService._();

  bool _initialized = false;
  bool _sessionInterstitialShown = false;

  /// Google’ın resmi test birimleri — yalnızca debug/profile (release dışı).
  static const String _testAndroidInterstitial =
      'ca-app-pub-3940256099942544/1033173712';
  static const String _testIosInterstitial =
      'ca-app-pub-3940256099942544/4411468910';
  static const String _testAndroidRewarded =
      'ca-app-pub-3940256099942544/5224354917';
  static const String _testIosRewarded =
      'ca-app-pub-3940256099942544/1712485313';

  String get _interstitialUnitId {
    if (!kReleaseMode) {
      return Platform.isAndroid ? _testAndroidInterstitial : _testIosInterstitial;
    }
    final prod = Platform.isAndroid
        ? kAdmobProdAndroidInterstitial
        : kAdmobProdIosInterstitial;
    return prod.trim();
  }

  String get _rewardedUnitId {
    if (!kReleaseMode) {
      return Platform.isAndroid ? _testAndroidRewarded : _testIosRewarded;
    }
    final prod = Platform.isAndroid
        ? kAdmobProdAndroidRewarded
        : kAdmobProdIosRewarded;
    return prod.trim();
  }

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    _initialized = true;
    await MobileAds.instance.initialize();
  }

  Future<void> showInterstitialOncePerSession() async {
    if (kIsWeb || _sessionInterstitialShown) return;
    final id = _interstitialUnitId;
    if (id.isEmpty) return;
    await initialize();
    InterstitialAd.load(
      adUnitId: id,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _sessionInterstitialShown = true;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) => ad.dispose(),
            onAdFailedToShowFullScreenContent: (ad, _) => ad.dispose(),
          );
          ad.show();
        },
        onAdFailedToLoad: (_) {},
      ),
    );
  }

  Future<void> showRewarded({
    required VoidCallback onUserEarnedReward,
    VoidCallback? onFailed,
  }) async {
    if (kIsWeb) {
      onFailed?.call();
      return;
    }
    final id = _rewardedUnitId;
    if (id.isEmpty) {
      onFailed?.call();
      return;
    }
    await initialize();
    RewardedAd.load(
      adUnitId: id,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) => ad.dispose(),
            onAdFailedToShowFullScreenContent: (ad, _) => ad.dispose(),
          );
          ad.show(
            onUserEarnedReward: (_, rewardItem) {
              debugPrint('Reward earned: ${rewardItem.amount} ${rewardItem.type}');
              onUserEarnedReward();
            },
          );
        },
        onAdFailedToLoad: (_) {
          onFailed?.call();
        },
      ),
    );
  }
}
