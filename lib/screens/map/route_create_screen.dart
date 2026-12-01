import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../data/course_library_exception.dart';
import '../../data/user_course_repository.dart';
import '../../data/user_repository.dart';
import '../../data/vehicle_repository.dart';
import '../../models/course_bundle.dart';
import '../../models/event_room.dart';
import '../../models/route_checkpoint.dart';
import '../../models/route_poi.dart';
import '../../models/route_share_pass.dart';
import '../../models/vehicle.dart';
import '../../services/active_event_session.dart';
import '../../services/course_local_store.dart';
import '../../services/event_room_service.dart';
import '../../services/field_location_settings.dart';
import '../../services/recording_draft_store.dart';
import '../../services/route_sync_service.dart';
import '../../services/screen_wake_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/checkpoint_utils.dart';
import '../../utils/encoded_polyline.dart';
import '../../utils/garage_route_compatibility.dart';
import '../../widgets/map_type_selector_button.dart';
import '../../widgets/sos_location_sheet.dart';
import 'course_route_map_screen.dart';

/// Kesintisiz GPS iz kaydı, 2 katmanlı Checkpoint mimarisi, kesinti/çökme kurtarma
/// ve mevcut kayıtlı rotanın üstüne kayda devam etme ekranı.
class RouteCreateScreen extends StatefulWidget {
  const RouteCreateScreen({
    super.key,
    this.initialExtendBundle,
    this.restoreDraft,
  });

  /// Mevcut kayıtlı bir rotanın üstüne devam edilecekse dolu gelir.
  final CourseBundle? initialExtendBundle;

  /// Kesinti sonrası doğrudan taslaktan kurtarma ile açılıyorsa dolu gelir.
  final ActiveRecordingDraft? restoreDraft;

  @override
  State<RouteCreateScreen> createState() => _RouteCreateScreenState();
}

class _RouteCreateScreenState extends State<RouteCreateScreen> {
  static const _turkey = LatLng(39, 35);

  GoogleMapController? _mapController;
  LatLng _cameraTarget = _turkey;
  double _zoom = 5.5;
  bool _myLocationOk = false;
  LocationPermission? _permission;
  Object? _loadError;

  bool _recording = false;
  bool _followUser = true;
  bool _keepScreenOn = true;
  bool _isSaving = false;
  bool _savedAndClosing = false;
  String? _draftRouteId;
  String? _extendingCourseId;
  String? _extendingRouteName;
  String? _extendingRouteDescription;
  MapType _mapType = MapType.terrain;

  StreamSubscription<Position>? _posSub;
  Timer? _clockTicker;
  final List<LatLng> _trackPoints = [];
  final List<RoutePoi> _pois = [];
  List<RouteCheckpoint> _checkpoints = [];
  double _distSinceLastCpMeters = 0.0;

  LatLng? _lastFix;
  double _speedKmh = 0;
  int? _altitudeM;

  int _accumulatedActiveSeconds = 0;
  DateTime? _activeSegmentStartedAt;

  bool get _isPaused => !_recording && _trackPoints.isNotEmpty;

  bool get _hasUnsavedWork =>
      !_savedAndClosing &&
      (_recording || _trackPoints.length >= 2 || _pois.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _hydrateInitialData();
    _primeLocation();
  }

