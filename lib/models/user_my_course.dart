import 'package:cloud_firestore/cloud_firestore.dart';

/// `users/{uid}/myCourses/{docId}` — Parkurlarım kaydı.
class UserMyCourse {
  const UserMyCourse({
    required this.id,
    required this.name,
    this.catalogCourseId,
    this.description,
    this.savedAt,
    this.promotedFromDownloadId,
  });

  final String id;
  final String name;
  final String? catalogCourseId;
  final String? description;
  final DateTime? savedAt;
  final String? promotedFromDownloadId;

  factory UserMyCourse.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return UserMyCourse(
      id: d.id,
      name: m['name'] as String? ?? 'Adsız parkur',
      catalogCourseId: m['catalogCourseId'] as String?,
      description: m['description'] as String?,
      savedAt: (m['savedAt'] as Timestamp?)?.toDate(),
      promotedFromDownloadId: m['promotedFromDownloadId'] as String?,
    );
  }
}
