import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/course_library_exception.dart';
import '../../data/route_repository.dart';
import '../../data/user_course_repository.dart';
import '../../data/user_repository.dart';
import '../../data/vehicle_repository.dart';
import '../../models/course_bundle.dart';
import '../../models/course_summary.dart';
import '../../models/route_doc.dart';
import '../../models/membership_plan.dart';
import '../../models/route_comment.dart';
import '../../models/user_downloaded_course.dart';
import '../../models/user_my_course.dart';
import '../../models/user_profile.dart';
import '../../models/route_poi.dart';
import '../../models/route_share_pass.dart';
import '../../models/vehicle.dart';
import '../../services/ads_service.dart';
import '../../services/active_event_session.dart';
import '../../services/course_local_store.dart';
import '../../services/recording_draft_store.dart';
import '../../services/route_share_service.dart';
import '../../services/route_sync_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/course_route_metrics.dart';
import '../../utils/garage_route_compatibility.dart';
import '../../widgets/city_profile_hint_banner.dart';
import '../../widgets/garage_compatibility_card.dart';
import '../../widgets/route_polyline_preview.dart';
import '../../widgets/route_share_sheets.dart';
import 'course_explore_detail_screen.dart';
import 'course_route_map_screen.dart';
import 'local_route_edit_screen.dart';
import 'live_map_screen.dart';
import '../profile_edit_screen.dart';
import 'map_catalog_sheet.dart';
import 'route_create_screen.dart';

/// Keşfet + Parkurlarım + İndirilen parkurlar ekranı.
class MapHubScreen extends StatefulWidget {
  const MapHubScreen({super.key});

  @override
  State<MapHubScreen> createState() => _MapHubScreenState();
}

class _MapHubScreenState extends State<MapHubScreen> {
  /// Keşif akışında yerel rotaları yeniden yüklemek için (rota kaydı sonrası).
  int _discoveryReloadKey = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AdsService.instance.showInterstitialOncePerSession();
    });
  }

  @override
  Widget build(BuildContext context) {
    final userRepo = UserRepository();

    return StreamBuilder<UserProfile?>(
      stream: userRepo.watchProfile(),
      builder: (context, profileSnap) {
        final profile = profileSnap.data;

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            backgroundColor: AppColors.scaffold,
            appBar: AppBar(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              title: const Text('Keşfet'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.confirmation_number_outlined),
                  tooltip: 'Paylaşım Kodu Gir',
                  onPressed: () async {
                    final entry = await RedeemShareCodeDialog.show(context);
                    if (entry == null || !context.mounted) return;
                    try {
                      final (doc, bundle) =
                          await RouteShareService().fetchSharedRouteBundle(entry);
                      if (!context.mounted) return;
                      final km =
                          polylineLengthKmFromEncoded(bundle.encodedPolyline);
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CourseExploreDetailScreen(
                            courseId: bundle.catalogCourseId,
                            title: bundle.name,
                            suitableVehicles:
                                'Davetli rota · ${doc.ownerName}',
                            distanceKm: km > 0 ? km : 0,
                            durationLabel: formatRecordingDurationLabel(
                              effectiveRecordingSecondsForDisplay(bundle),
                            ),
                            encodedPolyline: bundle.encodedPolyline ?? '',
                            usedCount: 0,
                            driverName: doc.ownerName,
                            routeDescription: bundle.description,
                            routePois: bundle.routePois ?? const <RoutePoi>[],
                            directSharedBundle: bundle,
                            visibility: bundle.visibility,
                          ),
                        ),
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('$e'),
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: Colors.red.shade800,
                        ),
                      );
                    }
                  },
                ),
                ValueListenableBuilder<ActiveEventRoomInfo?>(
                  valueListenable: ActiveEventSession.instance.notifier,
                  builder: (context, activeRoom, _) {
                    final inEvent = activeRoom != null;
                    return TextButton.icon(
                      onPressed: () {
                        Navigator.of(context)
                            .push(
                          MaterialPageRoute<void>(
                            builder: (_) => const RouteCreateScreen(),
                          ),
                        )
                            .then((_) {
                          if (mounted) {
                            setState(() => _discoveryReloadKey++);
                          }
                        });
                      },
                      style: TextButton.styleFrom(
                        backgroundColor:
                            inEvent ? Colors.deepOrange.shade700 : null,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                          side: BorderSide(
                            color: inEvent
                                ? Colors.amberAccent
                                : Colors.white38,
                          ),
                        ),
                      ),
                      icon: Icon(
                        inEvent
                            ? Icons.groups_rounded
                            : Icons.route_outlined,
                        size: 18,
                      ),
                      label: Text(
                        inEvent ? 'Etkinlik Kaydını Başlat' : 'Rota oluştur',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.explore_outlined),
                  tooltip: 'Katalog',
                  onPressed: () =>
                      showMapCatalogSheet(context, profile: profile),
                ),
              ],
              bottom: const TabBar(
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                indicatorColor: Colors.white,
                tabs: [
                  Tab(text: 'Keşif Akışı'),
                  Tab(text: 'Parkurlarım'),
                  Tab(text: 'İndirilen Parkurlar'),
                ],
              ),
            ),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CityProfileHintBanner(profile: profile),
                _RecordingDraftRecoveryBanner(
                  key: ValueKey('draft_$_discoveryReloadKey'),
                  onUpdated: () {
                    if (mounted) setState(() => _discoveryReloadKey++);
                  },
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _DiscoveryTab(
                        key: ValueKey(_discoveryReloadKey),
                        profile: profile,
                      ),
                      _MyCoursesTab(profile: profile),
                      _DownloadedTab(profile: profile),
                    ],
                  ),
                ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LiveMapScreen(),
                  ),
                );
              },
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.map),
              label: const Text('Canlı harita'),
            ),
          ),
        );
      },
    );
  }
}