  void _hydrateInitialData() {
    final draft = widget.restoreDraft;
    if (draft != null && draft.trackPoints.isNotEmpty) {
      _applyDraft(draft);
      return;
    }

    final ext = widget.initialExtendBundle;
    if (ext != null) {
      _extendingCourseId = ext.catalogCourseId;
      _extendingRouteName = ext.name;
      _extendingRouteDescription = ext.description;
      _draftRouteId = ext.catalogCourseId;
      _accumulatedActiveSeconds = ext.recordingDurationSeconds ?? 0;
      if (ext.hasPolyline) {
        final decoded = PolylinePoints.decodePolyline(ext.encodedPolyline!);
        _trackPoints.addAll(
          decoded.map((p) => LatLng(p.latitude, p.longitude)),
        );
      }
      if (ext.routePois != null) {
        _pois.addAll(ext.routePois!);
      }
      _checkpoints = CheckpointUtils.normalizeForPoints(
        _trackPoints,
        ext.checkpoints,
      );
      if (_trackPoints.isNotEmpty) {
        _cameraTarget = _trackPoints.last;
        _zoom = 15;
      }
      return;
    }

    // Yeni kayıt açılışında yarım kalmış taslak varsa kurtarma öner.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkOrphanedDraftOnOpen());
    });
  }

  void _applyDraft(ActiveRecordingDraft draft) {
    _draftRouteId = draft.draftRouteId;
    _extendingCourseId = draft.extendingCourseId;
    _extendingRouteName = draft.extendingRouteName;
    _extendingRouteDescription = draft.extendingRouteDescription;
    _trackPoints
      ..clear()
      ..addAll(draft.trackPoints);
    _pois
      ..clear()
      ..addAll(draft.pois);
    _checkpoints = CheckpointUtils.normalizeForPoints(
      _trackPoints,
      draft.checkpoints,
    );
    _accumulatedActiveSeconds = draft.accumulatedActiveSeconds;
    _distSinceLastCpMeters = _computeTailDistFromLastCheckpoint();
    if (_trackPoints.isNotEmpty) {
      _cameraTarget = _trackPoints.last;
      _zoom = 15.5;
    }
  }

  double _computeTailDistFromLastCheckpoint() {
    if (_checkpoints.isEmpty || _trackPoints.length < 2) return 0;
    final lastCpIdx = _checkpoints.last.pointIndex;
    var sum = 0.0;
    for (var i = lastCpIdx + 1; i < _trackPoints.length; i++) {
      sum += Geolocator.distanceBetween(
        _trackPoints[i - 1].latitude,
        _trackPoints[i - 1].longitude,
        _trackPoints[i].latitude,
        _trackPoints[i].longitude,
      );
    }
    return sum;
  }

  Future<void> _checkOrphanedDraftOnOpen() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || !mounted) return;
    final draft = await RecordingDraftStore.readDraft(uid);
    if (draft == null || !mounted || _trackPoints.isNotEmpty) return;

    final cps = CheckpointUtils.normalizeForPoints(
      draft.trackPoints,
      draft.checkpoints,
    );
    final km = CheckpointUtils.distanceMetersUpToIndex(
          draft.trackPoints,
          draft.trackPoints.length - 1,
          cps,
        ) /
        1000.0;
    final cpCode = cps.isNotEmpty ? cps.last.codeLabel : 'CP-1';

    final restore = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: const Text(
          'Yarım kalan rota kaydı bulundu',
          style: TextStyle(color: AppColors.onDark),
        ),
        content: Text(
          'Son tutarlı nokta: $cpCode · ${km.toStringAsFixed(2)} km '
          '(${draft.pois.length} işaret).\n\n'
          'Kaldığınız checkpoint noktasından kayda devam etmek ister misiniz?',
          style: const TextStyle(color: AppColors.label, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Taslağı sil'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Son CP’den devam et'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (restore == true) {
      setState(() => _applyDraft(draft));
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitAll());
    } else {
      await RecordingDraftStore.clearDraft(uid);
    }
  }

  Future<void> _persistDraftNow() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || _trackPoints.isEmpty) return;
    final id =
        _draftRouteId ?? 'user_route_${DateTime.now().millisecondsSinceEpoch}';
    _draftRouteId = id;
    final draft = ActiveRecordingDraft(
      draftRouteId: id,
      trackPoints: List<LatLng>.from(_trackPoints),
      pois: List<RoutePoi>.from(_pois),
      checkpoints: List<RouteCheckpoint>.from(_checkpoints),
      accumulatedActiveSeconds: _currentActiveSeconds,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      extendingCourseId: _extendingCourseId,
      extendingRouteName: _extendingRouteName,
      extendingRouteDescription: _extendingRouteDescription,
    );
    await RecordingDraftStore.writeDraft(uid, draft);
  }

  void _startClockTicker() {
    _clockTicker?.cancel();
    _clockTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _recording) {
        setState(() {});
      }
    });
  }

  void _stopClockTicker() {
    _clockTicker?.cancel();
    _clockTicker = null;
  }

  Future<void> _primeLocation() async {
    if (kIsWeb) {
      setState(() => _loadError = 'Bu akış şimdilik mobil için.');
      return;
    }
    try {
      final ok = await Geolocator.isLocationServiceEnabled();
      if (!ok) {
        setState(() => _permission = LocationPermission.denied);
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      setState(() => _permission = perm);
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      final p = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      final fix = LatLng(p.latitude, p.longitude);
      setState(() {
        if (_trackPoints.isEmpty) {
          _cameraTarget = fix;
          _zoom = 15;
        }
        _myLocationOk = true;
        _lastFix = fix;
        _altitudeM = p.altitude.round();
      });
      if (_trackPoints.length >= 2) {
        _fitAll();
      } else {
        await _mapController?.animateCamera(
          CameraUpdate.newLatLngZoom(_cameraTarget, _zoom),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  /// İlk başlatmada yeni oturum açar; duraklatılmış veya mevcut rota yüklüyse
  /// son checkpoint'ten kaldığı yerden sürdürür (kopukluk varsa koruma sorar).
  Future<void> _startOrResumeRecording({
    bool? forceNewSegment,
    bool markVerifiedCheckpoint = false,
  }) async {
    if (!_myLocationOk) {
      _snack('Önce konum izni ve GPS gerekli.', err: true);
      return;
    }
    if (_recording) return;
    try {
      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
        ),
      );
      if (!mounted) return;
      final ll = LatLng(current.latitude, current.longitude);
      final resuming = _trackPoints.isNotEmpty;

      var startsNewSeg = forceNewSegment ?? false;
      if (resuming && forceNewSegment == null) {
        final gapM = Geolocator.distanceBetween(
          _trackPoints.last.latitude,
          _trackPoints.last.longitude,
          ll.latitude,
          ll.longitude,
        );
        if (gapM > 50.0) {
          final choice = await _askGapHandlingDialog(gapM.round());
          if (!mounted || choice == null) return;
          startsNewSeg = choice;
        }
      }

      setState(() {
        _recording = true;
        _draftRouteId ??=
            'user_route_${DateTime.now().millisecondsSinceEpoch}';
        if (!resuming) {
          _trackPoints.add(ll);
          _accumulatedActiveSeconds = 0;
          _distSinceLastCpMeters = 0;
          _checkpoints = [
            RouteCheckpoint(
              id: 1,
              pointIndex: 0,
              latitude: ll.latitude,
              longitude: ll.longitude,
              isVerified: true,
              label: 'Başlangıç',
              createdAtMs: DateTime.now().millisecondsSinceEpoch,
            ),
          ];
        } else {
          final dist = Geolocator.distanceBetween(
            _trackPoints.last.latitude,
            _trackPoints.last.longitude,
            ll.latitude,
            ll.longitude,
          );
          if (dist >= 4 || startsNewSeg || markVerifiedCheckpoint) {
            _trackPoints.add(ll);
            final newIdx = _trackPoints.length - 1;
            if (startsNewSeg || markVerifiedCheckpoint) {
              _checkpoints.add(
                RouteCheckpoint(
                  id: _checkpoints.length + 1,
                  pointIndex: newIdx,
                  latitude: ll.latitude,
                  longitude: ll.longitude,
                  isVerified: true,
                  startsNewSegment: startsNewSeg,
                  label: startsNewSeg ? 'Yeni etap (doğrulanmış)' : 'Doğrulanmış konum',
                  createdAtMs: DateTime.now().millisecondsSinceEpoch,
                ),
              );
              _distSinceLastCpMeters = 0;
            }
          }
        }
        _lastFix = ll;
        _altitudeM = current.altitude.round();
        _activeSegmentStartedAt = DateTime.now();
      });

      unawaited(_persistDraftNow());
      if (_keepScreenOn) {
        unawaited(ScreenWakeService.setKeepOn(true));
      }
      _startClockTicker();
      await _mapController?.animateCamera(CameraUpdate.newLatLngZoom(ll, 16));

      await _posSub?.cancel();
      _posSub = Geolocator.getPositionStream(
        locationSettings: FieldLocationSettings.recording(),
      ).listen(
        (pos) {
          if (!mounted) return;
          if (_trackPoints.isNotEmpty && pos.accuracy > 38.0) {
            return;
          }
          final p = LatLng(pos.latitude, pos.longitude);
          final spd = pos.speed > 0 ? pos.speed * 3.6 : 0.0;
          var createdAutoCp = false;

          setState(() {
            if (_trackPoints.isNotEmpty) {
              final stepM = Geolocator.distanceBetween(
                _trackPoints.last.latitude,
                _trackPoints.last.longitude,
                p.latitude,
                p.longitude,
              );
              _distSinceLastCpMeters += stepM;
            }
            _lastFix = p;
            _speedKmh = spd < 1.0 ? 0 : spd;
            _altitudeM = pos.altitude.round();
            _trackPoints.add(p);

            if (_distSinceLastCpMeters >=
                CheckpointUtils.defaultAutoIntervalMeters) {
              _checkpoints.add(
                RouteCheckpoint(
                  id: _checkpoints.length + 1,
                  pointIndex: _trackPoints.length - 1,
                  latitude: p.latitude,
                  longitude: p.longitude,
                  label: 'Otomatik',
                  createdAtMs: DateTime.now().millisecondsSinceEpoch,
                ),
              );
              _distSinceLastCpMeters = 0;
              createdAutoCp = true;
            }
          });

          if (createdAutoCp) {
            unawaited(_persistDraftNow());
          }
          if (_followUser) {
            _mapController?.animateCamera(CameraUpdate.newLatLng(p));
          }
        },
        onError: (Object e) {
          if (mounted) _snack('Konum akışı: $e', err: true);
        },
      );
    } catch (e) {
      _snack('Kayıt başlatılamadı: $e', err: true);
    }
  }

  /// `true` = yeni etap (düz çizgi çekme), `false` = son noktaya düz bağla, `null` = iptal.
  Future<bool?> _askGapHandlingDialog(int gapMeters) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: const Text(
          'Konum farkı algılandı',
          style: TextStyle(color: AppColors.onDark),
        ),
        content: Text(
          'Son kayıt noktası ile aracın şu anki konumu arasında $gapMeters m mesafe var.\n\n'
          'Arazi üzerinden kuş uçuşu düz çizgi çekmemek için buradan yeni etap olarak başlatılsın mı?',
          style: const TextStyle(color: AppColors.label, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Vazgeç'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Düz bağla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yeni etap başlat'),
          ),
        ],
      ),
    );
  }

  /// Aracın bulunduğu güncel konumu doğrulanmış checkpoint olarak mühürler.
  Future<void> _stampVerifiedCheckpointHere() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
        ),
      );
      if (!mounted) return;
      final ll = LatLng(pos.latitude, pos.longitude);
      await HapticFeedback.mediumImpact();
      if (!mounted) return;

      setState(() {
        if (_trackPoints.isEmpty ||
            Geolocator.distanceBetween(
                  _trackPoints.last.latitude,
                  _trackPoints.last.longitude,
                  ll.latitude,
                  ll.longitude,
                ) >=
                2) {
          _trackPoints.add(ll);
        }
        final ptIdx = _trackPoints.length - 1;
        if (_checkpoints.isNotEmpty && _checkpoints.last.pointIndex == ptIdx) {
          _checkpoints[_checkpoints.length - 1] =
              _checkpoints.last.copyWith(
            isVerified: true,
            label: 'Doğrulanmış konum',
          );
        } else {
          _checkpoints.add(
            RouteCheckpoint(
              id: _checkpoints.length + 1,
              pointIndex: ptIdx,
              latitude: ll.latitude,
              longitude: ll.longitude,
              isVerified: true,
              label: 'Doğrulanmış konum',
              createdAtMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        }
        _distSinceLastCpMeters = 0;
        _lastFix = ll;
      });
      await _persistDraftNow();
      if (mounted) {
        _snack('${_checkpoints.last.codeLabel} doğrulanmış konum olarak kaydedildi.');
      }
    } catch (e) {
      if (mounted) _snack('Konum doğrulanamadı: $e', err: true);
    }
  }

  /// Seçilen `keepCpArrayIndex` (dahil) sonrasındaki tüm hatalı checkpoint ve GPS izini budar.
  Future<void> _rollbackToCheckpointIndex(int keepCpArrayIndex) async {
    if (keepCpArrayIndex < 0 || keepCpArrayIndex >= _checkpoints.length - 1) {
      return;
    }
    final targetCp = _checkpoints[keepCpArrayIndex];
    final cutPointIndex = targetCp.pointIndex.clamp(0, _trackPoints.length - 1);

    setState(() {
      _trackPoints.removeRange(cutPointIndex + 1, _trackPoints.length);
      _checkpoints = _checkpoints.sublist(0, keepCpArrayIndex + 1);
      _distSinceLastCpMeters = 0;
      _lastFix = _trackPoints.isNotEmpty ? _trackPoints.last : _lastFix;

      // Budanan kuyrukta kalan (kalan izden >120m uzaktaki) sahipsiz POI'leri temizle.
      _pois.removeWhere((poi) {
        var minD = double.infinity;
        for (final tp in _trackPoints) {
          final d = Geolocator.distanceBetween(
            poi.latitude,
            poi.longitude,
            tp.latitude,
            tp.longitude,
          );
          if (d < minD) minD = d;
        }
        return minD > 120.0;
      });
    });

    await _persistDraftNow();
    if (mounted) {
      _snack(
        '${targetCp.codeLabel} sonrasındaki hatalı bölüm silindi.',
      );
    }
  }

  Future<void> _openCheckpointManagerSheet() async {
    if (_checkpoints.isEmpty && _trackPoints.isNotEmpty) {
      _checkpoints = CheckpointUtils.normalizeForPoints(_trackPoints, null);
    }
    if (_checkpoints.isEmpty) {
      _snack('Henüz oluşturulmuş bir checkpoint yok.');
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModal) {
            final canDeleteLast = _checkpoints.length > 1;
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.68,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.flag_circle_rounded,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Checkpoint Yönetimi (${_checkpoints.length})',
                              style: const TextStyle(
                                color: AppColors.onDark,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(
                              Icons.close,
                              color: AppColors.label,
                            ),
                          ),
                        ],
                      ),
                      const Text(
                        'Yanlış patika veya GPS sapmasında son hatalı checkpoint’leri silip '
                        'aracın bulunduğu doğru konumdan kayda devam edebilirsiniz.',
                        style: TextStyle(
                          color: AppColors.label,
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: canDeleteLast
                                  ? () async {
                                      await _rollbackToCheckpointIndex(
                                        _checkpoints.length - 2,
                                      );
                                      if (ctx.mounted) setModal(() {});
                                    }
                                  : null,
                              icon: const Icon(
                                Icons.backspace_outlined,
                                size: 17,
                              ),
                              label: const Text('Son CP’yi sil'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: () async {
                                Navigator.pop(ctx);
                                if (_recording) {
                                  await _stampVerifiedCheckpointHere();
                                } else {
                                  await _startOrResumeRecording(
                                    markVerifiedCheckpoint: true,
                                  );
                                }
                              },
                              icon: const Icon(
                                Icons.verified_outlined,
                                size: 18,
                              ),
                              label: Text(
                                _recording
                                    ? 'Konumu CP doğrula'
                                    : 'Doğrula & Devam et',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.separated(
                          itemCount: _checkpoints.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, idx) {
                            final revIdx = _checkpoints.length - 1 - idx;
                            final cp = _checkpoints[revIdx];
                            final isLatest = revIdx == _checkpoints.length - 1;
                            final distKm =
                                CheckpointUtils.distanceMetersUpToIndex(
                                      _trackPoints,
                                      cp.pointIndex,
                                      _checkpoints,
                                    ) /
                                    1000.0;
                            return Container(
                              decoration: BoxDecoration(
                                color: AppColors.chipIdle,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isLatest
                                      ? AppColors.primary
                                      : AppColors.border,
                                ),
                              ),
                              child: ListTile(
                                dense: true,
                                leading: Icon(
                                  cp.isVerified
                                      ? Icons.verified_rounded
                                      : Icons.radio_button_checked,
                                  color: cp.isVerified
                                      ? Colors.cyanAccent
                                      : AppColors.label,
                                  size: 20,
                                ),
                                title: Text(
                                  cp.displayTitle,
                                  style: const TextStyle(
                                    color: AppColors.onDark,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${distKm.toStringAsFixed(2)} km${cp.startsNewSegment ? " · Yeni etap başı" : ""}',
                                  style: const TextStyle(
                                    color: AppColors.label,
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: isLatest
                                    ? const Text(
                                        'Son nokta',
                                        style: TextStyle(
                                          color: AppColors.primary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      )
                                    : TextButton(
                                        onPressed: () async {
                                          await _rollbackToCheckpointIndex(
                                            revIdx,
                                          );
                                          if (ctx.mounted) setModal(() {});
                                        },
                                        child: const Text('Buraya sar'),
                                      ),
                                onTap: () {
                                  _mapController?.animateCamera(
                                    CameraUpdate.newLatLngZoom(
                                      LatLng(cp.latitude, cp.longitude),
                                      16.5,
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Kaydı duraklatır; mevcut izi ve checkpoint taslağını diske yazar.
  Future<void> _pauseRecording() async {
    await _posSub?.cancel();
    _posSub = null;
    _stopClockTicker();
    if (!mounted) return;
    setState(() {
      if (_recording && _activeSegmentStartedAt != null) {
        final seg =
            DateTime.now().difference(_activeSegmentStartedAt!).inSeconds;
        if (seg > 0) _accumulatedActiveSeconds += seg;
      }
      _activeSegmentStartedAt = null;
      _recording = false;
      _speedKmh = 0;
    });
    await _persistDraftNow();
  }

  void _toggleKeepScreenOn() {
    final next = !_keepScreenOn;
    setState(() => _keepScreenOn = next);
    if (_recording) {
      unawaited(ScreenWakeService.setKeepOn(next));
    }
  }

  Set<Marker> get _markers {
    final out = <Marker>{};
    for (var i = 0; i < _pois.length; i++) {
      final poi = _pois[i];
      out.add(
        Marker(
          markerId: MarkerId('poi_$i'),
          position: LatLng(poi.latitude, poi.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
          infoWindow: InfoWindow(
            title: poi.categoryLabelTr,
            snippet: poi.note.isEmpty ? null : poi.note,
          ),
        ),
      );
    }
    for (final cp in _checkpoints) {
      if (cp.pointIndex == 0 ||
          (_trackPoints.length > 1 && cp.pointIndex == _trackPoints.length - 1)) {
        continue;
      }
      out.add(
        Marker(
          markerId: MarkerId('cp_${cp.id}'),
          position: LatLng(cp.latitude, cp.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            cp.isVerified
                ? BitmapDescriptor.hueCyan
                : BitmapDescriptor.hueViolet,
          ),
          infoWindow: InfoWindow(title: cp.displayTitle),
        ),
      );
    }
    if (_trackPoints.isNotEmpty) {
      out.add(
        Marker(
          markerId: const MarkerId('start'),
          position: _trackPoints.first,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
          infoWindow: const InfoWindow(title: 'CP-1 · Başlangıç'),
        ),
      );
      if (_trackPoints.length > 1) {
        out.add(
          Marker(
            markerId: const MarkerId('end'),
            position: _trackPoints.last,
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueAzure,
            ),
            infoWindow: InfoWindow(
              title: _checkpoints.isNotEmpty
                  ? 'Son iz (${_checkpoints.last.codeLabel})'
                  : 'Son GPS',
            ),
          ),
        );
      }
    }
    return out;
  }

  Set<Polyline> get _polylines {
    final segments = CheckpointUtils.splitIntoSegments(
      _trackPoints,
      _checkpoints,
    );
    return {
      for (var i = 0; i < segments.length; i++)
        Polyline(
          polylineId: PolylineId('track_seg_$i'),
          points: segments[i],
          color: AppColors.primary,
          width: 5,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
    };
  }

  double _trackLengthMeters() {
    if (_trackPoints.length < 2) return 0;
    return CheckpointUtils.distanceMetersUpToIndex(
      _trackPoints,
      _trackPoints.length - 1,
      _checkpoints,
    );
  }

  String _lengthLabel() {
    final m = _trackLengthMeters();
    if (m < 1) return '—';
    if (m < 1000) return '${m.round()} m';
    return '${(m / 1000).toStringAsFixed(2)} km';
  }

  int get _currentActiveSeconds {
    var total = _accumulatedActiveSeconds;
    if (_recording && _activeSegmentStartedAt != null) {
      final delta =
          DateTime.now().difference(_activeSegmentStartedAt!).inSeconds;
      if (delta > 0) total += delta;
    }
    return total;
  }

  String _elapsedLabel() {
    final totalSec = _currentActiveSeconds;
    if (totalSec <= 0 && !_recording) return '—';
    final d = Duration(seconds: totalSec);
    final mm = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final hh = d.inHours;
    final ss = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hh > 0) return '$hh:$mm:$ss';
    return '${d.inMinutes}:$ss';
  }

  int? _computeRecordingDurationSeconds() {
    final active = _currentActiveSeconds;
    if (active >= 1) return active;
    if (_trackPoints.length >= 2) {
      final m = _trackLengthMeters();
      if (m <= 0) return null;
      const avgMs = 4.0;
      return math.max(1, (m / avgMs).round());
    }
    return null;
  }

  bool get _canSave {
    if (_trackPoints.length >= 2) return true;
    if (_pois.isNotEmpty && _trackPoints.isNotEmpty) return true;
    return false;
  }

  List<LatLng> _pointsForEncoding() {
    if (_trackPoints.length >= 2) return List<LatLng>.from(_trackPoints);
    if (_trackPoints.length == 1 && _pois.isNotEmpty) {
      final a = _trackPoints.first;
      return [a, LatLng(a.latitude + 2e-5, a.longitude + 2e-5)];
    }
    return [];
  }

  void _fitAll() {
    final pts = <LatLng>[..._trackPoints];
    for (final p in _pois) {
      pts.add(LatLng(p.latitude, p.longitude));
    }
    if (pts.length < 2) return;
    double minLat = pts.first.latitude;
    double maxLat = minLat;
    double minLng = pts.first.longitude;
    double maxLng = minLng;
    for (final p in pts) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
    _mapController?.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(minLat, minLng),
          northeast: LatLng(maxLat, maxLng),
        ),
        56,
      ),
    );
  }

  void _snack(String msg, {bool err = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: err ? Colors.red.shade800 : null,
      ),
    );
  }

  Future<void> _dropQuickPoi(String category, String labelTr) async {
    LatLng? target = _lastFix;
    if (target == null) {
      try {
        final p = await Geolocator.getCurrentPosition();
        target = LatLng(p.latitude, p.longitude);
      } catch (e) {
        if (mounted) _snack('Konum alınamadı: $e', err: true);
        return;
      }
    }
    await HapticFeedback.mediumImpact();
    if (!mounted) return;
    late final int addedIdx;
    setState(() {
      _pois.add(
        RoutePoi(
          latitude: target!.latitude,
          longitude: target.longitude,
          note: '',
          category: category,
        ),
      );
      addedIdx = _pois.length - 1;
    });
    unawaited(_persistDraftNow());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$labelTr işareti eklendi.'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        action: SnackBarAction(
          label: 'Not ekle',
          textColor: Colors.white,
          onPressed: () {
            if (addedIdx >= 0 && addedIdx < _pois.length) {
              unawaited(_editExistingPoiNote(addedIdx));
            }
          },
        ),
      ),
    );
  }

  Future<void> _editExistingPoiNote(int index) async {
    if (index < 0 || index >= _pois.length) return;
    final existing = _pois[index];
    final ctrl = TextEditingController(text: existing.note);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.card,
          title: Text(
            '${existing.categoryLabelTr} notu',
            style: const TextStyle(color: AppColors.onDark),
          ),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            maxLines: 3,
            style: const TextStyle(color: AppColors.onDark),
            decoration: const InputDecoration(
              hintText: 'Örn: Sol şeritten geçin, sağ taraf derin balçık',
              hintStyle: TextStyle(color: AppColors.label),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Kaydet'),
            ),
          ],
        ),
      );
      if (ok == true && mounted && index < _pois.length) {
        setState(() {
          _pois[index] = RoutePoi(
            latitude: existing.latitude,
            longitude: existing.longitude,
            note: ctrl.text.trim(),
            category: existing.category,
          );
        });
        unawaited(_persistDraftNow());
      }
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _openPoiEditor(LatLng position) async {
    if (!_recording && _trackPoints.isEmpty) {
      _snack('İşaret eklemek için önce kaydı başlatın.', err: true);
      return;
    }
    String? category = 'fallen_tree';
    final noteCtrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: StatefulBuilder(
            builder: (context, setModal) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Yol işareti',
                    style: TextStyle(
                      color: AppColors.onDark,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Örn: devrilmiş ağaç, çamur, kavşak, kamp/su.',
                    style: TextStyle(color: AppColors.label, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _catChip('Ağaç / engel', 'fallen_tree', category, setModal,
                          (v) => category = v),
                      _catChip('Çamur', 'mud', category, setModal,
                          (v) => category = v),
                      _catChip('Tehlike', 'quick_risk', category, setModal,
                          (v) => category = v),
                      _catChip('Taşlık', 'rocky', category, setModal,
                          (v) => category = v),
                      _catChip('Kavşak / sapak', 'junction', category, setModal,
                          (v) => category = v),
                      _catChip('Kamp / su', 'camp_water', category, setModal,
                          (v) => category = v),
                      _catChip('Diğer', 'other', category, setModal,
                          (v) => category = v),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    style: const TextStyle(color: AppColors.onDark),
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Açıklama',
                      labelStyle: TextStyle(color: AppColors.label),
                      hintText: 'Devrilmiş çam ağacı — geçiş dar',
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('İptal'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('İşaretle'),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        );
      },
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (!mounted || ok != true) return;

    setState(() {
      _pois.add(
        RoutePoi(
          latitude: position.latitude,
          longitude: position.longitude,
          note: note,
          category: category,
        ),
      );
    });
    unawaited(_persistDraftNow());
    _snack('İşaret eklendi.');
  }

  static Widget _catChip(
    String label,
    String value,
    String? selected,
    void Function(void Function()) setModal,
    void Function(String) onPick,
  ) {
    final sel = selected == value;
    return FilterChip(
      label: Text(label),
      selected: sel,
      onSelected: (_) {
        setModal(() => onPick(value));
      },
    );
  }

  Future<void> _addDetailedPoiHere() async {
    final fix = _lastFix;
    if (fix == null) {
      try {
        final p = await Geolocator.getCurrentPosition();
        if (!mounted) return;
        await _openPoiEditor(LatLng(p.latitude, p.longitude));
      } catch (e) {
        _snack('Konum alınamadı: $e', err: true);
      }
      return;
    }
    await _openPoiEditor(fix);
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: const Text(
          'Temizle',
          style: TextStyle(color: AppColors.onDark),
        ),
        content: const Text(
          'Toplanan tüm GPS izi, checkpoint’ler ve işaretler sıfırlansın mı?',
          style: TextStyle(color: AppColors.label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _pauseRecording();
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        await RecordingDraftStore.clearDraft(uid);
      }
      unawaited(ScreenWakeService.setKeepOn(false));
      setState(() {
        _draftRouteId = null;
        _extendingCourseId = null;
        _extendingRouteName = null;
        _extendingRouteDescription = null;
        _trackPoints.clear();
        _pois.clear();
        _checkpoints = [];
        _distSinceLastCpMeters = 0;
        _accumulatedActiveSeconds = 0;
        _activeSegmentStartedAt = null;
      });
    }
  }

  Future<bool?> _confirmDiscardExit() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(
          _recording ? 'Kayıt devam ediyor' : 'Kaydedilmemiş değişiklik var',
          style: const TextStyle(color: AppColors.onDark),
        ),
        content: Text(
          _recording
              ? 'Şu an GPS kaydı açık. Çıkarsanız aktif oturum sonlandırılacak.'
              : 'Bu ekrandan kaydetmeden çıkarsanız eklediğiniz son rota izi uygulanmayacak.',
          style: const TextStyle(color: AppColors.label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Kayda dön'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kaydetmeden çık'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveRoute() async {
    if (_isSaving) return;
    if (!_canSave) {
      _snack(
        'Kayıt için en az iki GPS noktası veya tek GPS + işaret gerekir. '
        'Kaydı başlatıp hareket edin.',
        err: true,
      );
      return;
    }
    if (_recording) {
      _snack('Önce kaydı duraklatın.', err: true);
      return;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      _snack('Oturum yok.', err: true);
      return;
    }

    final encPoints = _pointsForEncoding();
    if (encPoints.length < 2) {
      _snack('Kaydedilecek rota yok.', err: true);
      return;
    }

    final isExtending =
        _extendingCourseId != null && _extendingCourseId!.isNotEmpty;
    final nameCtrl = TextEditingController(
      text: isExtending && (_extendingRouteName ?? '').trim().isNotEmpty
          ? _extendingRouteName!.trim()
          : 'Rota ${DateTime.now().toIso8601String().substring(0, 10)}',
    );
    final descCtrl = TextEditingController(
      text: isExtending ? (_extendingRouteDescription ?? '').trim() : '',
    );
    var overwriteExisting = isExtending;
    var selectedVisibility =
        widget.initialExtendBundle?.visibility ?? RouteVisibility.city;
    var selectedDifficulty =
        widget.initialExtendBundle?.difficulty ?? 'Orta';
    var selectedTire = widget.initialExtendBundle?.recommendedTire;
    var reqWinch = widget.initialExtendBundle?.requiresWinch ?? false;
    var reqLowRange = widget.initialExtendBundle?.requiresLowRange ?? false;
    var selectedVehicleLabel =
        widget.initialExtendBundle?.recordedVehicleName;

    List<Vehicle> myVehicles = const <Vehicle>[];
    try {
      myVehicles = await VehicleRepository().watchMyVehicles().first;
      if (selectedVehicleLabel == null && myVehicles.isNotEmpty) {
        selectedVehicleLabel =
            GarageRouteCompatibility.formatVehicleSnapshot(myVehicles.first);
      }
    } catch (_) {}
    if (!mounted) return;

    bool? dialogResult;
    String? nameFromDialog;
    String? descFromDialog;

    try {
      dialogResult = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (context, setModal) => AlertDialog(
            backgroundColor: AppColors.card,
            title: Text(
              isExtending ? 'Rotayı güncelle / kaydet' : 'Rotayı kaydet',
              style: const TextStyle(color: AppColors.onDark),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    style: const TextStyle(color: AppColors.onDark),
                    decoration: const InputDecoration(
                      labelText: 'Rota adı',
                      labelStyle: TextStyle(color: AppColors.label),
                    ),
                    autofocus: !isExtending,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    style: const TextStyle(color: AppColors.onDark),
                    decoration: const InputDecoration(
                      labelText: 'Açıklama (opsiyonel)',
                      labelStyle: TextStyle(color: AppColors.label),
                    ),
                    minLines: 2,
                    maxLines: 4,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Görünürlük & Doğa Koruma',
                    style: TextStyle(
                      color: AppColors.onDark,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final v in const [
                        RouteVisibility.city,
                        RouteVisibility.privateOnly,
                        RouteVisibility.sharedPass,
                      ])
                        ChoiceChip(
                          label: Text(RouteVisibility.label(v)),
                          selected: selectedVisibility == v,
                          selectedColor: AppColors.primary,
                          backgroundColor: AppColors.chipIdle,
                          labelStyle: TextStyle(
                            color: selectedVisibility == v
                                ? Colors.white
                                : AppColors.onDark,
                            fontSize: 12,
                            fontWeight: selectedVisibility == v
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                          onSelected: (_) =>
                              setModal(() => selectedVisibility = v),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    RouteVisibility.subtitle(selectedVisibility),
                    style: const TextStyle(
                      color: AppColors.label,
                      fontSize: 11.5,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Zorluk & Donanım Uyumu (Garaj)',
                    style: TextStyle(
                      color: AppColors.onDark,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final d in const ['Kolay', 'Orta', 'Zor', 'Ekstrem'])
                        ChoiceChip(
                          label: Text(d),
                          selected: selectedDifficulty == d,
                          selectedColor: AppColors.primary,
                          backgroundColor: AppColors.chipIdle,
                          labelStyle: TextStyle(
                            color: selectedDifficulty == d
                                ? Colors.white
                                : AppColors.onDark,
                            fontSize: 12,
                          ),
                          onSelected: (_) =>
                              setModal(() => selectedDifficulty = d),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final entry in const <(String?, String)>[
                        (null, 'Farketmez'),
                        ('at', 'A/T+'),
                        ('mt', 'M/T+'),
                        ('extreme', 'Extreme'),
                      ])
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: selectedTire == entry.$1,
                          selectedColor: AppColors.primary,
                          backgroundColor: AppColors.chipIdle,
                          labelStyle: TextStyle(
                            color: selectedTire == entry.$1
                                ? Colors.white
                                : AppColors.onDark,
                            fontSize: 12,
                          ),
                          onSelected: (_) =>
                              setModal(() => selectedTire = entry.$1),
                        ),
                      FilterChip(
                        label: const Text('4L Ağır Devir'),
                        selected: reqLowRange,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.chipIdle,
                        labelStyle: TextStyle(
                          color: reqLowRange ? Colors.white : AppColors.onDark,
                          fontSize: 12,
                        ),
                        onSelected: (v) => setModal(() => reqLowRange = v),
                      ),
                      FilterChip(
                        label: const Text('Vinç Önerilir'),
                        selected: reqWinch,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.chipIdle,
                        labelStyle: TextStyle(
                          color: reqWinch ? Colors.white : AppColors.onDark,
                          fontSize: 12,
                        ),
                        onSelected: (v) => setModal(() => reqWinch = v),
                      ),
                    ],
                  ),
                  if (myVehicles.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String?>(
                      initialValue: selectedVehicleLabel,
                      dropdownColor: AppColors.card,
                      style: const TextStyle(
                        color: AppColors.onDark,
                        fontSize: 13,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Kaydeden araç (Garajım)',
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Belirtme'),
                        ),
                        ...myVehicles.map((v) {
                          final snap =
                              GarageRouteCompatibility.formatVehicleSnapshot(v);
                          return DropdownMenuItem<String?>(
                            value: snap,
                            child: Text(snap),
                          );
                        }),
                      ],
                      onChanged: (val) =>
                          setModal(() => selectedVehicleLabel = val),
                    ),
                  ],
                  if (isExtending) ...[
                    const SizedBox(height: 14),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: overwriteExisting,
                      activeTrackColor: AppColors.primary,
                      title: const Text(
                        'Mevcut rotanın üzerine yaz',
                        style: TextStyle(
                          color: AppColors.onDark,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        overwriteExisting
                            ? 'Aynı rota güncellenir'
                            : 'Yeni bir kopya rota oluşturulur',
                        style: const TextStyle(
                          color: AppColors.label,
                          fontSize: 12,
                        ),
                      ),
                      onChanged: (v) => setModal(() => overwriteExisting = v),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('İptal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Kaydet'),
              ),
            ],
          ),
        ),
      );
      if (dialogResult == true) {
        nameFromDialog = nameCtrl.text.trim();
        descFromDialog = descCtrl.text.trim();
      }
    } finally {
      nameCtrl.dispose();
      descCtrl.dispose();
    }
    if (!mounted || dialogResult != true || _isSaving) return;

    final name = nameFromDialog ?? '';
    if (name.isEmpty) {
      _snack('İsim boş olamaz.', err: true);
      return;
    }

    final String id;
    if (isExtending && overwriteExisting) {
      id = _extendingCourseId!;
    } else if (!isExtending && _draftRouteId != null) {
      id = _draftRouteId!;
    } else {
      id = 'user_route_${DateTime.now().millisecondsSinceEpoch}';
    }
    _draftRouteId = id;

    final normalizedCps = CheckpointUtils.normalizeForPoints(
      encPoints,
      _checkpoints,
    );
    final encoded = encodePolyline(encPoints);
    final allLat = <double>[
      ...encPoints.map((e) => e.latitude),
      ..._pois.map((e) => e.latitude),
    ];
    final allLng = <double>[
      ...encPoints.map((e) => e.longitude),
      ..._pois.map((e) => e.longitude),
    ];
    final cLat = allLat.reduce((a, b) => a + b) / allLat.length;
    final cLng = allLng.reduce((a, b) => a + b) / allLng.length;
    final poiPart = _pois.isEmpty ? '' : ' · ${_pois.length} işaret';
    final cpPart =
        normalizedCps.isEmpty ? '' : ' · ${normalizedCps.length} CP';
    final recordingDurSec = _computeRecordingDurationSeconds();
    final userDesc = (descFromDialog ?? '').trim();
    final metaDesc = 'GPS izi · ${_lengthLabel()}$cpPart$poiPart';
    final finalDesc = userDesc.isEmpty
        ? metaDesc
        : (userDesc.contains('GPS izi ·') ? userDesc : '$userDesc · $metaDesc');

    final activeEventRoom =
        isExtending ? null : ActiveEventSession.instance.current;

    if (activeEventRoom != null) {
      setState(() => _isSaving = true);
      try {
        var myName = (FirebaseAuth.instance.currentUser?.displayName ?? '')
            .trim();
        try {
          final prof = await UserRepository().watchProfile().first;
          if ((prof?.displayName ?? '').trim().isNotEmpty) {
            myName = prof!.displayName.trim();
          }
        } catch (_) {}
        if (myName.isEmpty) myName = 'Katılımcı';

        final draftId = 'edraft_${activeEventRoom.roomId}_$uid';
        final draft = EventDraftDoc(
          id: draftId,
          eventRoomId: activeEventRoom.roomId,
          eventId: activeEventRoom.linkedEventId ?? activeEventRoom.roomId,
          ownerUid: uid,
          ownerName: myName,
          leaderUid: activeEventRoom.leaderUid,
          cityId: activeEventRoom.cityId,
          title: name,
          description: finalDesc,
          encodedPolyline: encoded,
          routePois: List<RoutePoi>.from(_pois),
          checkpoints: normalizedCps,
          recordingDurationSeconds: recordingDurSec,
          difficulty: selectedDifficulty,
          recommendedTire: selectedTire,
          requiresWinch: reqWinch,
          requiresLowRange: reqLowRange,
          recordedVehicleName: selectedVehicleLabel,
          status: 'pending_moderation',
          visibility: 'public',
          groupId: '',
        );

        await ActiveEventSession.instance.enqueueLocalDraft(uid, draft);
        await RecordingDraftStore.clearDraft(uid);

        var syncedEventNow = false;
        var creditGranted = false;
        try {
          creditGranted = await EventRoomService()
              .syncSingleDraftAndGrantCredit(draft)
              .timeout(const Duration(seconds: 4));
          syncedEventNow = true;
        } catch (_) {
          unawaited(EventRoomService().syncPendingEventDraftsSilently());
        }

        if (!mounted) return;
        setState(() => _savedAndClosing = true);
        _snack(
          syncedEventNow
              ? (creditGranted
                  ? 'Etkinlik taslağı havuza gönderildi (+10 Offroad Kredisi kazandınız)!'
                  : 'Etkinlik taslağı güncellendi ve lider ekranına iletildi.')
              : 'Etkinlik taslağı çevrimdışı kaydedildi; internet bağlantısında havuza gidip +10 Offroad Kredisi kazandıracak.',
        );
        Navigator.of(context).pop();
        return;
      } catch (e) {
        _snack('Etkinlik taslağı kaydedilemedi: $e', err: true);
        return;
      } finally {
        if (mounted) setState(() => _isSaving = false);
      }
    }

    final bundle = CourseBundle(
      catalogCourseId: id,
      name: name,
      description: finalDesc,
      encodedPolyline: encoded,
      centerLat: cLat,
      centerLng: cLng,
      defaultZoom: 14,
      routePois: _pois.isEmpty ? null : List<RoutePoi>.from(_pois),
      checkpoints: normalizedCps.isEmpty ? null : normalizedCps,
      recordingDurationSeconds: recordingDurSec,
      syncedToCloud: false,
      visibility: selectedVisibility,
      difficulty: selectedDifficulty,
      recommendedTire: selectedTire,
      requiresWinch: reqWinch,
      requiresLowRange: reqLowRange,
      recordedVehicleName: selectedVehicleLabel,
    );

    setState(() => _isSaving = true);
    try {
      await CourseLocalStore.writeBundle(uid, bundle);
      await RecordingDraftStore.clearDraft(uid);

      var syncedNow = false;
      String? syncNote;
      try {
        await RouteSyncService().syncRecordedBundle(
          bundle,
          timeout: const Duration(milliseconds: 2500),
        );
        syncedNow = true;
      } on StateError catch (e) {
        syncNote = e.message;
      } catch (_) {
        unawaited(RouteSyncService().syncPendingRoutesSilently());
      }

      if (syncedNow) {
        try {
          if (isExtending && overwriteExisting) {
            await UserCourseRepository()
                .updateMyCourseMetadataByCatalogCourseId(
                  catalogCourseId: id,
                  name: bundle.name,
                  description: bundle.description,
                )
                .timeout(const Duration(milliseconds: 1800));
          } else {
            await UserCourseRepository()
                .addRecordedRouteToMyCourses(bundle.copyWith(syncedToCloud: true))
                .timeout(const Duration(milliseconds: 1800));
          }
        } on CourseAlreadyInMyListException {
          // Normal.
        } on MyCourseLimitReachedException catch (e) {
          syncNote = e.messageTr;
        } catch (_) {}
      }

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final nav = Navigator.of(context);
      setState(() {
        _isSaving = false;
        _savedAndClosing = true;
      });

      final String statusText;
      if (syncedNow && syncNote == null) {
        statusText = '“$name” kaydedildi ve bulutla eşitlendi.';
      } else if (syncNote != null) {
        statusText = '“$name” cihaza kaydedildi ($syncNote).';
      } else {
        statusText =
            '“$name” cihaza kaydedildi; internet bağlantısında otomatik senkronlanacak.';
      }

      messenger.showSnackBar(
        SnackBar(
          content: Text(statusText),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: syncedNow && syncNote == null ? 4 : 6),
          action: SnackBarAction(
            label: 'Haritada aç',
            textColor: Colors.white,
            onPressed: () {
              nav.push(
                MaterialPageRoute<void>(
                  builder: (_) => CourseRouteMapScreen(
                    title: name,
                    catalogCourseId: id,
                  ),
                ),
              );
            },
          ),
        ),
      );
      nav.pop(bundle);
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        _snack('Kayıt başarısız: $e', err: true);
      }
    }
  }

  Widget _quickPinStrip() {
    const items = <(String, String, IconData)>[
      ('mud', 'Çamur', Icons.water_drop_outlined),
      ('fallen_tree', 'Ağaç/Engel', Icons.park_outlined),
      ('quick_risk', 'Tehlike', Icons.warning_amber_rounded),
      ('rocky', 'Taşlık', Icons.terrain_outlined),
      ('junction', 'Kavşak', Icons.fork_right_rounded),
      ('camp_water', 'Kamp/Su', Icons.cabin_outlined),
    ];

    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length + 2,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          if (i == 0) {
            return ActionChip(
              backgroundColor: Colors.cyan.shade800,
              side: BorderSide.none,
              avatar: const Icon(
                Icons.verified_rounded,
                size: 16,
                color: Colors.white,
              ),
              label: const Text(
                'CP Doğrula',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: _isSaving ? null : _stampVerifiedCheckpointHere,
            );
          }
          if (i == items.length + 1) {
            return ActionChip(
              backgroundColor: AppColors.card,
              side: const BorderSide(color: AppColors.border),
              avatar: const Icon(
                Icons.edit_location_alt_outlined,
                size: 16,
                color: AppColors.primary,
              ),
              label: const Text(
                'Notlu işaret',
                style: TextStyle(color: AppColors.onDark, fontSize: 12),
              ),
              onPressed: _isSaving ? null : _addDetailedPoiHere,
            );
          }
          final item = items[i - 1];
          return ActionChip(
            backgroundColor: const Color(0xFFC67B2E).withValues(alpha: 0.92),
            side: BorderSide.none,
            avatar: Icon(item.$3, size: 16, color: Colors.white),
            label: Text(
              item.$2,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed:
                _isSaving ? null : () => _dropQuickPoi(item.$1, item.$2),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _stopClockTicker();
    unawaited(ScreenWakeService.setKeepOn(false));
    unawaited(_posSub?.cancel());
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError != null && kIsWeb) {
      return Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: const Text('Rota oluştur'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '$_loadError',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.label),
            ),
          ),
        ),
      );
    }

    final saveEnabled = !_isSaving && _canSave && !_recording;
    final isExtending =
        _extendingCourseId != null && _extendingCourseId!.isNotEmpty;
    final activeEventRoom =
        isExtending ? null : ActiveEventSession.instance.current;

    return PopScope(
      canPop: !_hasUnsavedWork && !_isSaving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || _isSaving) return;
        final nav = Navigator.of(context);
        final uid = FirebaseAuth.instance.currentUser?.uid;
        final discard = await _confirmDiscardExit();
        if (discard == true && mounted) {
          await _pauseRecording();
          if (uid != null) {
            await RecordingDraftStore.clearDraft(uid);
          }
          if (!mounted) return;
          setState(() => _savedAndClosing = true);
          nav.pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          backgroundColor: activeEventRoom != null
              ? Colors.deepOrange.shade800
              : AppColors.primary,
          foregroundColor: Colors.white,
          title: Text(
            isExtending
                ? 'Rotaya devam et'
                : (activeEventRoom != null
                    ? 'Etkinlik Kaydı · ${activeEventRoom.title}'
                    : 'Rota oluştur'),
          ),
          actions: [
            IconButton(
              tooltip: 'Kurtarma / SOS Konumu',
              onPressed: () => showSosLocationSheet(context),
              icon: const Icon(Icons.sos_rounded),
            ),
            MapTypeSelectorButton(
              current: _mapType,
              onChanged: (t) => setState(() => _mapType = t),
            ),
            IconButton(
              tooltip: _keepScreenOn ? 'Ekran hep açık' : 'Ekran kilidi normal',
              onPressed: _toggleKeepScreenOn,
              icon: Icon(
                _keepScreenOn
                    ? Icons.wb_sunny_rounded
                    : Icons.nightlight_outlined,
              ),
            ),
            IconButton(
              tooltip: _followUser ? 'Takip açık' : 'Takip kapalı',
              onPressed: _recording
                  ? () => setState(() => _followUser = !_followUser)
                  : null,
              icon: Icon(_followUser ? Icons.gps_fixed : Icons.gps_not_fixed),
            ),
            TextButton(
              onPressed: saveEnabled ? _saveRoute : null,
              child: _isSaving
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Kaydediliyor…',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  : Text(
                      'Kaydet',
                      style: TextStyle(
                        color: saveEnabled ? Colors.white : Colors.white54,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            GoogleMap(
              mapType: _mapType,
              initialCameraPosition: CameraPosition(
                target: _cameraTarget,
                zoom: _zoom,
              ),
              myLocationEnabled: _myLocationOk,
              myLocationButtonEnabled: false,
              mapToolbarEnabled: false,
              markers: _markers,
              polylines: _polylines,
              onLongPress: (pos) => unawaited(_openPoiEditor(pos)),
              onMapCreated: (c) {
                _mapController = c;
                if (_trackPoints.length >= 2) {
                  _fitAll();
                } else if (_myLocationOk) {
                  c.animateCamera(
                    CameraUpdate.newLatLngZoom(_cameraTarget, _zoom),
                  );
                }
              },
            ),
            Positioned(
              left: 12,
              right: 12,
              top: 12,
              child: Material(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(12),
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _recording
                                ? Icons.fiber_manual_record
                                : (_isPaused
                                    ? Icons.pause_circle_filled_rounded
                                    : Icons.route),
                            color: _recording
                                ? Colors.redAccent
                                : (_isPaused
                                    ? Colors.amberAccent
                                    : AppColors.primary),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _recording
                                  ? 'Kayıt sürüyor — her 250m’de otomatik checkpoint mühürlenir.'
                                  : (_isPaused
                                      ? 'Hazır (${_checkpoints.isNotEmpty ? _checkpoints.last.codeLabel : "CP-1"}) — Devam et veya CP yönet.'
                                      : 'Kayıt hazır — Başlat ile GPS izini toplayın.'),
                              style: const TextStyle(
                                color: AppColors.onDark,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          Text(
                            'Mesafe: ${_lengthLabel()} · CP: ${_checkpoints.length}',
                            style: const TextStyle(
                              color: AppColors.onDark,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Süre: ${_elapsedLabel()} · İşaret: ${_pois.length}',
                            style: const TextStyle(
                              color: AppColors.label,
                              fontSize: 13,
                            ),
                          ),
                          if (_recording || _altitudeM != null)
                            Text(
                              '${_speedKmh.toStringAsFixed(0)} km/s · ${_altitudeM ?? "—"} m',
                              style: const TextStyle(
                                color: AppColors.label,
                                fontSize: 12.5,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_permission == LocationPermission.denied ||
                _permission == LocationPermission.deniedForever)
              Positioned(
                left: 12,
                right: 12,
                bottom: 220,
                child: Material(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _permission == LocationPermission.deniedForever
                          ? 'Konum izni kalıcı kapalı; GPS kaydı çalışmaz.'
                          : 'Konum izni yok; ayarlardan izin verin.',
                      style: const TextStyle(
                        color: AppColors.label,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 12,
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_recording || _isPaused) ...[
                      _quickPinStrip(),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _isSaving
                                ? null
                                : (_recording
                                    ? _pauseRecording
                                    : (_myLocationOk
                                        ? () => _startOrResumeRecording()
                                        : null)),
                            icon: Icon(
                              _recording ? Icons.pause_rounded : Icons.play_arrow,
                            ),
                            label: Text(
                              _recording
                                  ? 'Duraklat'
                                  : (_isPaused
                                      ? 'Devam et'
                                      : (activeEventRoom != null
                                          ? 'Etkinlik Kaydını Başlat'
                                          : 'Kaydı başlat')),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: _recording
                                  ? Colors.amber.shade800
                                  : (activeEventRoom != null
                                      ? Colors.deepOrange.shade700
                                      : AppColors.primary),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          onPressed: !_isSaving &&
                                  (_trackPoints.length >= 2 || _pois.isNotEmpty)
                              ? _fitAll
                              : null,
                          icon: const Icon(Icons.fit_screen),
                          tooltip: 'Görünüme sığdır',
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: !_isSaving && _trackPoints.isNotEmpty
                                ? _openCheckpointManagerSheet
                                : null,
                            icon: const Icon(Icons.flag_circle_outlined, size: 19),
                            label: Text(
                              'Checkpoint (${_checkpoints.length})',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: !_isSaving &&
                                    (_trackPoints.isNotEmpty || _pois.isNotEmpty)
                                ? _confirmReset
                                : null,
                            icon: const Icon(Icons.delete_outline, size: 20),
                            label: const Text('Temizle'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
