import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Kayıt ve rota takibi sırasında araç ekranının kendiliğinden kapanmasını önler.
abstract final class ScreenWakeService {
  static const _channel = MethodChannel('com.offnav/screen');

  static Future<void> setKeepOn(bool keepOn) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<bool>('setKeepScreenOn', {'keepOn': keepOn});
    } catch (_) {
      // Desteklenmeyen masaüstü / test ortamlarında sessizce geç.
    }
  }
}
