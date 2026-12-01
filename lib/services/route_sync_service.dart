import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import '../data/route_repository.dart';
import '../data/user_course_repository.dart';
import '../data/user_repository.dart';
import '../models/course_bundle.dart';
import '../models/user_profile.dart';
import 'course_local_store.dart';

class RouteSyncService {
  RouteSyncService({
    FirebaseAuth? auth,
    UserRepository? userRepository,
    UserCourseRepository? userCourseRepository,
    RouteRepository? routeRepository,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _userRepo = userRepository ?? UserRepository(),
        _userCourseRepo = userCourseRepository ?? UserCourseRepository(),
        _routeRepo = routeRepository ?? RouteRepository();

  static bool _silentSyncRunning = false;

  final FirebaseAuth _auth;
  final UserRepository _userRepo;
  final UserCourseRepository _userCourseRepo;
  final RouteRepository _routeRepo;

  String _resolveOwnerName(UserProfile? profile) {
    final fromProfile = (profile?.displayName ?? '').trim();
    if (fromProfile.isNotEmpty) return fromProfile;
    final fromAuth = (_auth.currentUser?.displayName ?? '').trim();
    if (fromAuth.isNotEmpty) return fromAuth;
    final email = (_auth.currentUser?.email ?? '').trim();
    if (email.contains('@')) {
      final prefix = email.split('@').first.trim();
      if (prefix.isNotEmpty) return prefix;
    }
    return 'Sürücü';
  }

  Future<int> syncAllRecordedRoutes({
    Duration perRouteTimeout = const Duration(seconds: 10),
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Oturum yok');

    final profile =
        await _userRepo.watchProfile().first.timeout(perRouteTimeout);
    final cityId = (profile?.cityId ?? '').trim();
    if (cityId.isEmpty) throw StateError('Profilde il seçimi gerekli');
    final name = _resolveOwnerName(profile);

    final routes = await CourseLocalStore.listRecordedRoutes(uid);
    var ok = 0;
    for (final b in routes) {
      if (!b.catalogCourseId.startsWith('user_route_')) continue;
      await _routeRepo
          .upsertUserRouteFromBundle(
            bundle: b,
            ownerName: name,
            cityId: cityId,
          )
          .timeout(perRouteTimeout);
      await CourseLocalStore.writeBundle(
        uid,
        b.copyWith(syncedToCloud: true),
      );
      // Parkurlarım listesi için Firestore metadata satırı
      try {
        await _userCourseRepo
            .addRecordedRouteToMyCourses(b)
            .timeout(perRouteTimeout);
      } catch (_) {
        // kota / dupe / offline gibi durumlarda sessizce geç; rota zaten routes'a yüklendi.
      }
      ok++;
    }
    return ok;
  }

  Future<void> syncRecordedBundle(
    CourseBundle bundle, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Oturum yok');
    if (!bundle.catalogCourseId.startsWith('user_route_')) return;

    final profile = await _userRepo.watchProfile().first.timeout(timeout);
    final cityId = (profile?.cityId ?? '').trim();
    if (cityId.isEmpty) throw StateError('Profilde il seçimi gerekli');
    final name = _resolveOwnerName(profile);

    await _routeRepo
        .upsertUserRouteFromBundle(
          bundle: bundle,
          ownerName: name,
          cityId: cityId,
        )
        .timeout(timeout);

    await CourseLocalStore.writeBundle(
      uid,
      bundle.copyWith(syncedToCloud: true),
    );

    try {
      await _userCourseRepo
          .addRecordedRouteToMyCourses(bundle)
          .timeout(timeout);
    } catch (_) {}
  }

  /// Uygulama açılışında veya internet geri geldiğinde (`resumed`) henüz
  /// buluta çıkmamış (`!syncedToCloud`) yerel rotaları sessizce senkronlar.
  Future<int> syncPendingRoutesSilently() async {
    if (_silentSyncRunning) return 0;
    final uid = _auth.currentUser?.uid;
    if (uid == null) return 0;

    _silentSyncRunning = true;
    try {
      final local = await CourseLocalStore.listRecordedRoutes(uid);
      final pending = local
          .where(
            (b) =>
                b.catalogCourseId.startsWith('user_route_') && !b.syncedToCloud,
          )
          .toList(growable: false);
      if (pending.isEmpty) return 0;

      final profile = await _userRepo
          .watchProfile()
          .first
          .timeout(const Duration(seconds: 6));
      final cityId = (profile?.cityId ?? '').trim();
      if (cityId.isEmpty) return 0;
      final name = _resolveOwnerName(profile);

      var synced = 0;
      for (final b in pending) {
        try {
          await _routeRepo
              .upsertUserRouteFromBundle(
                bundle: b,
                ownerName: name,
                cityId: cityId,
              )
              .timeout(const Duration(seconds: 8));
          await CourseLocalStore.writeBundle(
            uid,
            b.copyWith(syncedToCloud: true),
          );
          try {
            await _userCourseRepo
                .addRecordedRouteToMyCourses(b)
                .timeout(const Duration(seconds: 6));
          } catch (_) {}
          synced++;
        } catch (_) {
          // İnternet yoksa veya zaman aşımı olduysa bir sonraki açılış/resume'da tekrar dener.
          break;
        }
      }
      return synced;
    } catch (_) {
      return 0;
    } finally {
      _silentSyncRunning = false;
    }
  }
}
