import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../theme/app_theme.dart';

/// Buluşma noktasını haritadan seçtirir (on-road toplanma).
class MeetPointPickScreen extends StatefulWidget {
  const MeetPointPickScreen({
    super.key,
    this.initial,
  });

  final LatLng? initial;

  @override
  State<MeetPointPickScreen> createState() => _MeetPointPickScreenState();
}

class _MeetPointPickScreenState extends State<MeetPointPickScreen> {
  static const _fallback = LatLng(39, 35);
  late LatLng _marker;
  GoogleMapController? _controller;

  @override
  void initState() {
    super.initState();
    _marker = widget.initial ?? _fallback;
    _primeGps();
  }

  Future<void> _primeGps() async {
    if (widget.initial != null) return;
    try {
      final ok = await Geolocator.isLocationServiceEnabled();
      if (!ok) return;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      if (p == LocationPermission.denied ||
          p == LocationPermission.deniedForever) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      final ll = LatLng(pos.latitude, pos.longitude);
      setState(() => _marker = ll);
      _controller?.animateCamera(CameraUpdate.newLatLngZoom(ll, 14.5));
    } catch (_) {}
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Buluşma noktası'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_marker),
            child: const Text(
              'Tamam',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'Parkur girişi değil; genelde yakıt / markete yakın yol üstü buluşma '
              'noktası seçin. Haritaya dokunarak işaretleyin.',
              style: TextStyle(color: AppColors.label, fontSize: 13, height: 1.4),
            ),
          ),
          Expanded(
            child: GoogleMap(
              initialCameraPosition: CameraPosition(target: _marker, zoom: 14.5),
              markers: {
                Marker(
                  markerId: const MarkerId('meet_pick'),
                  position: _marker,
                ),
              },
              onTap: (ll) => setState(() => _marker = ll),
              onMapCreated: (c) => _controller = c,
              mapToolbarEnabled: false,
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
            ),
          ),
        ],
      ),
    );
  }
}