class _DiscoveryTab extends StatefulWidget {
  const _DiscoveryTab({super.key, this.profile});

  /// Keşif şehir eşlemesi ve splash uyarısı için.
  final UserProfile? profile;

  static final List<_ExploreCourseCardVm> _demoItems = [
    _ExploreCourseCardVm(
      courseId: 'honaz-camur',
      title: '[test] Honaz Milli Parkı Yakınları Çamur Parkuru',
      suitableVehicles: 'SUV, Pick-Up, UTV, ATV, Cross',
      distanceKm: 9.62,
      durationLabel: '2s 15dk',
      encodedPolyline: '_p~iF~ps|U_ulLnnqC_mqNvxq`@',
      usedCount: 40,
      driverName: 'Hakan Taşkıran',
      routeDescription:
          'Derin çamur ve inişler içerir; MT lastik ve vinç önerilir.',
    ),
    _ExploreCourseCardVm(
      courseId: 'kazdaglari-sirt',
      title: '[test] Kazdağları Sırt Hattı',
      suitableVehicles: 'SUV, Pick-Up, UTV, ATV',
      distanceKm: 14.8,
      durationLabel: '3s 05dk',
      encodedPolyline: 'gfo}EtohhUxD@bAxJmGF',
      usedCount: 63,
      driverName: 'Aslı Yıldız',
      routeDescription: 'Uzun sırt hattı; son bölümde kayalık ve serpinti.',
    ),
  ];

  @override
  State<_DiscoveryTab> createState() => _DiscoveryTabState();
}

class _DiscoveryTabState extends State<_DiscoveryTab> {
  late Stream<List<RouteDoc>> _cityRoutesStream;
  TabController? _hubTabController;
  bool _citySplashOpen = false;
  int _localListSeed = 0;

