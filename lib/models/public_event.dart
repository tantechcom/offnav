import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore `publicEvents/{id}` — şehir filtreli ve misafir kodlu buluşma etkinliği.
class PublicEvent {
  const PublicEvent({
    required this.id,
    required this.title,
    required this.description,
    required this.organizerUid,
    required this.organizerName,
    required this.startAt,
    this.endAt,
    this.locationName,
    required this.createdAt,
    this.cityId,
    this.meetLat,
    this.meetLng,
    this.status = 'published',
    this.amenitiesShopping = false,
    this.amenitiesFuel = false,
    this.guestInviteCode,
    this.linkedRouteId,
    this.linkedRouteName,
    this.eventRoomId,
  });

  final String id;
  final String title;
  final String description;
  final String organizerUid;
  final String organizerName;
  final DateTime startAt;
  final DateTime? endAt;
  /// Buluşma yeri tarifi (on-road, parkur girişi değil).
  final String? locationName;
  final DateTime createdAt;
  /// İl plaka kodu (01–81); görünürlük kullanıcı `cityId` veya misafir davet kodu ile eşleşir.
  final String? cityId;
  final double? meetLat;
  final double? meetLng;
  /// `published` | `cancelled`
  final String status;
  final bool amenitiesShopping;
  final bool amenitiesFuel;
  /// Farklı ilden davet edilen ekiplerin il değiştirmeden katılması için 6 haneli kod.
  final String? guestInviteCode;
  /// Etkinliğe bağlı rota ID'si (varsa davetli ekiplere süreli rota erişimi de tanımlanır).
  final String? linkedRouteId;
  final String? linkedRouteName;
  /// Faz 6 — Grup etkinlik kayıt odası (`eventRooms/{id}`).
  final String? eventRoomId;

  bool get isCancelled => status == 'cancelled';

  /// Eski kayıtlarda koordinat yoksa kartta önizleme gösterme.
  bool get hasValidMeetPoint {
    final lat = meetLat;
    final lng = meetLng;
    if (lat == null || lng == null) return false;
    if (lat == 0 && lng == 0) return false;
    return true;
  }

  factory PublicEvent.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    final start = m['startAt'];
    final end = m['endAt'];
    final created = m['createdAt'];
    DateTime parseTs(dynamic v) {
      if (v is Timestamp) return v.toDate();
      return DateTime.fromMillisecondsSinceEpoch(0);
    }

    final lat = (m['meetLat'] as num?)?.toDouble();
    final lng = (m['meetLng'] as num?)?.toDouble();
    return PublicEvent(
      id: d.id,
      title: m['title'] as String? ?? 'Etkinlik',
      description: m['description'] as String? ?? '',
      organizerUid: m['organizerUid'] as String? ?? '',
      organizerName: m['organizerName'] as String? ?? '',
      startAt: parseTs(start),
      endAt: end is Timestamp ? end.toDate() : null,
      locationName: (m['locationName'] as String?)?.trim().isEmpty == true
          ? null
          : m['locationName'] as String?,
      createdAt: created is Timestamp ? created.toDate() : parseTs(created),
      cityId: (m['cityId'] as String?)?.trim().isEmpty == true
          ? null
          : m['cityId'] as String?,
      meetLat: lat,
      meetLng: lng,
      status: m['status'] as String? ?? 'published',
      amenitiesShopping: m['amenitiesShopping'] as bool? ?? false,
      amenitiesFuel: m['amenitiesFuel'] as bool? ?? false,
      guestInviteCode:
          (m['guestInviteCode'] as String?)?.trim().isEmpty == true
              ? null
              : m['guestInviteCode'] as String?,
      linkedRouteId: (m['linkedRouteId'] as String?)?.trim().isEmpty == true
          ? null
          : m['linkedRouteId'] as String?,
      linkedRouteName:
          (m['linkedRouteName'] as String?)?.trim().isEmpty == true
              ? null
              : m['linkedRouteName'] as String?,
      eventRoomId: (m['eventRoomId'] as String?)?.trim().isEmpty == true
          ? null
          : m['eventRoomId'] as String?,
    );
  }
}
