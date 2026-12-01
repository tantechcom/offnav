import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Google Encoded Polyline Algorithm ile çoklu nokta → tek satır string.
/// https://developers.google.com/maps/documentation/utilities/polylinealgorithm
String encodePolyline(List<LatLng> points) {
  if (points.isEmpty) return '';
  final buf = StringBuffer();
  var lastLat = 0;
  var lastLng = 0;
  for (final p in points) {
    final lat = (p.latitude * 1e5).round();
    final lng = (p.longitude * 1e5).round();
    _encodeDiff(lat - lastLat, buf);
    _encodeDiff(lng - lastLng, buf);
    lastLat = lat;
    lastLng = lng;
  }
  return buf.toString();
}

void _encodeDiff(int v, StringBuffer buffer) {
  var x = v < 0 ? ~(v << 1) : (v << 1);
  while (x >= 0x20) {
    buffer.writeCharCode((0x20 | (x & 0x1f)) + 63);
    x >>= 5;
  }
  buffer.writeCharCode(x + 63);
}
