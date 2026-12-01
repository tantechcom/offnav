/// Kullanıcı rotası üzerinde manuel işaret (engel, not vb.).
class RoutePoi {
  const RoutePoi({
    required this.latitude,
    required this.longitude,
    required this.note,
    this.category,
  });

  final double latitude;
  final double longitude;
  final String note;
  /// Örn: `fallen_tree`, `mud`, `rocky`, `other`
  final String? category;

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        'note': note,
        if (category != null && category!.isNotEmpty) 'category': category,
      };

  factory RoutePoi.fromJson(Map<String, dynamic> m) {
    return RoutePoi(
      latitude: (m['latitude'] as num).toDouble(),
      longitude: (m['longitude'] as num).toDouble(),
      note: m['note'] as String? ?? '',
      category: m['category'] as String?,
    );
  }

  String get categoryLabelTr => switch (category) {
        'fallen_tree' => 'Ağaç / engel',
        'mud' => 'Çamur',
        'quick_risk' => 'Tehlike',
        'rocky' => 'Taşlık',
        'junction' => 'Kavşak / sapak',
        'camp_water' => 'Kamp / su',
        _ => 'Diğer',
      };
}
