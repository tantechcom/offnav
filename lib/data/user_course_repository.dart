import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/course_bundle.dart';
import '../models/course_summary.dart';
import '../models/membership_plan.dart';
import '../models/user_downloaded_course.dart';
import '../models/user_my_course.dart';
import '../models/user_profile.dart';
import '../services/course_local_store.dart';
import 'course_library_exception.dart';
import 'course_repository.dart';
import 'route_repository.dart';
import 'user_repository.dart';

/// Kullanıcının indirilen parkurları ve Parkurlarım kayıtları.
class UserCourseRepository {
  UserCourseRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    CourseRepository? courseRepository,
    RouteRepository? routeRepository,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _courseRepository = courseRepository ?? CourseRepository(),
        _routeRepository = routeRepository ?? RouteRepository();

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final CourseRepository _courseRepository;
  final RouteRepository _routeRepository;
  final UserRepository _userRepository = UserRepository();

  String? get _uid => _auth.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> _downloadedCol(String uid) =>
      _db.collection('users').doc(uid).collection('downloadedCourses');

  CollectionReference<Map<String, dynamic>> _myCol(String uid) =>
      _db.collection('users').doc(uid).collection('myCourses');

  Stream<List<UserDownloadedCourse>> watchDownloaded() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);

    return _downloadedCol(uid).snapshots().map((snap) {
      final list = snap.docs.map(UserDownloadedCourse.fromDoc).toList();
      list.sort((a, b) {
        final ta = a.downloadedAt;
        final tb = b.downloadedAt;
        if (ta == null && tb == null) return 0;
        if (ta == null) return 1;
        if (tb == null) return -1;
        return tb.compareTo(ta);
      });
      return list;
    });
  }

  Stream<List<UserMyCourse>> watchMyCourses() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);

    return _myCol(uid).snapshots().map((snap) {
      final list = snap.docs.map(UserMyCourse.fromDoc).toList();
      list.sort((a, b) {
        final ta = a.savedAt;
        final tb = b.savedAt;
        if (ta == null && tb == null) return 0;
        if (ta == null) return 1;
        if (tb == null) return -1;
        return tb.compareTo(ta);
      });
      return list;
    });
  }

  /// Firestore kaydı + katalog veya topluluk rotasından (`routes`) tam paketi cihaza yazar.
  Future<void> addDownload({
    required MembershipPlan plan,
    UserProfile? profileForRewards,
    required int currentDownloadedCount,
    required List<UserDownloadedCourse> existingDownloaded,
    required CourseSummary course,
    CourseBundle? fallbackBundle,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');

    final max = profileForRewards?.effectiveMaxDownloadedCourses ??
        plan.maxDownloadedCourses;
    if (max != null && currentDownloadedCount >= max) {
      throw DownloadLimitReachedException(plan, max, currentDownloadedCount);
    }
    if (existingDownloaded.any((e) => e.catalogCourseId == course.id)) {
      throw const DuplicateDownloadException();
    }

    CourseBundle? full = await _courseRepository.fetchCourseBundle(course.id);
    if (full == null) {
      try {
        final routeDoc = await _routeRepository.getRouteDoc(course.id);
        if (routeDoc != null) {
          full = CourseBundle.fromRouteDoc(routeDoc);
        }
      } catch (_) {}
    }
    final bundle = full ?? fallbackBundle ?? CourseBundle.fromSummary(course);
    await CourseLocalStore.writeBundle(uid, bundle);

    try {
      await _downloadedCol(uid).add({
        'catalogCourseId': course.id,
        'name': course.name,
        'description': course.description,
        'downloadedAt': FieldValue.serverTimestamp(),
      });
    } catch (e, st) {
      await CourseLocalStore.deleteBundle(uid, course.id);
      debugPrint('İndirme kaydı yazılamadı, yerel paket geri alındı: $e\n$st');
      rethrow;
    }

    await _userRepository.consumeRewardBonusIfNeeded(
      currentDownloadedCount: currentDownloadedCount,
      plan: plan,
    );
  }

  Future<void> removeDownloaded(String downloadedDocId) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    final snap = await _downloadedCol(uid).doc(downloadedDocId).get();
    final catalogId = snap.data()?['catalogCourseId'] as String?;
    await _downloadedCol(uid).doc(downloadedDocId).delete();
    if (catalogId != null && catalogId.isNotEmpty) {
      await CourseLocalStore.deleteBundle(uid, catalogId);
    }
  }

  Future<void> promoteDownloadToMyCourses({
    required MembershipPlan plan,
    required List<UserMyCourse> currentMyCourses,
    required UserDownloadedCourse download,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');

    if (!plan.canPromoteDownloadedCourseToMyCourses) {
      throw const PromotionNotAllowedException();
    }

    final max = plan.maxSavedMyCourses;
    if (max != null && currentMyCourses.length >= max) {
      throw MyCourseLimitReachedException(
        plan: plan,
        maxAllowed: max,
        currentCount: currentMyCourses.length,
      );
    }

    final catalogId = download.catalogCourseId;
    if (catalogId.isNotEmpty &&
        currentMyCourses.any((c) => c.catalogCourseId == catalogId)) {
      throw const CourseAlreadyInMyListException();
    }

    await _myCol(uid).add({
      'catalogCourseId': catalogId.isNotEmpty ? catalogId : null,
      'name': download.name,
      'description': download.description,
      'savedAt': FieldValue.serverTimestamp(),
      'promotedFromDownloadId': download.id,
    });
  }

  Future<void> addCatalogCourseToMyCourses({
    required MembershipPlan plan,
    required List<UserMyCourse> currentMyCourses,
    required CourseSummary course,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');

    if (!plan.canPromoteDownloadedCourseToMyCourses) {
      throw const PromotionNotAllowedException();
    }

    final max = plan.maxSavedMyCourses;
    if (max != null && currentMyCourses.length >= max) {
      throw MyCourseLimitReachedException(
        plan: plan,
        maxAllowed: max,
        currentCount: currentMyCourses.length,
      );
    }

    if (currentMyCourses.any((c) => c.catalogCourseId == course.id)) {
      throw const CourseAlreadyInMyListException();
    }

    await _myCol(uid).add({
      'catalogCourseId': course.id,
      'name': course.name,
      'description': course.description,
      'savedAt': FieldValue.serverTimestamp(),
      'promotedFromDownloadId': null,
    });
  }

  /// GPS ile kaydedilen rota zaten [CourseLocalStore] ile yazılmıştır; Parkurlarım
  /// listesi için Firestore `myCourses` satırı ekler. Kotayı [MembershipPlan.maxSavedMyCourses]
  /// ile sınırlar (indirileni taşıma bayrağından bağımsız — kendi rotası).
  Future<void> addRecordedRouteToMyCourses(CourseBundle bundle) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');

    final userSnap = await _db.collection('users').doc(uid).get();
    final plan =
        membershipPlanFromFirestore(userSnap.data()?['plan'] as String?);

    final col = _myCol(uid);
    final snap = await col.get();
    final current = snap.docs.map(UserMyCourse.fromDoc).toList();

    final max = plan.maxSavedMyCourses;
    if (max != null && current.length >= max) {
      throw MyCourseLimitReachedException(
        plan: plan,
        maxAllowed: max,
        currentCount: current.length,
      );
    }

    final id = bundle.catalogCourseId;
    if (id.isNotEmpty &&
        current.any((c) => c.catalogCourseId == id)) {
      throw const CourseAlreadyInMyListException();
    }

    await col.add({
      'catalogCourseId': id,
      'name': bundle.name,
      'description': bundle.description,
      'savedAt': FieldValue.serverTimestamp(),
      'promotedFromDownloadId': null,
    });
  }

  Future<void> removeMyCourse(String myCourseDocId) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    final ref = _myCol(uid).doc(myCourseDocId);
    final snap = await ref.get();
    final catalogId = snap.data()?['catalogCourseId'] as String?;
    await ref.delete();
    if (catalogId != null &&
        catalogId.isNotEmpty &&
        catalogId.startsWith('user_route_')) {
      await CourseLocalStore.deleteBundle(uid, catalogId);
    }
  }

  Future<void> updateMyCourseMetadataByCatalogCourseId({
    required String catalogCourseId,
    required String name,
    String? description,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    final cid = catalogCourseId.trim();
    if (cid.isEmpty) return;

    final col = _myCol(uid);
    final snap = await col.where('catalogCourseId', isEqualTo: cid).get();
    if (snap.docs.isEmpty) return;
    final batch = _db.batch();
    for (final d in snap.docs) {
      batch.update(d.reference, {
        'name': name.trim(),
        'description': description,
        'savedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }
}
