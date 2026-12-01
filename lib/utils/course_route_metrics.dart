import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:geolocator/geolocator.dart';

import '../models/course_bundle.dart';

/// Encoded polyline üzerinden yaklaşık rota uzunluğu (km).
double polylineLengthKmFromEncoded(String? encoded) {
  if (encoded == null || encoded.trim().isEmpty) return 0;
  final pts = PolylinePoints.decodePolyline(encoded);
  if (pts.length < 2) return 0;
  var m = 0.0;
  for (var i = 1; i < pts.length; i++) {
    m += Geolocator.distanceBetween(
      pts[i - 1].latitude,
      pts[i - 1].longitude,
      pts[i].latitude,
      pts[i].longitude,
    );
  }
  return m / 1000;
}

/// Eski JSON’da `recordingDurationSeconds` yoksa polyline’dan kabaca süre (≈15 km/h).
/// Yalnız gösterim; gerçek kayıt süresi için `recordingDurationSeconds` tercih edilir.
int? estimatedSecondsFromEncodedPolyline(String? encoded) {
  final km = polylineLengthKmFromEncoded(encoded);
  if (km <= 0) return null;
  final sec = (km / 15.0 * 3600).round();
  return sec < 1 ? 1 : sec;
}

/// Keşif kartı / detay: önce kayıtlı saniye, yoksa tahmin.
int? effectiveRecordingSecondsForDisplay(CourseBundle b) {
  final s = b.recordingDurationSeconds;
  if (s != null && s > 0) return s;
  return estimatedSecondsFromEncodedPolyline(b.encodedPolyline);
}

/// Keşif / detayda demo ile uyumlu süre etiketi (`2s 15dk`, `8 dk`, `45 sn`).
String formatRecordingDurationLabel(int? seconds) {
  if (seconds == null || seconds <= 0) return '—';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  if (h > 0) {
    return '${h}s ${m}dk';
  }
  if (m > 0) {
    return '$m dk';
  }
  return '$s sn';
}
