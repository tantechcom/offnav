import 'package:cloud_firestore/cloud_firestore.dart';

/// `publicEvents/{id}/attendees/{uid}` dokümanı.
class EventAttendee {
  const EventAttendee({
    required this.uid,
    required this.displayName,
    this.joinedAt,
  });

  final String uid;
  final String displayName;
  final DateTime? joinedAt;

  factory EventAttendee.fromDoc(
    String uid,
    DocumentSnapshot<Map<String, dynamic>> d,
  ) {
    final m = d.data() ?? {};
    final ja = m['joinedAt'];
    return EventAttendee(
      uid: uid,
      displayName: (m['displayName'] as String?)?.trim().isNotEmpty == true
          ? (m['displayName'] as String).trim()
          : 'Katılımcı',
      joinedAt: ja is Timestamp ? ja.toDate() : null,
    );
  }
}
