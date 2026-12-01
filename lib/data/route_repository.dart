import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/course_bundle.dart';
import '../models/route_comment.dart';
import '../models/route_doc.dart';
import 'user_repository.dart';

class RouteRepository {
  RouteRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    UserRepository? userRepository,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _userRepository = userRepository ?? UserRepository();

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final UserRepository _userRepository;

  String? get _uid => _auth.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> get _routes =>
      _db.collection('routes');

  DocumentReference<Map<String, dynamic>> routeRef(String routeId) =>
      _routes.doc(routeId);

  Stream<List<RouteComment>> watchComments(String routeId) {
    return routeRef(routeId)
        .collection('comments')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(RouteComment.fromDoc).toList());
  }

  Future<void> ensureCatalogRouteDocExists({
    required String routeId,
    required String title,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    final profile = await _userRepository.watchProfile().first;
    final cityId = (profile?.cityId ?? '').trim();
    if (cityId.isEmpty) throw StateError('Profil şehir seçimi gerekli');

    final ref = routeRef(routeId);
    final snap = await ref.get();
    if (snap.exists) return;
    await ref.set({
      'type': 'catalog',
      'ownerUid': 'catalog',
      'ownerName': 'Katalog',
      'cityId': cityId,
      'visibility': 'all',
      'name': title,
      'description': null,
      'encodedPolyline': null,
      'routePois': null,
      'likeCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<RouteDoc?> getRouteDoc(String routeId) async {
    final d = await routeRef(routeId).get();
    if (!d.exists || d.data() == null) return null;
    return RouteDoc.fromDoc(d);
  }

  Stream<int> watchRouteLikeCount(String routeId) {
    return routeRef(routeId).snapshots().map((d) {
      final m = d.data();
      if (m == null) return 0;
      final n = m['likeCount'];
      if (n is num) return n.toInt();
      return 0;
    });
  }

  Stream<bool> watchILikedRoute(String routeId) {
    final uid = _uid;
    if (uid == null) return Stream.value(false);
    return routeRef(routeId)
        .collection('likes')
        .doc(uid)
        .snapshots()
        .map((d) => d.exists);
  }

  Future<void> toggleRouteLike(String routeId) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    final likeRef = routeRef(routeId).collection('likes').doc(uid);
    final routeR = routeRef(routeId);
    await _db.runTransaction((txn) async {
      final likeSnap = await txn.get(likeRef);
      final routeSnap = await txn.get(routeR);
      if (!routeSnap.exists) {
        throw StateError('Rota bulunamadı');
      }
      if (likeSnap.exists) {
        txn.delete(likeRef);
        txn.update(routeR, {'likeCount': FieldValue.increment(-1)});
      } else {
        txn.set(likeRef, {'createdAt': FieldValue.serverTimestamp()});
        txn.update(routeR, {'likeCount': FieldValue.increment(1)});
      }
    });
  }

  Future<void> upsertUserRouteFromBundle({
    required CourseBundle bundle,
    required String ownerName,
    required String cityId,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    if (cityId.trim().isEmpty) throw StateError('Şehir yok');

    final ref = routeRef(bundle.catalogCourseId);
    DocumentSnapshot<Map<String, dynamic>>? existing;
    try {
      existing = await ref.get();
    } catch (_) {
      existing = null;
    }
    final isFirstCreate =
        existing == null || !existing.exists || existing.data()?['createdAt'] == null;

    await ref.set({
      'type': 'user',
      'ownerUid': uid,
      'ownerName': ownerName,
      'cityId': cityId.trim(),
      'visibility': bundle.visibility.isEmpty ? 'city' : bundle.visibility,
      'groupId': '',
      'name': bundle.name,
      'description': bundle.description,
      'encodedPolyline': bundle.encodedPolyline,
      'routePois': bundle.routePois?.map((e) => e.toJson()).toList(),
      'checkpoints': bundle.checkpoints?.map((e) => e.toJson()).toList(),
      'recordingDurationSeconds': bundle.recordingDurationSeconds,
      'difficulty': bundle.difficulty,
      'recommendedTire': bundle.recommendedTire,
      'requiresWinch': bundle.requiresWinch,
      'requiresLowRange': bundle.requiresLowRange,
      'recordedVehicleName': bundle.recordedVehicleName,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isFirstCreate) 'createdAt': FieldValue.serverTimestamp(),
      if (isFirstCreate) 'likeCount': 0,
    }, SetOptions(merge: true));
  }

  Future<void> addComment({
    required String routeId,
    required String text,
    required String displayName,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    final t = text.trim();
    if (t.isEmpty) throw StateError('Yorum boş olamaz');
    await routeRef(routeId).collection('comments').add({
      'uid': uid,
      'displayName': displayName.trim(),
      'text': t,
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'published',
    });
  }

  Future<void> updateComment({
    required String routeId,
    required String commentId,
    required String text,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    final t = text.trim();
    if (t.isEmpty) throw StateError('Yorum boş olamaz');
    await routeRef(routeId).collection('comments').doc(commentId).update({
      'text': t,
      'editedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteComment({
    required String routeId,
    required String commentId,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    await routeRef(routeId).collection('comments').doc(commentId).delete();
  }

  Future<void> setCommentStatus({
    required String routeId,
    required String commentId,
    required String status,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Oturum yok');
    await routeRef(routeId).collection('comments').doc(commentId).update({
      'status': status,
      'editedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Kullanıcının profil `cityId` alanını reaktif dinler; il sonradan seçilse
  /// veya güncellense bile şehir rotaları akışı anında yeni ile geçer.
  Stream<List<RouteDoc>> watchCityRoutes() {
    final uid = _uid;
    if (uid == null) {
      return Stream.value(const <RouteDoc>[]);
    }

    late final StreamController<List<RouteDoc>> controller;
    StreamSubscription<String>? citySub;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? routesSub;

    controller = StreamController<List<RouteDoc>>(
      onListen: () {
        citySub = _userRepository
            .watchProfile()
            .map((p) => (p?.cityId ?? '').trim())
            .distinct()
            .listen(
          (cityId) {
            routesSub?.cancel();
            routesSub = null;
            if (cityId.isEmpty) {
              if (!controller.isClosed) {
                controller.add(const <RouteDoc>[]);
              }
              return;
            }
            routesSub = _routes
                .where('cityId', isEqualTo: cityId)
                .where('visibility', whereIn: const ['city', 'public'])
                .orderBy('createdAt', descending: true)
                .snapshots()
                .listen(
              (snap) {
                if (!controller.isClosed) {
                  controller.add(snap.docs.map(RouteDoc.fromDoc).toList());
                }
              },
              onError: (Object e, StackTrace st) {
                if (!controller.isClosed) {
                  controller.addError(e, st);
                }
              },
            );
          },
          onError: (Object e, StackTrace st) {
            if (!controller.isClosed) {
              controller.addError(e, st);
            }
          },
        );
      },
      onCancel: () async {
        await routesSub?.cancel();
        await citySub?.cancel();
      },
    );

    return controller.stream;
  }
}

