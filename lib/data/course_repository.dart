import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/course_bundle.dart';
import '../models/course_summary.dart';

class CourseRepository {
  CollectionReference<Map<String, dynamic>> get _courses =>
      FirebaseFirestore.instance.collection('courses');

  /// Yayınlanan parkur kataloğu (adına göre sıralı).
  Stream<List<CourseSummary>> watchCatalog() {
    return _courses.snapshots().map((snap) {
      final list = snap.docs.map(CourseSummary.fromDoc).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      return list;
    });
  }

  Future<CourseBundle?> fetchCourseBundle(String catalogCourseId) async {
    final doc = await _courses.doc(catalogCourseId).get();
    if (!doc.exists) return null;
    return CourseBundle.fromFirestoreDoc(doc);
  }
}
