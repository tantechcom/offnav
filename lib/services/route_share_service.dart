import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/route_repository.dart';
import '../data/user_repository.dart';
import '../models/course_bundle.dart';
import '../models/route_doc.dart';
import '../models/route_share_pass.dart';

/// %100 uygulama içi kontrollü rota paylaşım servisi (dışarıya GPX sızıntısı olmadan).
class RouteShareService {
  RouteShareService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    RouteRepository? routeRepository,
    UserRepository? userRepository,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _routeRepo = routeRepository ?? RouteRepository(),
        _userRepo = userRepository ?? UserRepository();

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final RouteRepository _routeRepo;
  final UserRepository _userRepo;

  static const _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  static String _randomCode([int len = 6]) {
    final rng = Random.secure();
    return List.generate(
      len,
      (_) => _alphabet[rng.nextInt(_alphabet.length)],
    ).join();
  }

  CollectionReference<Map<String, dynamic>> get _passes =>
      _db.collection('routeSharePasses');

  /// Sahibi olunan bir rota için 6 haneli paylaşım bileti üretir.
  /// Rota henüz bulutta değilse önce otomatik senkronize eder.
  Future<RouteSharePass> createSharePass({
    required CourseBundle bundle,
    Duration? validFor,
    int? maxUses,
    bool allowReshare = false,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');

    final profile = await _userRepo.watchProfile().first;
    final cityId = (profile?.cityId ?? '').trim();
    if (cityId.isEmpty) {
      throw StateError('Paylaşım bileti üretmek için önce profilinizden il seçin.');
    }
    var ownerName = (profile?.displayName ?? '').trim();
    if (ownerName.isEmpty) ownerName = (user.displayName ?? '').trim();
    if (ownerName.isEmpty) {
      final email = (profile?.email ?? user.email ?? '').trim();
      ownerName = email.contains('@') ? email.split('@').first : 'Sürücü';
    }

    // Rotanın güncel halinin bulutta olduğundan emin ol
    await _routeRepo.upsertUserRouteFromBundle(
      bundle: bundle,
      ownerName: ownerName,
      cityId: cityId,
    );

    String code = _randomCode();
    for (var attempt = 0; attempt < 5; attempt++) {
      final existing = await _passes.doc(code).get();
      if (!existing.exists) break;
      code = _randomCode();
    }

    final now = DateTime.now();
    final expiresAt = validFor != null ? now.add(validFor) : null;

    await _passes.doc(code).set({
      'code': code,
      'routeId': bundle.catalogCourseId,
      'routeName': bundle.name,
      'ownerUid': user.uid,
      'ownerName': ownerName,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': expiresAt != null ? Timestamp.fromDate(expiresAt) : null,
      'maxUses': maxUses,
      'usedCount': 0,
      'allowReshare': allowReshare,
      'revoked': false,
    });

    return RouteSharePass(
      code: code,
      routeId: bundle.catalogCourseId,
      routeName: bundle.name,
      ownerUid: user.uid,
      ownerName: ownerName,
      createdAt: now,
      expiresAt: expiresAt,
      maxUses: maxUses,
      usedCount: 0,
      allowReshare: allowReshare,
      revoked: false,
    );
  }

  /// Rota sahibinin bu rota için ürettiği biletleri izler.
  Stream<List<RouteSharePass>> watchPassesForRoute(String routeId) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(const <RouteSharePass>[]);
    return _passes
        .where('ownerUid', isEqualTo: uid)
        .where('routeId', isEqualTo: routeId)
        .snapshots()
        .map((s) {
      final list = s.docs.map(RouteSharePass.fromDoc).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// Bilet erişimini anında kapatır ve bu biletle açılmış misafir izinlerini temizler.
  Future<void> revokePass(RouteSharePass pass) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid != pass.ownerUid) {
      throw StateError('Yalnızca rota sahibi erişimi kapatabilir.');
    }

    final sharedSnap = await _db
        .collection('routes')
        .doc(pass.routeId)
        .collection('sharedWith')
        .where('grantedByPass', isEqualTo: pass.code)
        .get();

    final batch = _db.batch();
    batch.update(_passes.doc(pass.code), {
      'revoked': true,
      'revokedAt': FieldValue.serverTimestamp(),
    });
    for (final d in sharedSnap.docs) {
      batch.delete(d.reference);
    }
    await batch.commit();
  }

  /// 6 haneli paylaşım kodunu kullanarak rotayı kullanıcının "Benimle Paylaşılanlar" listesine ekler.
  Future<SharedRouteEntry> redeemPassCode(String rawCode) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');

    final code = rawCode.trim().toUpperCase();
    if (code.length < 4) {
      throw StateError('Lütfen geçerli 6 haneli paylaşım kodunu girin.');
    }

    final passRef = _passes.doc(code);
    late RouteSharePass pass;

    await _db.runTransaction((tx) async {
      final passSnap = await tx.get(passRef);
      if (!passSnap.exists || passSnap.data() == null) {
        throw StateError('Paylaşım kodu bulunamadı veya hatalı.');
      }
      pass = RouteSharePass.fromDoc(passSnap);
      if (pass.revoked) {
        throw StateError('Bu paylaşım kodu rota sahibi tarafından kapatılmış.');
      }
      if (pass.isExpired) {
        throw StateError('Bu paylaşım biletinin geçerlilik süresi dolmuş.');
      }
      if (pass.ownerUid == user.uid) {
        throw StateError('Bu rota zaten size ait.');
      }

      final sharedRef = _db
          .collection('routes')
          .doc(pass.routeId)
          .collection('sharedWith')
          .doc(user.uid);
      final alreadySnap = await tx.get(sharedRef);

      if (!alreadySnap.exists && pass.isQuotaFull) {
        throw StateError('Bu paylaşım biletinin kişi kotası dolmuş.');
      }

      final expTs =
          pass.expiresAt != null ? Timestamp.fromDate(pass.expiresAt!) : null;

      tx.set(sharedRef, {
        'guestUid': user.uid,
        'ownerUid': pass.ownerUid,
        'grantedByPass': code,
        'allowReshare': pass.allowReshare,
        'expiresAt': expTs,
        'grantedAt': FieldValue.serverTimestamp(),
      });

      final userSharedRef = _db
          .collection('users')
          .doc(user.uid)
          .collection('sharedRoutes')
          .doc(pass.routeId);
      tx.set(userSharedRef, {
        'routeId': pass.routeId,
        'routeName': pass.routeName,
        'ownerUid': pass.ownerUid,
        'ownerName': pass.ownerName,
        'passCode': code,
        'allowReshare': pass.allowReshare,
        'expiresAt': expTs,
        'grantedAt': FieldValue.serverTimestamp(),
      });

      if (!alreadySnap.exists) {
        tx.update(passRef, {
          'usedCount': FieldValue.increment(1),
        });
      }
    });

    return SharedRouteEntry(
      routeId: pass.routeId,
      routeName: pass.routeName,
      ownerUid: pass.ownerUid,
      ownerName: pass.ownerName,
      passCode: code,
      grantedAt: DateTime.now(),
      expiresAt: pass.expiresAt,
      allowReshare: pass.allowReshare,
    );
  }

  /// Kullanıcıyla paylaşılan aktif rotaları izler (farklı iller dahil).
  Stream<List<SharedRouteEntry>> watchSharedWithMe() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(const <SharedRouteEntry>[]);
    return _db
        .collection('users')
        .doc(uid)
        .collection('sharedRoutes')
        .orderBy('grantedAt', descending: true)
        .snapshots()
        .map((snap) {
      return snap.docs
          .map(SharedRouteEntry.fromDoc)
          .where((e) => !e.isExpired)
          .toList();
    });
  }

  /// Paylaşılan rotayı buluttan çekip uygulama içi görüntülemeye hazır `CourseBundle` üretir.
  /// Rota sahibi erişimi kapattıysa veya süre dolduysa Firestore kuralı okuma iznini reddeder.
  Future<(RouteDoc, CourseBundle)> fetchSharedRouteBundle(
    SharedRouteEntry entry,
  ) async {
    final doc = await _routeRepo.getRouteDoc(entry.routeId);
    if (doc == null) {
      throw StateError('Rota bulunamadı veya erişim kapatıldı.');
    }
    final bundle = CourseBundle.fromRouteDoc(
      doc,
      allowReshare: entry.allowReshare,
    );
    return (doc, bundle);
  }
}
