import 'package:cloud_firestore/cloud_firestore.dart';

import 'course_summary.dart';
import 'route_checkpoint.dart';
import 'route_doc.dart';
import 'route_poi.dart';

/// Katalog parkuru veya cihaza indirilmiş JSON paket içeriği.
class CourseBundle {
  const CourseBundle({
    required this.catalogCourseId,
    required this.name,
    this.description,
    this.encodedPolyline,
    this.centerLat,
    this.centerLng,
    this.defaultZoom,
    this.routePois,
    this.checkpoints,
    /// GPS kaydında kayıt başlat–durdur arası süre (saniye); yalnız yerel rotalar.
    this.recordingDurationSeconds,
    /// Yerel `user_route_*` paketinin son halinin Firestore `routes` koleksiyonuna yazılıp yazılmadığı.
    this.syncedToCloud = false,
    /// `city` | `private` | `shared_pass` | `public` | `all`
    this.visibility = 'city',
    /// Paylaşım biletiyle geldiyse yeniden paylaşma kilidi (`false` ise paylaşım kapalı).
    this.allowReshare = true,
    /// Faz 5 — Rota zorluk ve garaj donanım gereksinimleri
    this.difficulty,
    this.recommendedTire,
    this.requiresWinch = false,
    this.requiresLowRange = false,
    this.recordedVehicleName,
  });

  final String catalogCourseId;
  final String name;
  final String? description;
  final String? encodedPolyline;
  final double? centerLat;
  final double? centerLng;
  final double? defaultZoom;
  /// Yerel kullanıcı rotasındaki manuel işaretler (Firestore katalogda genelde yok).
  final List<RoutePoi>? routePois;
  /// Rota üzerindeki otomatik/doğrulanmış checkpoint noktaları (segment kopuklukları dahil).
  final List<RouteCheckpoint>? checkpoints;
  final int? recordingDurationSeconds;
  final bool syncedToCloud;
  final String visibility;
  final bool allowReshare;
  final String? difficulty;
  final String? recommendedTire;
  final bool requiresWinch;
  final bool requiresLowRange;
  final String? recordedVehicleName;

  CourseBundle copyWith({
    String? catalogCourseId,
    String? name,
    String? description,
    String? encodedPolyline,
    double? centerLat,
    double? centerLng,
    double? defaultZoom,
    List<RoutePoi>? routePois,
    List<RouteCheckpoint>? checkpoints,
    int? recordingDurationSeconds,
    bool? syncedToCloud,
    String? visibility,
    bool? allowReshare,
    String? difficulty,
    String? recommendedTire,
    bool? requiresWinch,
    bool? requiresLowRange,
    String? recordedVehicleName,
  }) {
    return CourseBundle(
      catalogCourseId: catalogCourseId ?? this.catalogCourseId,
      name: name ?? this.name,
      description: description ?? this.description,
      encodedPolyline: encodedPolyline ?? this.encodedPolyline,
      centerLat: centerLat ?? this.centerLat,
      centerLng: centerLng ?? this.centerLng,
      defaultZoom: defaultZoom ?? this.defaultZoom,
      routePois: routePois ?? this.routePois,
      checkpoints: checkpoints ?? this.checkpoints,
      recordingDurationSeconds:
          recordingDurationSeconds ?? this.recordingDurationSeconds,
      syncedToCloud: syncedToCloud ?? this.syncedToCloud,
      visibility: visibility ?? this.visibility,
      allowReshare: allowReshare ?? this.allowReshare,
      difficulty: difficulty ?? this.difficulty,
      recommendedTire: recommendedTire ?? this.recommendedTire,
      requiresWinch: requiresWinch ?? this.requiresWinch,
      requiresLowRange: requiresLowRange ?? this.requiresLowRange,
      recordedVehicleName: recordedVehicleName ?? this.recordedVehicleName,
    );
  }

  bool get hasPolyline =>
      encodedPolyline != null && encodedPolyline!.trim().isNotEmpty;

  factory CourseBundle.fromFirestoreDoc(
      DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    double? lat = (m['centerLat'] as num?)?.toDouble();
    double? lng = (m['centerLng'] as num?)?.toDouble();
    final geo = m['center'];
    if (geo is GeoPoint) {
      lat = geo.latitude;
      lng = geo.longitude;
    }
    return CourseBundle(
      catalogCourseId: d.id,
      name: m['name'] as String? ?? 'Adsız parkur',
      description: m['description'] as String?,
      encodedPolyline: m['encodedPolyline'] as String?,
      centerLat: lat,
      centerLng: lng,
      defaultZoom: (m['defaultZoom'] as num?)?.toDouble(),
      routePois: _routePoisFromDynamic(m['routePois']),
      checkpoints: _checkpointsFromDynamic(m['checkpoints']),
      recordingDurationSeconds: (m['recordingDurationSeconds'] as num?)?.toInt(),
      visibility: m['visibility'] as String? ?? 'all',
      difficulty: m['difficulty'] as String?,
      recommendedTire: m['recommendedTire'] as String?,
      requiresWinch: m['requiresWinch'] as bool? ?? false,
      requiresLowRange: m['requiresLowRange'] as bool? ?? false,
      recordedVehicleName: m['recordedVehicleName'] as String?,
    );
  }

