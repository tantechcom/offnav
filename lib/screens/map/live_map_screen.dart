import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../theme/app_theme.dart';
import '../../widgets/map_type_selector_button.dart';
import '../../widgets/sos_location_sheet.dart';

/// GPS ile konum gösteren canlı Google Haritalar ekranı.
class LiveMapScreen extends StatefulWidget {
  const LiveMapScreen({super.key});

  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen> {
  static const _turkey = LatLng(39, 35);

  GoogleMapController? _controller;
  LatLng _initialTarget = _turkey;
  double _zoom = 5.5;
  bool _myLocationOk = false;
  LocationPermission? _permission;
  Object? _loadError;
  MapType _mapType = MapType.terrain;

  @override
  void initState() {
    super.initState();
    _primeLocation();
  }

  Future<void> _primeLocation() async {
    if (kIsWeb) {
      setState(() {
        _loadError = 'Web üzerinde harita anahtarı (index.html / dart-define) '
            'ayrıca yapılandırılır; şimdilik mobil hedefleniyor.';
      });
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
      setState(() {
        _initialTarget = LatLng(p.latitude, p.longitude);
        _zoom = 14;
        _myLocationOk = true;
      });
      await _controller?.animateCamera(
        CameraUpdate.newLatLngZoom(_initialTarget, _zoom),
      );
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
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
          title: const Text('Harita'),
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

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Canlı harita'),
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
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          GoogleMap(
            mapType: _mapType,
            initialCameraPosition: CameraPosition(
              target: _initialTarget,
              zoom: _zoom,
            ),
            myLocationEnabled: _myLocationOk,
            myLocationButtonEnabled: _myLocationOk,
            mapToolbarEnabled: false,
            onMapCreated: (c) {
              _controller = c;
              if (_myLocationOk) {
                c.animateCamera(
                  CameraUpdate.newLatLngZoom(_initialTarget, _zoom),
                );
              }
            },
          ),
          if (_permission == LocationPermission.denied)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: _noticeCard(
                'Konum kapalı veya izin verilmedi. Sadece genel görünüm '
                'gösteriliyor; ayarlardan konuma izin verebilirsiniz.',
              ),
            ),
          if (_permission == LocationPermission.deniedForever)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: _noticeCard(
                'Konum izni kalıcı olarak reddedildi. Ayarlardan uygulama '
                'için konuma izin vermeniz gerekir.',
              ),
            ),
        ],
      ),
    );
  }

  Widget _noticeCard(String text) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          text,
          style: const TextStyle(color: AppColors.label, fontSize: 13),
        ),
      ),
    );
  }
}
