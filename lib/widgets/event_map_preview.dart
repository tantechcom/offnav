import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../theme/app_theme.dart';

/// Kart veya detayda buluşma noktası — dokunma üst widget’a bırakılır (scroll/kaydırma kapalı).
class EventMapPreview extends StatelessWidget {
  const EventMapPreview({
    super.key,
    required this.latitude,
    required this.longitude,
    this.height = 110,
    this.zoom = 14.2,
  });

  final double latitude;
  final double longitude;
  final double height;
  final double zoom;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return SizedBox(
        height: height,
        child: const Center(
          child: Text('Harita önizlemesi mobilde', style: TextStyle(fontSize: 12)),
        ),
      );
    }
    final target = LatLng(latitude, longitude);
    final invalid = latitude == 0 && longitude == 0;
    if (invalid) {
      return Container(
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.chipIdle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: const Text(
          'Konum işaretlenmemiş',
          style: TextStyle(color: AppColors.label, fontSize: 13),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: GoogleMap(
          key: ValueKey<Object>('evt_map_$latitude$longitude'),
          initialCameraPosition: CameraPosition(target: target, zoom: zoom),
          markers: {
            Marker(
              markerId: const MarkerId('meet'),
              position: target,
            ),
          },
          scrollGesturesEnabled: false,
          zoomGesturesEnabled: false,
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          myLocationButtonEnabled: false,
        ),
      ),
    );
  }
}
