import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Arazi kayıt ve takip modları için platforma uygun kesintisiz GPS ayarları.
abstract final class FieldLocationSettings {
  /// Rota kaydı açıkken ekran kapansa veya telefon görüşmesi gelse bile
  /// Android Foreground Service + WakeLock ile GPS akışını canlı tutar.
  static LocationSettings recording({int distanceFilterMeters = 8}) {
    if (kIsWeb) {
      return LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterMeters,
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: distanceFilterMeters,
          intervalDuration: const Duration(seconds: 3),
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'OffNav Rota Kaydı Sürüyor',
            notificationText:
                'Ekran kapalıyken veya görüşme sırasında GPS izi kaydedilmeye devam ediyor.',
            enableWakeLock: true,
            setOngoing: true,
          ),
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return AppleSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: distanceFilterMeters,
          activityType: ActivityType.automotiveNavigation,
          pauseLocationUpdatesAutomatically: false,
          showBackgroundLocationIndicator: true,
          allowBackgroundLocationUpdates: true,
        );
      default:
        return LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: distanceFilterMeters,
        );
    }
  }

  /// Rota takip HUD ekranı için yüksek hassasiyetli ön plan ayarları.
  static LocationSettings navigation({int distanceFilterMeters = 5}) {
    if (kIsWeb) {
      return LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterMeters,
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: distanceFilterMeters,
          intervalDuration: const Duration(seconds: 2),
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return AppleSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: distanceFilterMeters,
          activityType: ActivityType.automotiveNavigation,
          pauseLocationUpdatesAutomatically: false,
        );
      default:
        return LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: distanceFilterMeters,
        );
    }
  }
}
