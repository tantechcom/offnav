/// Rota izi üzerindeki tutarlı kontrol / çapa noktası (otomatik veya sürücü onaylı).
class RouteCheckpoint {
  const RouteCheckpoint({
    required this.id,
    required this.pointIndex,
    required this.latitude,
    required this.longitude,
    this.isVerified = false,
    this.startsNewSegment = false,
    this.label,
    this.createdAtMs,
  });

  /// 1 tabanlı sıra numarası (`CP-1`, `CP-2`, ...).
  final int id;

  /// `trackPoints` dizisindeki karşılık gelen indeks.
  final int pointIndex;

  final double latitude;
  final double longitude;

  /// Sürücü tarafından manuel onaylanmış / doğrulanmış konum mu?
  final bool isVerified;

  /// `true` ise bu noktadan önceki iz ile bu nokta arasına düz çizgi çekilmez (ayrı segment).
  final bool startsNewSegment;

  final String? label;
  final int? createdAtMs;

  String get codeLabel => 'CP-$id';

  String get displayTitle {
    final l = (label ?? '').trim();
    if (l.isNotEmpty) return '$codeLabel · $l';
    return isVerified ? '$codeLabel · Doğrulanmış' : '$codeLabel · Otomatik';
  }

  RouteCheckpoint copyWith({
    int? id,
    int? pointIndex,
    double? latitude,
    double? longitude,
    bool? isVerified,
    bool? startsNewSegment,
    String? label,
    int? createdAtMs,
  }) {
    return RouteCheckpoint(
      id: id ?? this.id,
      pointIndex: pointIndex ?? this.pointIndex,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isVerified: isVerified ?? this.isVerified,
      startsNewSegment: startsNewSegment ?? this.startsNewSegment,
      label: label ?? this.label,
      createdAtMs: createdAtMs ?? this.createdAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'pointIndex': pointIndex,
        'latitude': latitude,
        'longitude': longitude,
        'isVerified': isVerified,
        if (startsNewSegment) 'startsNewSegment': true,
        if (label != null && label!.trim().isNotEmpty) 'label': label!.trim(),
        if (createdAtMs != null) 'createdAtMs': createdAtMs,
      };

  factory RouteCheckpoint.fromJson(Map<String, dynamic> m) {
    return RouteCheckpoint(
      id: (m['id'] as num?)?.toInt() ?? 1,
      pointIndex: (m['pointIndex'] as num?)?.toInt() ?? 0,
      latitude: (m['latitude'] as num).toDouble(),
      longitude: (m['longitude'] as num).toDouble(),
      isVerified: m['isVerified'] as bool? ?? false,
      startsNewSegment: m['startsNewSegment'] as bool? ?? false,
      label: m['label'] as String?,
      createdAtMs: (m['createdAtMs'] as num?)?.toInt(),
    );
  }
}
