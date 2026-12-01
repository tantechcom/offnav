import 'package:cloud_firestore/cloud_firestore.dart';

import 'route_checkpoint.dart';
import 'route_poi.dart';

/// Firestore `routes/{id}` — şehir filtreli ve kontrollü paylaşımlı rota paketi.
class RouteDoc {
  const RouteDoc({
    required this.id,
    required this.type,
    required this.ownerUid,
    required this.ownerName,
    required this.cityId,
    required this.visibility,
    required this.name,
    this.description,
    this.encodedPolyline,
    this.routePois,
    this.checkpoints,
    this.recordingDurationSeconds,
    this.difficulty,
    this.recommendedTire,
    this.requiresWinch = false,
    this.requiresLowRange = false,
    this.recordedVehicleName,
    this.groupId = '',
    this.likeCount = 0,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  /// `user` | `catalog` | `event`
  final String type;
  final String ownerUid;
  final String ownerName;
  /// İl plaka kodu `01–81` (string); görünürlük şehir eşleşmesiyle.
  final String cityId;
  /// `city` | `private` | `shared_pass` | `public` | `all`
  final String visibility;

  final String name;
  final String? description;
  final String? encodedPolyline;
  final List<RoutePoi>? routePois;
  final List<RouteCheckpoint>? checkpoints;
  final int? recordingDurationSeconds;

  /// Faz 5 — Rota donanım gereksinimleri ve zorluk
  final String? difficulty;
  final String? recommendedTire;
  final bool requiresWinch;
  final bool requiresLowRange;
  final String? recordedVehicleName;

  /// Faz 6 — Gelecek grup mimarisi tohumu
  final String groupId;

  /// Topluluk beğenisi sayısı (`routes/{id}/likes` ile senkron tutulur).
  final int likeCount;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isAllVisible => visibility == 'all';

  factory RouteDoc.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return RouteDoc(
      id: d.id,
      type: m['type'] as String? ?? 'user',
      ownerUid: m['ownerUid'] as String? ?? '',
      ownerName: m['ownerName'] as String? ?? '',
      cityId: m['cityId'] as String? ?? '',
      visibility: m['visibility'] as String? ?? 'city',
      name: m['name'] as String? ?? 'Rota',
      description: (m['description'] as String?)?.trim().isEmpty == true
          ? null
          : m['description'] as String?,
      encodedPolyline: (m['encodedPolyline'] as String?)?.trim().isEmpty == true
          ? null
          : m['encodedPolyline'] as String?,
      routePois: _routePoisFromDynamic(m['routePois']),
      checkpoints: _checkpointsFromDynamic(m['checkpoints']),
      recordingDurationSeconds:
          (m['recordingDurationSeconds'] as num?)?.toInt(),
      difficulty: m['difficulty'] as String?,
      recommendedTire: m['recommendedTire'] as String?,
      requiresWinch: m['requiresWinch'] as bool? ?? false,
      requiresLowRange: m['requiresLowRange'] as bool? ?? false,
      recordedVehicleName: m['recordedVehicleName'] as String?,
      groupId: m['groupId'] as String? ?? '',
      likeCount: (m['likeCount'] as num?)?.toInt() ?? 0,
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (m['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  static List<RoutePoi>? _routePoisFromDynamic(dynamic v) {
    if (v is! List) return null;
    final out = <RoutePoi>[];
    for (final e in v) {
      if (e is Map) {
        out.add(RoutePoi.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return out.isEmpty ? null : out;
  }

  static List<RouteCheckpoint>? _checkpointsFromDynamic(dynamic v) {
    if (v is! List) return null;
    final out = <RouteCheckpoint>[];
    for (final e in v) {
      if (e is Map) {
        out.add(RouteCheckpoint.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return out.isEmpty ? null : out;
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'ownerUid': ownerUid,
        'ownerName': ownerName,
        'cityId': cityId,
        'visibility': visibility,
        'groupId': groupId,
        'name': name,
        'description': description,
        'encodedPolyline': encodedPolyline,
        if (difficulty != null) 'difficulty': difficulty,
        if (recommendedTire != null) 'recommendedTire': recommendedTire,
        'requiresWinch': requiresWinch,
        'requiresLowRange': requiresLowRange,
        if (recordedVehicleName != null)
          'recordedVehicleName': recordedVehicleName,
        if (recordingDurationSeconds != null)
          'recordingDurationSeconds': recordingDurationSeconds,
        if (routePois != null && routePois!.isNotEmpty)
          'routePois': routePois!.map((e) => e.toJson()).toList(),
        if (checkpoints != null && checkpoints!.isNotEmpty)
          'checkpoints': checkpoints!.map((e) => e.toJson()).toList(),
      };
}
