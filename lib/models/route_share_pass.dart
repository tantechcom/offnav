import 'package:cloud_firestore/cloud_firestore.dart';

/// Rota görünürlük modları (doğa koruma ve kontrollü paylaşım).
abstract final class RouteVisibility {
  /// Yalnızca kayıtlı il içindeki keşif listesinde görünür (varsayılan).
  static const String city = 'city';

  /// Özel / Hassas Doğa & Kamp Noktası — il keşfinde hiç görünmez, yalnızca sahibi görür.
  static const String privateOnly = 'private';

  /// Sadece Davet Biletiyle — il keşfinde görünmez; yalnızca 6 haneli bilet sahipleri görür.
  static const String sharedPass = 'shared_pass';

  /// Lider onaylı grup etkinlik rotası — il keşfinde herkese açık.
  static const String publicEvent = 'public';

  /// Katalog rotası.
  static const String catalogAll = 'all';

  static String label(String? v) {
    switch (v) {
      case privateOnly:
        return 'Özel (Hassas Nokta)';
      case sharedPass:
        return 'Sadece Davetli Ekip';
      case publicEvent:
        return 'Etkinlik Rotası (Açık)';
      case catalogAll:
        return 'Katalog';
      case city:
      default:
        return 'İl İçi Keşif';
    }
  }

  static String subtitle(String? v) {
    switch (v) {
      case privateOnly:
        return 'İl keşfinde gizlenir. Yalnızca siz görebilirsiniz.';
      case sharedPass:
        return 'İl keşfinde gizlenir. Yalnızca 6 haneli paylaşım bileti verdiğiniz kişiler erişir.';
      case city:
      default:
        return 'Kayıtlı olduğunuz ildeki OffNav kullanıcıları keşfedebilir.';
    }
  }
}

/// Firestore `routeSharePasses/{code}` — süreli, kişi limitli ve geri alınabilir paylaşım bileti.
class RouteSharePass {
  const RouteSharePass({
    required this.code,
    required this.routeId,
    required this.routeName,
    required this.ownerUid,
    required this.ownerName,
    required this.createdAt,
    this.expiresAt,
    this.maxUses,
    this.usedCount = 0,
    this.allowReshare = false,
    this.revoked = false,
  });

  final String code;
  final String routeId;
  final String routeName;
  final String ownerUid;
  final String ownerName;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final int? maxUses;
  final int usedCount;
  final bool allowReshare;
  final bool revoked;

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now());

  bool get isQuotaFull => maxUses != null && usedCount >= maxUses!;

  bool get isActive => !revoked && !isExpired && !isQuotaFull;

  factory RouteSharePass.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    return RouteSharePass(
      code: doc.id,
      routeId: m['routeId'] as String? ?? '',
      routeName: m['routeName'] as String? ?? 'Rota',
      ownerUid: m['ownerUid'] as String? ?? '',
      ownerName: m['ownerName'] as String? ?? 'Sürücü',
      createdAt: (m['createdAt'] as Timestamp?)?.toDate() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      expiresAt: (m['expiresAt'] as Timestamp?)?.toDate(),
      maxUses: (m['maxUses'] as num?)?.toInt(),
      usedCount: (m['usedCount'] as num?)?.toInt() ?? 0,
      allowReshare: m['allowReshare'] as bool? ?? false,
      revoked: m['revoked'] as bool? ?? false,
    );
  }
}

/// Firestore `users/{uid}/sharedRoutes/{routeId}` — kullanıcıyla paylaşılan bölge içi/dışı rota özeti.
class SharedRouteEntry {
  const SharedRouteEntry({
    required this.routeId,
    required this.routeName,
    required this.ownerUid,
    required this.ownerName,
    required this.passCode,
    required this.grantedAt,
    this.expiresAt,
    this.allowReshare = false,
  });

  final String routeId;
  final String routeName;
  final String ownerUid;
  final String ownerName;
  final String passCode;
  final DateTime grantedAt;
  final DateTime? expiresAt;
  final bool allowReshare;

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now());

  factory SharedRouteEntry.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    return SharedRouteEntry(
      routeId: doc.id,
      routeName: m['routeName'] as String? ?? 'Paylaşılan Rota',
      ownerUid: m['ownerUid'] as String? ?? '',
      ownerName: m['ownerName'] as String? ?? 'Sürücü',
      passCode: m['passCode'] as String? ?? '',
      grantedAt: (m['grantedAt'] as Timestamp?)?.toDate() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      expiresAt: (m['expiresAt'] as Timestamp?)?.toDate(),
      allowReshare: m['allowReshare'] as bool? ?? false,
    );
  }
}
