import 'package:cloud_firestore/cloud_firestore.dart';

/// Katalogdaki bir parkur özeti (`courses/{id}`).
class CourseSummary {
  const CourseSummary({
    required this.id,
    required this.name,
    this.description,
    this.encodedPolyline,
    this.centerLat,
    this.centerLng,
    this.defaultZoom,
  });

  final String id;
  final String name;
  final String? description;

  /// Google Encoded Polyline — rota çizgisi (opsiyonel).
  final String? encodedPolyline;
  final double? centerLat;
  final double? centerLng;
  final double? defaultZoom;

  bool get hasPolyline =>
      encodedPolyline != null && encodedPolyline!.trim().isNotEmpty;

  factory CourseSummary.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    double? lat = (m['centerLat'] as num?)?.toDouble();
    double? lng = (m['centerLng'] as num?)?.toDouble();
    final geo = m['center'];
    if (geo is GeoPoint) {
      lat = geo.latitude;
      lng = geo.longitude;
    }
    return CourseSummary(
      id: d.id,
      name: m['name'] as String? ?? 'Adsız parkur',
      description: m['description'] as String?,
      encodedPolyline: m['encodedPolyline'] as String?,
      centerLat: lat,
      centerLng: lng,
      defaultZoom: (m['defaultZoom'] as num?)?.toDouble(),
    );
  }
}