  factory CourseBundle.fromSummary(CourseSummary summary) {
    return CourseBundle(
      catalogCourseId: summary.id,
      name: summary.name,
      description: summary.description,
      encodedPolyline: summary.encodedPolyline,
      centerLat: summary.centerLat,
      centerLng: summary.centerLng,
      defaultZoom: summary.defaultZoom,
      visibility: 'all',
    );
  }

  factory CourseBundle.fromRouteDoc(RouteDoc r, {bool allowReshare = true}) {
    return CourseBundle(
      catalogCourseId: r.id,
      name: r.name,
      description: r.description,
      encodedPolyline: r.encodedPolyline,
      routePois: r.routePois,
      checkpoints: r.checkpoints,
      recordingDurationSeconds: r.recordingDurationSeconds,
      syncedToCloud: true,
      visibility: r.visibility,
      allowReshare: allowReshare,
      difficulty: r.difficulty,
      recommendedTire: r.recommendedTire,
      requiresWinch: r.requiresWinch,
      requiresLowRange: r.requiresLowRange,
      recordedVehicleName: r.recordedVehicleName,
    );
  }

  Map<String, dynamic> toJson() => {
        'catalogCourseId': catalogCourseId,
        'name': name,
        'description': description,
        'encodedPolyline': encodedPolyline,
        'centerLat': centerLat,
        'centerLng': centerLng,
        'defaultZoom': defaultZoom,
        'syncedToCloud': syncedToCloud,
        'visibility': visibility,
        'allowReshare': allowReshare,
        if (difficulty != null) 'difficulty': difficulty,
        if (recommendedTire != null) 'recommendedTire': recommendedTire,
        if (requiresWinch) 'requiresWinch': requiresWinch,
        if (requiresLowRange) 'requiresLowRange': requiresLowRange,
        if (recordedVehicleName != null)
          'recordedVehicleName': recordedVehicleName,
        if (recordingDurationSeconds != null)
          'recordingDurationSeconds': recordingDurationSeconds,
        if (routePois != null && routePois!.isNotEmpty)
          'routePois': routePois!.map((e) => e.toJson()).toList(),
        if (checkpoints != null && checkpoints!.isNotEmpty)
          'checkpoints': checkpoints!.map((e) => e.toJson()).toList(),
      };

  factory CourseBundle.fromJson(Map<String, dynamic> m) {
    return CourseBundle(
      catalogCourseId: m['catalogCourseId'] as String? ?? '',
      name: m['name'] as String? ?? 'Adsız parkur',
      description: m['description'] as String?,
      encodedPolyline: m['encodedPolyline'] as String?,
      centerLat: (m['centerLat'] as num?)?.toDouble(),
      centerLng: (m['centerLng'] as num?)?.toDouble(),
      defaultZoom: (m['defaultZoom'] as num?)?.toDouble(),
      routePois: _routePoisFromDynamic(m['routePois']),
      checkpoints: _checkpointsFromDynamic(m['checkpoints']),
      recordingDurationSeconds:
          (m['recordingDurationSeconds'] as num?)?.toInt(),
      syncedToCloud: m['syncedToCloud'] as bool? ?? false,
      visibility: m['visibility'] as String? ?? 'city',
      allowReshare: m['allowReshare'] as bool? ?? true,
      difficulty: m['difficulty'] as String?,
      recommendedTire: m['recommendedTire'] as String?,
      requiresWinch: m['requiresWinch'] as bool? ?? false,
      requiresLowRange: m['requiresLowRange'] as bool? ?? false,
      recordedVehicleName: m['recordedVehicleName'] as String?,
    );
  }
}

List<RoutePoi>? _routePoisFromDynamic(dynamic v) {
  if (v is! List) return null;
  final out = <RoutePoi>[];
  for (final e in v) {
    if (e is Map) {
      out.add(RoutePoi.fromJson(Map<String, dynamic>.from(e)));
    }
  }
  return out.isEmpty ? null : out;
}

List<RouteCheckpoint>? _checkpointsFromDynamic(dynamic v) {
  if (v is! List) return null;
  final out = <RouteCheckpoint>[];
  for (final e in v) {
    if (e is Map) {
      out.add(RouteCheckpoint.fromJson(Map<String, dynamic>.from(e)));
    }
  }
  return out.isEmpty ? null : out;
}