  @override
  void initState() {
    super.initState();
    _cityRoutesStream = RouteRepository().watchCityRoutes();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_hubTabController?.index == 0) {
        _maybeShowDiscoveryCitySplash();
      }
      RouteSyncService().syncPendingRoutesSilently().then((synced) {
        if (synced > 0 && mounted) {
          setState(() => _localListSeed++);
        }
      });
    });
  }

  @override
  void didUpdateWidget(covariant _DiscoveryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile == null && widget.profile != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_hubTabController?.index == 0) {
          _maybeShowDiscoveryCitySplash();
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tc = DefaultTabController.maybeOf(context);
    if (tc != null && !identical(tc, _hubTabController)) {
      _hubTabController?.removeListener(_onHubTabChanged);
      _hubTabController = tc;
      _hubTabController!.addListener(_onHubTabChanged);
    }
  }

  @override
  void dispose() {
    _hubTabController?.removeListener(_onHubTabChanged);
    super.dispose();
  }

  void _onHubTabChanged() {
    final tc = _hubTabController;
    if (tc == null || tc.indexIsChanging) return;
    if (tc.index != 0) return;
    _maybeShowDiscoveryCitySplash();
  }

  void _maybeShowDiscoveryCitySplash() {
    if (!mounted || _citySplashOpen) return;
    if (FirebaseAuth.instance.currentUser?.uid == null) return;
    final p = widget.profile;
    if (p == null) return;
    if ((p.cityId ?? '').trim().isNotEmpty) return;

    _citySplashOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _citySplashOpen = false;
        return;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.58),
        builder: (ctx) {
          return Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            backgroundColor: AppColors.chipIdle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.location_city_rounded,
                    size: 52,
                    color: AppColors.primary.withValues(alpha: 0.95),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Keşif için il seçin',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.onDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Aynı ildeki üyelerin paylaştığı rotaları görmek için profil '
                    'ayarlarından ili seçmeniz gerekir. Ayarlardan profilinizi '
                    'açıp ili kaydedin; liste kısa sürede güncellenir.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.label.withValues(alpha: 0.96),
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('Kapat'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const ProfileEditScreen(),
                              ),
                            );
                          },
                          child: const Text('Profili düzenle'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
      if (mounted) _citySplashOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final profileCityMissing =
        uid != null && (widget.profile?.cityId ?? '').trim().isEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        const _DiscoveryHeader(),
        const SizedBox(height: 12),
        StreamBuilder<List<RouteDoc>>(
          stream: _cityRoutesStream,
          builder: (context, snap) {
            if (snap.hasError) {
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.withValues(alpha: 0.6)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off_outlined,
                        color: Colors.orangeAccent, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Şehir rotaları alınamadı. Bağlantınızı kontrol edip tekrar deneyin.',
                        style: TextStyle(
                          color: AppColors.label.withValues(alpha: 0.95),
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _cityRoutesStream = RouteRepository().watchCityRoutes();
                        });
                      },
                      child: const Text('Yenile'),
                    ),
                  ],
                ),
              );
            }
            final waiting =
                snap.connectionState == ConnectionState.waiting && !snap.hasData;
            if (waiting) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              );
            }
            final all = snap.data ?? const <RouteDoc>[];
            final others = uid == null
                ? all
                : all.where((r) => r.ownerUid != uid).toList(growable: false);
            if (others.isEmpty) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  uid == null
                      ? 'Keşif için oturum açın; şehirdeki rotalar listelenir.'
                      : profileCityMissing
                          ? 'İl seçmediğiniz için şehir rotaları listelenmiyor. '
                              'Yukarıdaki uyarıyı takip ederek profil ayarlarından '
                              'ilinizi seçin.'
                          : 'Şimdilik bu il için paylaşılmış rota yok (başka üyeler senkronladıkça burada görünür).',
                  style: TextStyle(
                    color: AppColors.label.withValues(alpha: 0.95),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Şehirdeki rotalar',
                  style: TextStyle(
                    color: AppColors.onDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Profilinde seçtiğin il ile aynı şehirde kaydedilmiş ve buluta yüklenen rotalar.',
                  style: TextStyle(
                    color: AppColors.label.withValues(alpha: 0.95),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                ...others.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ExploreCourseCard(
                      item: _ExploreCourseCardVm.fromRouteDoc(r),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        if (uid != null) ...[
          const SizedBox(height: 14),
          FutureBuilder<List<CourseBundle>>(
            key: ValueKey(_localListSeed),
            future: CourseLocalStore.listRecordedRoutes(uid),
            builder: (context, snap) {
              final routes = snap.data ?? const <CourseBundle>[];
              if (routes.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Kaydettiğin rotalar',
                    style: TextStyle(
                      color: AppColors.onDark,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Bu cihazda kayıtlı rotaların; buluta da yansır.',
                    style: TextStyle(
                      color: AppColors.label.withValues(alpha: 0.95),
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...routes.map(
                    (b) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ExploreCourseCard(
                        item: _ExploreCourseCardVm.fromRecordedBundle(
                          b,
                          recorderName:
                              FirebaseAuth.instance.currentUser?.displayName,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: 6),
        const Text(
          'Örnek parkurlar (demo)',
          style: TextStyle(
            color: AppColors.label,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 8),
        ..._DiscoveryTab._demoItems.map((item) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ExploreCourseCard(item: item),
            )),
      ],
    );
  }
}

class _DiscoveryHeader extends StatelessWidget {
  const _DiscoveryHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.chipIdle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: const Text(
        'Usta gezginler tarafından oluşturulmuş parkurlar yakındaki sürücülere göre sıralanır.',
        style: TextStyle(
          color: AppColors.label,
          fontSize: 13,
          height: 1.4,
        ),
      ),
    );
  }
}

/// Şarj bitmesi / telefon kapanması sonrası diskte bekleyen yarım kaydı kurtarır.
class _RecordingDraftRecoveryBanner extends StatelessWidget {
  const _RecordingDraftRecoveryBanner({
    super.key,
    required this.onUpdated,
  });

  final VoidCallback onUpdated;

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();

    return FutureBuilder<ActiveRecordingDraft?>(
      future: RecordingDraftStore.readDraft(uid),
      builder: (context, snap) {
        final draft = snap.data;
        if (draft == null || draft.trackPoints.isEmpty) {
          return const SizedBox.shrink();
        }
        final cpLabel = draft.checkpoints.isNotEmpty
            ? draft.checkpoints.last.codeLabel
            : 'CP-1';
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.7)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.restore_rounded,
                color: Colors.amberAccent,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Yarım kalan rota kaydı var',
                      style: TextStyle(
                        color: AppColors.onDark,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      'Son tutarlı nokta: $cpLabel (${draft.trackPoints.length} GPS noktası)',
                      style: const TextStyle(
                        color: AppColors.label,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () async {
                  await RecordingDraftStore.clearDraft(uid);
                  onUpdated();
                },
                child: const Text('Sil'),
              ),
              FilledButton.tonal(
                onPressed: () async {
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => RouteCreateScreen(restoreDraft: draft),
                    ),
                  );
                  onUpdated();
                },
                child: const Text('Devam et'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ExploreCourseCardVm {
  const _ExploreCourseCardVm({
    required this.courseId,
    required this.title,
    required this.suitableVehicles,
    required this.distanceKm,
    required this.durationLabel,
    required this.encodedPolyline,
    required this.usedCount,
    required this.driverName,
    this.routeDescription,
    this.routePois = const <RoutePoi>[],
    this.isUserRecordedRoute = false,
    this.hideBookmark = false,
    this.syncedToCloud,
    this.visibility,
    this.equipmentSpec,
  });

  final String courseId;
  final String title;
  final String suitableVehicles;
  final double distanceKm;
  final String durationLabel;
  final String encodedPolyline;
  final int usedCount;
  final String driverName;
  final String? routeDescription;
  final List<RoutePoi> routePois;
  final bool isUserRecordedRoute;
  final bool hideBookmark;
  final bool? syncedToCloud;
  final String? visibility;
  final RouteEquipmentSpec? equipmentSpec;

  static _ExploreCourseCardVm fromRecordedBundle(
    CourseBundle b, {
    String? recorderName,
  }) {
    final km = polylineLengthKmFromEncoded(b.encodedPolyline);
    final enc = b.encodedPolyline ?? '';
    final pois = b.routePois ?? const <RoutePoi>[];
    return _ExploreCourseCardVm(
      courseId: b.catalogCourseId,
      title: b.name,
      suitableVehicles: b.recordedVehicleName?.trim().isNotEmpty == true
          ? 'Kaydeden: ${b.recordedVehicleName}'
          : 'GPS ile kaydedildi · ${RouteVisibility.label(b.visibility)}',
      distanceKm: km > 0 ? km : 0,
      durationLabel: formatRecordingDurationLabel(
        effectiveRecordingSecondsForDisplay(b),
      ),
      encodedPolyline: enc,
      usedCount: 0,
      driverName: recorderName?.trim().isNotEmpty == true
          ? recorderName!.trim()
          : 'Sen',
      routeDescription: b.description,
      routePois: pois,
      isUserRecordedRoute: true,
      hideBookmark: true,
      syncedToCloud: b.syncedToCloud,
      visibility: b.visibility,
      equipmentSpec: RouteEquipmentSpec(
        difficulty: b.difficulty,
        recommendedTire: b.recommendedTire,
        requiresWinch: b.requiresWinch,
        requiresLowRange: b.requiresLowRange,
        recordedVehicleName: b.recordedVehicleName,
        pois: pois,
      ),
    );
  }

  static _ExploreCourseCardVm fromRouteDoc(RouteDoc r) {
    final km = polylineLengthKmFromEncoded(r.encodedPolyline);
    final enc = r.encodedPolyline ?? '';
    final realSec = r.recordingDurationSeconds;
    final durSec = (realSec != null && realSec > 0)
        ? realSec
        : estimatedSecondsFromEncodedPolyline(r.encodedPolyline);
    final kind = r.type.trim();
    final pois = r.routePois ?? const <RoutePoi>[];
    return _ExploreCourseCardVm(
      courseId: r.id,
      title: r.name,
      suitableVehicles: r.recordedVehicleName?.trim().isNotEmpty == true
          ? 'Kaydeden: ${r.recordedVehicleName}'
          : (kind == 'catalog'
              ? 'Katalog parkuru'
              : (kind == 'event'
                  ? 'Etkinlik konvoy rotası'
                  : 'GPS ile kaydedildi · topluluk rotası')),
      distanceKm: km > 0 ? km : 0,
      durationLabel: formatRecordingDurationLabel(durSec),
      encodedPolyline: enc,
      usedCount: r.likeCount,
      driverName:
          r.ownerName.trim().isEmpty ? 'Sürücü' : r.ownerName.trim(),
      routeDescription: r.description,
      routePois: pois,
      // `routes.type == user` topluluk rotasıdır; yalnızca cihazdaki `user_route_*`
      // kayıtları için [isUserRecordedRoute] true olmalı (fromRecordedBundle).
      isUserRecordedRoute: false,
      hideBookmark: false,
      visibility: r.visibility,
      equipmentSpec: RouteEquipmentSpec(
        difficulty: r.difficulty,
        recommendedTire: r.recommendedTire,
        requiresWinch: r.requiresWinch,
        requiresLowRange: r.requiresLowRange,
        recordedVehicleName: r.recordedVehicleName,
        pois: pois,
      ),
    );
  }
}

/// Keşif kartı sağ üst: indir / indirildi (yerel rotalar için gösterilmez).
class _ExploreCardDownloadTrailing extends StatelessWidget {
  const _ExploreCardDownloadTrailing({required this.item});

  final _ExploreCourseCardVm item;

  Future<void> _onDownload(BuildContext context) async {
    final profile = await UserRepository().watchProfile().first;
    if (!context.mounted) return;
    if (profile == null) {
      _snack(context, 'İndirmek için oturum ve profil gerekli.', err: true);
      return;
    }
    final repo = UserCourseRepository();
    final downloaded = await repo.watchDownloaded().first;
    if (!context.mounted) return;
    final course = CourseSummary(
      id: item.courseId,
      name: item.title,
      description: item.routeDescription,
      encodedPolyline: item.encodedPolyline,
      centerLat: null,
      centerLng: null,
      defaultZoom: 12,
    );
    final fallback = CourseBundle(
      catalogCourseId: item.courseId,
      name: item.title,
      description: item.routeDescription,
      encodedPolyline: item.encodedPolyline,
      defaultZoom: 12,
      routePois: item.routePois.isEmpty ? null : item.routePois,
    );
    try {
      await repo.addDownload(
        plan: profile.plan,
        profileForRewards: profile,
        currentDownloadedCount: downloaded.length,
        existingDownloaded: downloaded,
        course: course,
        fallbackBundle: fallback,
      );
      if (!context.mounted) return;
      _snack(context, '"${item.title}" indirildi.');
    } on DownloadLimitReachedException catch (e) {
      if (context.mounted) _snack(context, e.messageTr, err: true);
    } on DuplicateDownloadException catch (e) {
      if (context.mounted) _snack(context, e.messageTr, err: true);
    } catch (e) {
      if (context.mounted) _snack(context, 'İndirme hatası: $e', err: true);
    }
  }

  void _snack(BuildContext context, String msg, {bool err = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: err ? Colors.red.shade800 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<UserProfile?>(
      stream: UserRepository().watchProfile(),
      builder: (context, profileSnap) {
        return StreamBuilder<List<UserDownloadedCourse>>(
          stream: UserCourseRepository().watchDownloaded(),
          builder: (context, downSnap) {
            final profile = profileSnap.data;
            final downloaded = downSnap.data ?? const <UserDownloadedCourse>[];
            final isDownloaded = downloaded.any(
              (d) => d.catalogCourseId == item.courseId,
            );
            if (isDownloaded) {
              return IconButton(
                onPressed: () {},
                icon: const Icon(
                  Icons.download_done,
                  color: AppColors.primary,
                ),
                tooltip: 'İndirildi',
              );
            }
            return IconButton(
              onPressed: profile == null
                  ? null
                  : () => _onDownload(context),
              icon: const Icon(
                Icons.download_outlined,
                color: AppColors.label,
              ),
              tooltip: 'Parkuru indir',
            );
          },
        );
      },
    );
  }
}

class _ExploreCourseCard extends StatefulWidget {
  const _ExploreCourseCard({required this.item});

  final _ExploreCourseCardVm item;

  @override
  State<_ExploreCourseCard> createState() => _ExploreCourseCardState();
}

class _ExploreCourseCardState extends State<_ExploreCourseCard> {

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Card(
      color: AppColors.card,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CourseExploreDetailScreen(
                courseId: item.courseId,
                title: item.title,
                suitableVehicles: item.suitableVehicles,
                distanceKm: item.distanceKm,
                durationLabel: item.durationLabel,
                encodedPolyline: item.encodedPolyline,
                usedCount: item.usedCount,
                driverName: item.driverName,
                routeDescription: item.routeDescription,
                routePois: item.routePois,
                isUserRecordedRoute: item.isUserRecordedRoute,
                visibility: item.visibility,
                equipmentSpec: item.equipmentSpec,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.directions_car_filled_outlined,
                    color: AppColors.onDark,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(
                          color: AppColors.onDark,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.suitableVehicles,
                        style: const TextStyle(
                          color: AppColors.label,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 6),
                      StreamBuilder<List<Vehicle>>(
                        stream: VehicleRepository().watchMyVehicles(),
                        builder: (context, vSnap) {
                          return GarageCompatibilityBadge(
                            spec: item.equipmentSpec ??
                                RouteEquipmentSpec(pois: item.routePois),
                            vehicles: vSnap.data ?? const <Vehicle>[],
                          );
                        },
                      ),
                      if (item.syncedToCloud != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              item.syncedToCloud!
                                  ? Icons.cloud_done_outlined
                                  : Icons.cloud_upload_outlined,
                              size: 14,
                              color: item.syncedToCloud!
                                  ? Colors.greenAccent.shade400
                                  : Colors.amberAccent,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              item.syncedToCloud!
                                  ? 'Bulutta yayında'
                                  : 'Senkron bekliyor',
                              style: TextStyle(
                                color: item.syncedToCloud!
                                    ? Colors.greenAccent.shade400
                                    : Colors.amberAccent,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (!item.hideBookmark)
                  _ExploreCardDownloadTrailing(item: item),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: RoutePolylinePreview(
                    encodedPolyline: item.encodedPolyline,
                    height: 128,
                    borderRadius: 12,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 130,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _metric('Mesafe', '${item.distanceKm.toStringAsFixed(2)} km'),
                      const SizedBox(height: 12),
                      _metric('Toplam süre', item.durationLabel),
                      const SizedBox(height: 12),
                      const Text(
                        'Parkuru kullanan | beğenen',
                        style: TextStyle(
                          color: AppColors.label,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      StreamBuilder<int>(
                        stream: RouteRepository()
                            .watchRouteLikeCount(item.courseId),
                        builder: (context, likeSnap) {
                          final hearts = likeSnap.data ?? 0;
                          return Text(
                            '⭐ ${item.usedCount} | ❤️ $hearts',
                            style: const TextStyle(
                              color: AppColors.onDark,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const CircleAvatar(
                  radius: 15,
                  backgroundColor: AppColors.border,
                  child: Icon(Icons.person_outline, size: 16, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Text(
                  item.driverName,
                  style: const TextStyle(
                    color: AppColors.onDark,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Ustaların Yorumu:',
              style: TextStyle(
                color: AppColors.onDark,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            StreamBuilder<List<RouteComment>>(
              stream: RouteRepository().watchComments(item.courseId),
              builder: (context, snap) {
                final list = snap.data ?? const <RouteComment>[];
                final texts = list
                    .where((c) => !c.isHidden && c.text.trim().isNotEmpty)
                    .map((c) => c.text.trim())
                    .toList(growable: false);
                return _StarCommentLinesRotator(
                  lines: texts.isEmpty
                      ? const ['Henüz yorum yok, ilk yorum yapan siz olun.']
                      : texts,
                );
              },
            ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metric(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.label, fontSize: 12),
        ),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.onDark,
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// Keşif kartında yalnızca Firestore yorum metinleri; ⭐ hep gösterilir.
class _StarCommentLinesRotator extends StatefulWidget {
  const _StarCommentLinesRotator({required this.lines});

  final List<String> lines;

  @override
  State<_StarCommentLinesRotator> createState() =>
      _StarCommentLinesRotatorState();
}

class _StarCommentLinesRotatorState extends State<_StarCommentLinesRotator> {
  int _start = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _primeTicker();
  }

  @override
  void didUpdateWidget(covariant _StarCommentLinesRotator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameLines(oldWidget.lines, widget.lines)) {
      _ticker?.cancel();
      _start = 0;
      _primeTicker();
    }
  }

  bool _sameLines(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _primeTicker() {
    if (widget.lines.length > 3) {
      _ticker = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!mounted) return;
        setState(() => _start = (_start + 1) % widget.lines.length);
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  List<String> get _visible {
    if (widget.lines.length <= 3) return widget.lines;
    return List<String>.generate(
      3,
      (i) => widget.lines[(_start + i) % widget.lines.length],
      growable: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: Column(
        key: ValueKey<int>(_start + widget.lines.length * 997),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _visible
            .map(
              (c) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '⭐ $c',
                  style: const TextStyle(
                    color: AppColors.onDark,
                    fontSize: 14,
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _PlanHint extends StatelessWidget {
  const _PlanHint({required this.profile});

  final UserProfile? profile;

  @override
  Widget build(BuildContext context) {
    if (profile == null) {
      return const SizedBox.shrink();
    }
    final p = profile!.plan;
    final d = p.maxDownloadedCourses;
    final m = p.maxSavedMyCourses;
    final dLabel =
        d == null ? 'Sınırsız indirme' : 'En fazla $d indirilen parkur';
    final mLabel =
        m == null ? 'Sınırsız Parkurlarım' : 'Parkurlarım: en fazla $m';
    final promo = p.canPromoteDownloadedCourseToMyCourses
        ? 'İndirileni Parkurlarım’a ekleyebilirsin.'
        : 'İndirileni Parkurlarım olarak kaydetme bu planda kapalı.';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Material(
        color: AppColors.chipIdle,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Plan: ${p.displayNameTr}',
                style: const TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$dLabel · $mLabel',
                style: const TextStyle(color: AppColors.label, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                promo,
                style: const TextStyle(color: AppColors.label, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DownloadedTab extends StatelessWidget {
  const _DownloadedTab({required this.profile});

  final UserProfile? profile;

  void _snack(BuildContext context, String msg, {bool err = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: err ? Colors.red.shade800 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userCourseRepo = UserCourseRepository();

    return StreamBuilder<List<UserMyCourse>>(
      stream: userCourseRepo.watchMyCourses(),
      builder: (context, mySnap) {
        final myList = mySnap.data ?? const <UserMyCourse>[];

        return StreamBuilder<List<UserDownloadedCourse>>(
          stream: userCourseRepo.watchDownloaded(),
          builder: (context, downSnap) {
            final waiting = downSnap.connectionState == ConnectionState.waiting &&
                !downSnap.hasData;
            if (waiting) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            final list = downSnap.data ?? const <UserDownloadedCourse>[];
            final plan = profile?.plan ?? MembershipPlan.amateur;
            final canPromo = plan.canPromoteDownloadedCourseToMyCourses;

            return ListView(
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                _PlanHint(profile: profile),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.download_done_outlined,
                          size: 48,
                          color: AppColors.label.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Henüz indirilen parkur yok',
                          style: TextStyle(
                            color: AppColors.onDark,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Üstteki katalogdan parkur seçip İndir ile ekleyebilirsin. '
                          'Şimdilik yalnızca kayıt tutuluyor; offline harita bir sonraki adım.',
                          style: TextStyle(
                            color: AppColors.label.withValues(alpha: 0.95),
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...list.map((d) {
                    return Material(
                      color: AppColors.card,
                      child: ListTile(
                        onTap: d.catalogCourseId.isNotEmpty
                            ? () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => CourseRouteMapScreen(
                                      title: d.name,
                                      catalogCourseId: d.catalogCourseId,
                                    ),
                                  ),
                                );
                              }
                            : null,
                        title: Text(
                          d.name,
                          style: const TextStyle(
                            color: AppColors.onDark,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          d.description?.isNotEmpty == true
                              ? d.description!
                              : 'Katalog ref: ${d.catalogCourseId}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.label,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (canPromo && profile != null)
                              TextButton(
                                onPressed: () async {
                                  try {
                                    await userCourseRepo
                                        .promoteDownloadToMyCourses(
                                      plan: profile!.plan,
                                      currentMyCourses: myList,
                                      download: d,
                                    );
                                    if (context.mounted) {
                                      _snack(
                                        context,
                                        '"${d.name}" Parkurlarım’a eklendi.',
                                      );
                                    }
                                  } on PromotionNotAllowedException catch (e) {
                                    if (context.mounted) {
                                      _snack(context, e.messageTr, err: true);
                                    }
                                  } on MyCourseLimitReachedException catch (e) {
                                    if (context.mounted) {
                                      _snack(context, e.messageTr, err: true);
                                    }
                                  } on CourseAlreadyInMyListException catch (e) {
                                    if (context.mounted) {
                                      _snack(context, e.messageTr, err: true);
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      _snack(context, '$e', err: true);
                                    }
                                  }
                                },
                                child: const Text('Parkurlarım'),
                              ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  color: AppColors.label),
                              onPressed: () async {
                                await userCourseRepo.removeDownloaded(d.id);
                                if (context.mounted) {
                                  _snack(context, 'İndirme kaydı silindi.');
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            );
          },
        );
      },
    );
  }
}

/// Parkurlarım sekmesinde keşif kartına benzeyen dar özet.
class _CompactParkurCard extends StatelessWidget {
  const _CompactParkurCard({
    required this.bundle,
    required this.isUserRecordedRoute,
    required this.onTap,
    this.trailing = const SizedBox.shrink(),
  });

  final CourseBundle bundle;
  final bool isUserRecordedRoute;
  final VoidCallback onTap;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final km = polylineLengthKmFromEncoded(bundle.encodedPolyline);
    final dur = formatRecordingDurationLabel(
      effectiveRecordingSecondsForDisplay(bundle),
    );
    final sub = bundle.description?.trim().isNotEmpty == true
        ? bundle.description!.trim()
        : (isUserRecordedRoute
            ? 'GPS kaydı · ayrıntı için dokun'
            : 'Parkur kaydı · ayrıntı için dokun');
    return Card(
      color: AppColors.card,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: RoutePolylinePreview(
                  encodedPolyline: bundle.encodedPolyline,
                  height: 86,
                  borderRadius: 10,
                  strokeScale: 1,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bundle.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.onDark,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isUserRecordedRoute
                          ? (bundle.syncedToCloud
                              ? 'Özel rota · Bulutta yayında'
                              : 'Özel rota · Senkron bekliyor')
                          : 'Parkurlarım',
                      style: TextStyle(
                        color: isUserRecordedRoute && !bundle.syncedToCloud
                            ? Colors.amberAccent
                            : AppColors.label.withValues(alpha: 0.9),
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.label.withValues(alpha: 0.95),
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${km.toStringAsFixed(2)} km · $dur',
                      style: const TextStyle(
                        color: AppColors.onDark,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class _MyCoursesTab extends StatefulWidget {
  const _MyCoursesTab({required this.profile});

  final UserProfile? profile;

  @override
  State<_MyCoursesTab> createState() => _MyCoursesTabState();
}

class _MyCoursesTabState extends State<_MyCoursesTab> {
  int _refreshKey = 0;

  void _snack(BuildContext context, String msg, {bool err = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: err ? Colors.red.shade800 : null,
      ),
    );
  }

  Future<CourseBundle> _bundleForMyCourse(String uid, UserMyCourse c) async {
    final cid = c.catalogCourseId ?? '';
    if (cid.isEmpty) {
      return CourseBundle(
        catalogCourseId: '',
        name: c.name,
        description: c.description,
      );
    }
    final local = await CourseLocalStore.readBundle(uid, cid);
    if (local != null) return local;
    final doc = await RouteRepository().getRouteDoc(cid);
    if (doc != null) return CourseBundle.fromRouteDoc(doc);
    return CourseBundle(
      catalogCourseId: cid,
      name: c.name,
      description: c.description,
    );
  }

  void _openRouteDetail(
    BuildContext context,
    CourseBundle bundle, {
    required bool isUserRoute,
  }) {
    final dn = (widget.profile?.displayName ?? '').trim();
    final km = polylineLengthKmFromEncoded(bundle.encodedPolyline);
    final enc = bundle.encodedPolyline ?? '';
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourseExploreDetailScreen(
          courseId: bundle.catalogCourseId,
          title: bundle.name,
          suitableVehicles: isUserRoute
              ? 'GPS ile kaydedildi · özel rota'
              : 'Parkurlarım kaydı',
          distanceKm: km > 0 ? km : 0,
          durationLabel: formatRecordingDurationLabel(
            effectiveRecordingSecondsForDisplay(bundle),
          ),
          encodedPolyline: enc,
          usedCount: 0,
          driverName: dn.isEmpty ? 'Sen' : dn,
          routeDescription: bundle.description,
          routePois: bundle.routePois ?? const <RoutePoi>[],
          isUserRecordedRoute: isUserRoute,
          visibility: bundle.visibility,
          equipmentSpec: RouteEquipmentSpec(
            difficulty: bundle.difficulty,
            recommendedTire: bundle.recommendedTire,
            requiresWinch: bundle.requiresWinch,
            requiresLowRange: bundle.requiresLowRange,
            recordedVehicleName: bundle.recordedVehicleName,
            pois: bundle.routePois ?? const <RoutePoi>[],
          ),
        ),
      ),
    );
  }

  static Future<bool?> _confirmDialog(BuildContext context, String title) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(title, style: const TextStyle(color: AppColors.onDark)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userCourseRepo = UserCourseRepository();
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return StreamBuilder<List<UserMyCourse>>(
      stream: userCourseRepo.watchMyCourses(),
      builder: (context, snap) {
        final waiting =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        if (waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }

        final cloudList = snap.data ?? const <UserMyCourse>[];

        return FutureBuilder<List<CourseBundle>>(
          key: ValueKey(_refreshKey),
          future: uid == null ? Future.value(const <CourseBundle>[]) : CourseLocalStore.listRecordedRoutes(uid),
          builder: (context, localSnap) {
            final localRoutes = localSnap.data ?? const <CourseBundle>[];

            final canRefresh = uid != null;
            Future<void> onRefresh() async {
              if (!canRefresh) return;
              try {
                final n = await RouteSyncService().syncAllRecordedRoutes();
                if (context.mounted) {
                  _snack(context, 'Senkronizasyon tamamlandı ($n rota).');
                }
              } catch (e) {
                if (context.mounted) _snack(context, '$e', err: true);
              } finally {
                if (mounted) setState(() => _refreshKey++);
              }
            }

            final plan = widget.profile?.plan;
            final promoEnabled = plan?.canPromoteDownloadedCourseToMyCourses == true;

            final hasAny = cloudList.isNotEmpty || localRoutes.isNotEmpty;

            final view = ListView(
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                _PlanHint(profile: widget.profile),
                _SharedWithMeSection(
                  onOpenEntry: (entry) async {
                    try {
                      final (doc, bundle) =
                          await RouteShareService().fetchSharedRouteBundle(entry);
                      if (!context.mounted) return;
                      final km =
                          polylineLengthKmFromEncoded(bundle.encodedPolyline);
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CourseExploreDetailScreen(
                            courseId: bundle.catalogCourseId,
                            title: bundle.name,
                            suitableVehicles:
                                'Davetli rota · ${doc.ownerName}',
                            distanceKm: km > 0 ? km : 0,
                            durationLabel: formatRecordingDurationLabel(
                              effectiveRecordingSecondsForDisplay(bundle),
                            ),
                            encodedPolyline: bundle.encodedPolyline ?? '',
                            usedCount: 0,
                            driverName: doc.ownerName,
                            routeDescription: bundle.description,
                            routePois: bundle.routePois ?? const <RoutePoi>[],
                            directSharedBundle: bundle,
                            visibility: bundle.visibility,
                          ),
                        ),
                      );
                    } catch (e) {
                      if (context.mounted) {
                        _snack(
                          context,
                          '$e'.replaceFirst('Bad state: ', ''),
                          err: true,
                        );
                      }
                    }
                  },
                ),
                if (localRoutes.isNotEmpty && uid != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Yerel rotalar',
                            style: TextStyle(
                              color: AppColors.onDark,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (localRoutes.any((b) => !b.syncedToCloud))
                          TextButton.icon(
                            onPressed: onRefresh,
                            icon: const Icon(
                              Icons.cloud_upload_outlined,
                              size: 17,
                            ),
                            label: const Text('Buluta yükle'),
                          ),
                      ],
                    ),
                  ),
                  ...localRoutes.map((b) {
                    final isEditableLocal =
                        b.catalogCourseId.startsWith('user_route_');
                    final u = uid;
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: _CompactParkurCard(
                        bundle: b,
                        isUserRecordedRoute: isEditableLocal,
                        onTap: () => _openRouteDetail(context, b,
                            isUserRoute: isEditableLocal),
                        trailing: isEditableLocal
                            ? PopupMenuButton<String>(
                                icon: const Icon(Icons.more_vert,
                                    color: AppColors.label),
                                onSelected: (v) async {
                                  if (v == 'continue') {
                                    await Navigator.of(context)
                                        .push<CourseBundle?>(
                                      MaterialPageRoute(
                                        builder: (_) => RouteCreateScreen(
                                          initialExtendBundle: b,
                                        ),
                                      ),
                                    );
                                    if (mounted) setState(() => _refreshKey++);
                                  } else if (v == 'share') {
                                    await RouteShareOwnerSheet.show(context, b);
                                  } else if (v == 'edit') {
                                    await Navigator.of(context)
                                        .push<CourseBundle?>(
                                      MaterialPageRoute(
                                        builder: (_) => LocalRouteEditScreen(
                                          uid: u,
                                          initialBundle: b,
                                        ),
                                      ),
                                    );
                                    if (mounted) setState(() => _refreshKey++);
                                  } else if (v == 'delete') {
                                    if (!context.mounted) return;
                                    // ignore: use_build_context_synchronously
                                    final ok = await _confirmDialog(
                                        context, 'Rota silinsin mi?');
                                    if (!mounted) return;
                                    if (ok != true) return;
                                    try {
                                      await CourseLocalStore.deleteBundle(
                                          u, b.catalogCourseId);
                                      if (context.mounted) {
                                        _snack(context, 'Yerel rota silindi.');
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        _snack(context, '$e', err: true);
                                      }
                                    } finally {
                                      if (mounted) {
                                        setState(() => _refreshKey++);
                                      }
                                    }
                                  }
                                },
                                itemBuilder: (context) => const [
                                  PopupMenuItem(
                                    value: 'share',
                                    child: Text('Paylaşım bileti üret (6 hane)'),
                                  ),
                                  PopupMenuItem(
                                    value: 'continue',
                                    child: Text('Kayda devam et / ekle'),
                                  ),
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Düzenle / CP buda'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Sil'),
                                  ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                    );
                  }),
                  const SizedBox(height: 14),
                ],
                if (cloudList.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 6, 16, 10),
                    child: Text(
                      'Parkurlarım (bulut)',
                      style: TextStyle(
                        color: AppColors.onDark,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ...cloudList.map((c) {
                    final cid = c.catalogCourseId ?? '';
                    final fromCat = cid.isNotEmpty;
                    final isUserRoute = cid.startsWith('user_route_');
                    final auth = uid;
                    if (!fromCat || auth == null) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: _CompactParkurCard(
                          bundle: CourseBundle(
                            catalogCourseId: cid,
                            name: c.name,
                            description: c.description,
                          ),
                          isUserRecordedRoute: false,
                          onTap: () {},
                          trailing: IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppColors.label,
                            ),
                            onPressed: () async {
                              await userCourseRepo.removeMyCourse(c.id);
                              if (context.mounted) {
                                _snack(context, 'Parkur kaydı silindi.');
                              }
                            },
                          ),
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: FutureBuilder<CourseBundle>(
                        future: _bundleForMyCourse(auth, c),
                        builder: (context, fSnap) {
                          if (fSnap.connectionState ==
                                  ConnectionState.waiting &&
                              !fSnap.hasData) {
                            return const SizedBox(
                              height: 102,
                              child: Center(
                                child: SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            );
                          }
                          final bundle = fSnap.data ??
                              CourseBundle(
                                catalogCourseId: cid,
                                name: c.name,
                                description: c.description,
                              );
                          return _CompactParkurCard(
                            bundle: bundle,
                            isUserRecordedRoute: isUserRoute,
                            onTap: () => _openRouteDetail(
                              context,
                              bundle,
                              isUserRoute: isUserRoute,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isUserRoute)
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      color: AppColors.label,
                                    ),
                                    onPressed: () async {
                                      await Navigator.of(context)
                                          .push<CourseBundle?>(
                                        MaterialPageRoute(
                                          builder: (_) => LocalRouteEditScreen(
                                            uid: auth,
                                            initialBundle: bundle,
                                          ),
                                        ),
                                      );
                                      if (mounted) {
                                        setState(() => _refreshKey++);
                                      }
                                    },
                                  ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: AppColors.label,
                                  ),
                                  onPressed: () async {
                                    await userCourseRepo.removeMyCourse(c.id);
                                    if (context.mounted) {
                                      _snack(
                                          context, 'Parkur kaydı silindi.');
                                    }
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  }),
                ],
                if (!hasAny)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.flag_outlined,
                          size: 48,
                          color: AppColors.label.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Parkurlarım boş',
                          style: TextStyle(
                            color: AppColors.onDark,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Senkronizasyon için aşağı sürükleyip bırak. '
                          '${promoEnabled ? 'İndirilen parkurları da Parkurlarım’a ekleyebilirsin (plan kotasına göre).' : ''}',
                          style: TextStyle(
                            color: AppColors.label.withValues(alpha: 0.95),
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );

            if (!canRefresh) return view;
            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: onRefresh,
              child: view,
            );
          },
        );
      },
    );
  }
}

class _SharedWithMeSection extends StatelessWidget {
  const _SharedWithMeSection({required this.onOpenEntry});

  final ValueChanged<SharedRouteEntry> onOpenEntry;

  static String _fmtExp(DateTime? d) {
    if (d == null) return 'Süresiz erişim';
    return 'Bitiş: ${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SharedRouteEntry>>(
      stream: RouteShareService().watchSharedWithMe(),
      builder: (context, snap) {
        final list = snap.data ?? const <SharedRouteEntry>[];
        if (list.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Benimle Paylaşılanlar (Davetli)',
                      style: TextStyle(
                        color: AppColors.onDark,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...list.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onOpenEntry(entry),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.route_rounded,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entry.routeName,
                                    style: const TextStyle(
                                      color: AppColors.onDark,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Paylaşan: ${entry.ownerName} · ${_fmtExp(entry.expiresAt)}',
                                    style: const TextStyle(
                                      color: AppColors.label,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              color: AppColors.label,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
