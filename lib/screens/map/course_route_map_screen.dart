import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../data/course_repository.dart';
import '../../data/route_repository.dart';
import '../../models/course_bundle.dart';
import '../../models/route_poi.dart';
import '../../services/course_local_store.dart';
import '../../services/field_location_settings.dart';
import '../../services/screen_wake_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/checkpoint_utils.dart';
import '../../widgets/map_type_selector_button.dart';
import '../../widgets/sos_location_sheet.dart';

/// Yerelde saklanan rota çizgisini Google Harita üzerinde gösterir.
/// Altlık karolar Google politikası gereği çevrimdışı garanti değildir;
/// polyline + GPS ile kokpit takibi hedeflenir.
class CourseRouteMapScreen extends StatefulWidget {
  const CourseRouteMapScreen({
    super.key,
    required this.title,
    required this.catalogCourseId,
    this.directBundle,
  });

  final String title;
  final String catalogCourseId;
  /// Davetli/paylaşılan rotalarda kalıcı disk kopyası bırakmadan doğrudan açmak için.
  final CourseBundle? directBundle;

  @override
  State<CourseRouteMapScreen> createState() => _CourseRouteMapScreenState();
}

class _CourseRouteMapScreenState extends State<CourseRouteMapScreen> {
  static const _turkey = LatLng(39, 35);

  GoogleMapController? _mapController;
  CourseBundle? _bundle;
  List<LatLng> _points = const [];
  List<RoutePoi> _pois = const [];
  Object? _error;
  bool _loading = true;
  bool _myLocationOk = false;

  StreamSubscription<Position>? _posSub;
  LatLng? _me;
  double _speedKmh = 0;
  int? _altitudeM;
  double _lastBearing = 0;

  bool _follow = true;
  bool _headingUp = false;
  bool _reverseRoute = false;
  bool _keepScreenOn = true;
  double? _offRouteMeters;
  int? _nearestIdx;
  MapType _mapType = MapType.terrain;

  @override
  void initState() {
    super.initState();
    unawaited(ScreenWakeService.setKeepOn(true));
    _init();
  }

