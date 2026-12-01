import 'package:cloud_firestore/cloud_firestore.dart';

/// `users/{uid}/downloadedCourses/{docId}` — katalog referansı + meta.
class UserDownloadedCourse {
  const UserDownloadedCourse({
    required this.id,
    required this.catalogCourseId,
    required this.name,
    this.description,
    this.downloadedAt,
  });

  final String id;
  final String catalogCourseId;
  final String name;
  final String? description;
  final DateTime? downloadedAt;

  factory UserDownloadedCourse.fromDoc(
      DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return UserDownloadedCourse(
      id: d.id,
      catalogCourseId: m['catalogCourseId'] as String? ?? '',
      name: m['name'] as String? ?? 'Adsız parkur',
      description: m['description'] as String?,
      downloadedAt: (m['downloadedAt'] as Timestamp?)?.toDate(),
    );
  }
}