  Future<void> _init() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      setState(() {
        _loading = false;
        _error = 'Oturum yok';
      });
      return;
    }

    try {
      CourseBundle? b = widget.directBundle ??
          await CourseLocalStore.readBundle(uid, widget.catalogCourseId);
      if (b == null) {
        final routeDoc =
            await RouteRepository().getRouteDoc(widget.catalogCourseId);
        if (routeDoc != null &&
            routeDoc.encodedPolyline != null &&
            routeDoc.encodedPolyline!.trim().isNotEmpty) {
          b = CourseBundle.fromRouteDoc(routeDoc);
          try {
            await CourseLocalStore.writeBundle(uid, b);
          } catch (_) {}
        } else {
          b = await CourseRepository().fetchCourseBundle(widget.catalogCourseId);
        }
      }
      if (b == null) {
        setState(() {
          _loading = false;
          _error =
              'Yerel paket bulunamadı. Parkuru Keşif’ten indirin veya yeniden indirin.';
        });
        return;
      }

      final bundle = b;

      List<LatLng> pts = const [];
      if (bundle.hasPolyline) {
        final decoded = PolylinePoints.decodePolyline(bundle.encodedPolyline!);
        pts = decoded
            .map((p) => LatLng(p.latitude, p.longitude))
            .toList(growable: false);
      }

      if (!kIsWeb) {
        await _primeMyLocation();
      }

      final pois = bundle.routePois ?? const <RoutePoi>[];

      if (!mounted) return;
      setState(() {
        _bundle = bundle;
        _points = pts;
        _pois = pois;
        _loading = false;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_points.length >= 2) {
          _fitPolylineAndPois(_points, pois);
        } else if (_points.length == 1) {
          if (pois.isNotEmpty) {
            _fitPolylineAndPois(_points, pois);
          } else {
            _mapController?.animateCamera(
              CameraUpdate.newLatLngZoom(_points.first, 14),
            );
          }
        } else if (pois.isNotEmpty) {
          _fitPoisOnly(pois);
        } else if (bundle.centerLat != null && bundle.centerLng != null) {
          _mapController?.animateCamera(
            CameraUpdate.newLatLngZoom(
              LatLng(bundle.centerLat!, bundle.centerLng!),
              bundle.defaultZoom ?? 13,
            ),
          );
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  Future<void> _primeMyLocation() async {
    try {
      final ok = await Geolocator.isLocationServiceEnabled();
      if (!ok) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      if (mounted) setState(() => _myLocationOk = true);

      _posSub?.cancel();
      _posSub = Geolocator.getPositionStream(
        locationSettings: FieldLocationSettings.navigation(),
      ).listen((pos) {
        final me = LatLng(pos.latitude, pos.longitude);
        final nearest = _calcNearestToRoute(me);
        final rawSpeedKmh = pos.speed > 0 ? pos.speed * 3.6 : 0.0;
        if (pos.heading >= 0 && pos.speed > 0.6) {
          _lastBearing = pos.heading;
        }
        if (!mounted) return;
        setState(() {
          _me = me;
          _speedKmh = rawSpeedKmh < 1.0 ? 0 : rawSpeedKmh;
          _altitudeM = pos.altitude.round();
          _offRouteMeters = nearest?.$1;
          _nearestIdx = nearest?.$2;
        });
        if (_follow) {
          if (_headingUp) {
            _mapController?.animateCamera(
              CameraUpdate.newCameraPosition(
                CameraPosition(
                  target: me,
                  zoom: 16.4,
                  bearing: _lastBearing,
                  tilt: 38,
                ),
              ),
            );
          } else {
            _mapController?.animateCamera(CameraUpdate.newLatLng(me));
          }
        }
      });
    } catch (_) {}
  }

  void _toggleHeadingUp() {
    final next = !_headingUp;
    setState(() {
      _headingUp = next;
      if (next) _follow = true;
    });
    final target = _me;
    if (target == null) return;
    if (next) {
      _mapController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: target,
            zoom: 16.4,
            bearing: _lastBearing,
            tilt: 38,
          ),
        ),
      );
    } else {
      _mapController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: target,
            zoom: 15.0,
            bearing: 0,
            tilt: 0,
          ),
        ),
      );
    }
  }

  void _toggleKeepScreenOn() {
    final next = !_keepScreenOn;
    setState(() => _keepScreenOn = next);
    unawaited(ScreenWakeService.setKeepOn(next));
  }

  (double, int)? _calcNearestToRoute(LatLng me) {
    if (_points.length < 2) return null;
    var bestM = double.infinity;
    var bestI = 0;
    for (var i = 0; i < _points.length; i++) {
      final p = _points[i];
      final m = Geolocator.distanceBetween(
        me.latitude,
        me.longitude,
        p.latitude,
        p.longitude,
      );
      if (m < bestM) {
        bestM = m;
        bestI = i;
      }
    }
    return (bestM, bestI);
  }

  double _remainingDistanceKm(int currentIdx) {
    if (_points.length < 2) return 0;
    final idx = currentIdx.clamp(0, _points.length - 1);
    var m = 0.0;
    if (!_reverseRoute) {
      for (var i = idx; i < _points.length - 1; i++) {
        m += Geolocator.distanceBetween(
          _points[i].latitude,
          _points[i].longitude,
          _points[i + 1].latitude,
          _points[i + 1].longitude,
        );
      }
    } else {
      for (var i = idx; i > 0; i--) {
        m += Geolocator.distanceBetween(
          _points[i].latitude,
          _points[i].longitude,
          _points[i - 1].latitude,
          _points[i - 1].longitude,
        );
      }
    }
    return m / 1000.0;
  }

  List<(RoutePoi, double)> _nearestPois(LatLng me) {
    if (_pois.isEmpty) return const [];
    final out = <(RoutePoi, double)>[];
    for (final p in _pois) {
      final m = Geolocator.distanceBetween(
        me.latitude,
        me.longitude,
        p.latitude,
        p.longitude,
      );
      out.add((p, m));
    }
    out.sort((a, b) => a.$2.compareTo(b.$2));
    return out.take(3).toList(growable: false);
  }

  void _fitPoisOnly(List<RoutePoi> pois) {
    if (pois.isEmpty) return;
    final pts =
        pois.map((e) => LatLng(e.latitude, e.longitude)).toList(growable: false);
    _fitLatLngList(pts);
  }

  void _fitPolylineAndPois(List<LatLng> track, List<RoutePoi> pois) {
    final pts = [...track];
    for (final p in pois) {
      pts.add(LatLng(p.latitude, p.longitude));
    }
    _fitLatLngList(pts);
  }

  void _fitLatLngList(List<LatLng> pts) {
    if (pts.isEmpty) return;
    double minLat = pts.first.latitude,
        maxLat = pts.first.latitude,
        minLng = pts.first.longitude,
        maxLng = pts.first.longitude;
    for (final p in pts) {
      minLat = min(minLat, p.latitude);
      maxLat = max(maxLat, p.latitude);
      minLng = min(minLng, p.longitude);
      maxLng = max(maxLng, p.longitude);
    }
    if ((maxLat - minLat).abs() < 1e-4) {
      maxLat += 0.008;
      minLat -= 0.008;
    }
    if ((maxLng - minLng).abs() < 1e-4) {
      maxLng += 0.008;
      minLng -= 0.008;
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

  Set<Marker> _allMarkers() {
    final out = <Marker>{
      for (var i = 0; i < _pois.length; i++)
        Marker(
          markerId: MarkerId('poi_show_$i'),
          position: LatLng(_pois[i].latitude, _pois[i].longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
          infoWindow: InfoWindow(
            title: _pois[i].categoryLabelTr,
            snippet: _pois[i].note.isEmpty ? null : _pois[i].note,
          ),
        ),
    };
    if (_points.length >= 2) {
      final startPt = _reverseRoute ? _points.last : _points.first;
      final endPt = _reverseRoute ? _points.first : _points.last;
      out.add(
        Marker(
          markerId: const MarkerId('route_start'),
          position: startPt,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
          infoWindow: InfoWindow(
            title: _reverseRoute ? 'Başlangıç (Dönüş)' : 'Başlangıç',
          ),
        ),
      );
      out.add(
        Marker(
          markerId: const MarkerId('route_target'),
          position: endPt,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: InfoWindow(
            title: _reverseRoute ? 'Hedef (Başlangıç Noktası)' : 'Bitiş Hedefi',
          ),
        ),
      );
    }
    return out;
  }

  @override
  void dispose() {
    unawaited(ScreenWakeService.setKeepOn(false));
    unawaited(_posSub?.cancel());
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: Text(widget.title),
        ),
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: Text(widget.title),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '$_error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.label),
            ),
          ),
        ),
      );
    }

    final b = _bundle!;
    final initial = b.centerLat != null && b.centerLng != null
        ? LatLng(b.centerLat!, b.centerLng!)
        : (_points.isNotEmpty ? _points.first : _turkey);
    final zoom = b.defaultZoom ?? (_points.isEmpty ? 6.0 : 13.0);

    final segments = CheckpointUtils.splitIntoSegments(_points, b.checkpoints);
    final polyline = <Polyline>{
      for (var i = 0; i < segments.length; i++)
        Polyline(
          polylineId: PolylineId('course_route_$i'),
          points: segments[i],
          color: _reverseRoute
              ? Colors.amberAccent.shade400
              : const Color(0xFF5C42E1),
          width: 5,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
    };

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'Kurtarma / SOS Konumu',
            onPressed: () => showSosLocationSheet(context),
            icon: const Icon(Icons.sos_rounded),
          ),
          if (_points.length >= 2)
            IconButton(
              tooltip: _reverseRoute
                  ? 'Dönüş yönü aktif (Normal yöne geç)'
                  : 'Rotayı ters yönde takip et',
              onPressed: () => setState(() => _reverseRoute = !_reverseRoute),
              icon: Icon(
                Icons.swap_horiz_rounded,
                color: _reverseRoute ? Colors.amberAccent : Colors.white,
              ),
            ),
          if (_myLocationOk)
            IconButton(
              tooltip: _headingUp
                  ? 'Yön yukarı aktif (Kuzey yukarıya geç)'
                  : 'Yön yukarı (Kokpit modu)',
              onPressed: _toggleHeadingUp,
              icon: Icon(
                _headingUp ? Icons.navigation_rounded : Icons.explore_outlined,
                color: _headingUp ? Colors.lightGreenAccent : Colors.white,
              ),
            ),
          MapTypeSelectorButton(
            current: _mapType,
            onChanged: (t) => setState(() => _mapType = t),
          ),
          if (_myLocationOk)
            IconButton(
              tooltip: _follow ? 'Takip açık' : 'Takip kapalı',
              onPressed: () => setState(() => _follow = !_follow),
              icon: Icon(_follow ? Icons.gps_fixed : Icons.gps_not_fixed),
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
            tooltip: 'Rotayı sığdır',
            onPressed: () => _fitPolylineAndPois(_points, _pois),
            icon: const Icon(Icons.fullscreen),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          GoogleMap(
            mapType: _mapType,
            initialCameraPosition: CameraPosition(
              target: initial,
              zoom: zoom,
            ),
            myLocationEnabled: _myLocationOk,
            myLocationButtonEnabled: _myLocationOk,
            compassEnabled: true,
            mapToolbarEnabled: false,
            markers: _allMarkers(),
            polylines: polyline,
            onMapCreated: (c) {
              _mapController = c;
              if (_points.length >= 2) {
                _fitPolylineAndPois(_points, _pois);
              } else if (_points.isNotEmpty && _pois.isNotEmpty) {
                _fitPolylineAndPois(_points, _pois);
              } else if (_pois.isNotEmpty) {
                _fitPoisOnly(_pois);
              }
            },
          ),
          if (_myLocationOk && _me != null)
            Positioned(
              left: 12,
              right: 12,
              top: 12,
              child: _navHud(_me!),
            ),
          if (_points.length < 2 && _pois.isEmpty)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Material(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    b.hasPolyline
                        ? 'Rota çözülemedi veya tek nokta.'
                        : 'Bu parkur için katalogda `encodedPolyline` yok. '
                            'Firestore’da rota eklendikten sonra yeniden indirin.',
                    style: const TextStyle(
                      color: AppColors.label,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _navHud(LatLng me) {
    final offM = _offRouteMeters;
    final idx = _nearestIdx ?? 0;
    final total = _points.isEmpty ? 1 : _points.length;
    final forwardProgress =
        total <= 1 ? 0.0 : (idx / (total - 1)).clamp(0.0, 1.0);
    final progress = _reverseRoute ? (1.0 - forwardProgress) : forwardProgress;
    final remainingKm = _remainingDistanceKm(idx);
    final offRoute = offM != null && offM > 80;
    final nearestPois = _nearestPois(me);

    return Material(
      color:
          offRoute ? Colors.red.shade900.withValues(alpha: 0.88) : AppColors.card,
      borderRadius: BorderRadius.circular(12),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  offRoute
                      ? Icons.warning_amber_rounded
                      : (_headingUp
                          ? Icons.navigation_rounded
                          : Icons.route_outlined),
                  color: offRoute ? Colors.white : AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    offRoute
                        ? 'Rotadan saptın (${offM.toStringAsFixed(0)} m)'
                        : '${_reverseRoute ? "Dönüş takibi" : "Takip açık"} · %${(progress * 100).toStringAsFixed(0)}',
                    style: TextStyle(
                      color: offRoute ? Colors.white : AppColors.onDark,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'Kalan: ${remainingKm.toStringAsFixed(2)} km',
                  style: TextStyle(
                    color: offRoute ? Colors.white : AppColors.label,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                backgroundColor: AppColors.border,
                valueColor: AlwaysStoppedAnimation(
                  _reverseRoute ? Colors.amberAccent : AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _hudStatChip(
                  icon: Icons.speed_rounded,
                  text: '${_speedKmh.toStringAsFixed(0)} km/s',
                  offRoute: offRoute,
                ),
                const SizedBox(width: 8),
                _hudStatChip(
                  icon: Icons.landscape_outlined,
                  text: _altitudeM != null ? '$_altitudeM m rakım' : 'Rakım —',
                  offRoute: offRoute,
                ),
                if (_headingUp) ...[
                  const SizedBox(width: 8),
                  _hudStatChip(
                    icon: Icons.explore,
                    text: 'Yön yukarı',
                    offRoute: offRoute,
                  ),
                ],
              ],
            ),
            if (nearestPois.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'Yakındaki işaretler',
                style: TextStyle(
                  color: AppColors.label,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 4),
              ...nearestPois.map((t) {
                final p = t.$1;
                final m = t.$2;
                final dist = m < 1000
                    ? '${m.toStringAsFixed(0)} m'
                    : '${(m / 1000).toStringAsFixed(2)} km';
                final noteSuffix =
                    p.note.trim().isEmpty ? '' : ' (${p.note.trim()})';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '• ${p.categoryLabelTr} · $dist$noteSuffix',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: offRoute ? Colors.white : AppColors.onDark,
                      fontSize: 12.5,
                    ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _hudStatChip({
    required IconData icon,
    required String text,
    required bool offRoute,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: offRoute
            ? Colors.black.withValues(alpha: 0.25)
            : AppColors.chipIdle,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: offRoute ? Colors.white : AppColors.primary,
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: offRoute ? Colors.white : AppColors.onDark,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
