import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../theme/app_theme.dart';

/// Saplanma, arıza veya ekip buluşmasında internet olmasa bile SMS/telsiz/WhatsApp
/// için anlık koordinat, rakım ve harita bağlantısı üreten kurtarma kartı.
Future<void> showSosLocationSheet(BuildContext context) async {
  Position? pos;
  Object? err;
  try {
    pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
      ),
    ).timeout(const Duration(seconds: 6));
  } catch (e) {
    try {
      pos = await Geolocator.getLastKnownPosition();
    } catch (_) {}
    if (pos == null) err = e;
  }

  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) {
      if (pos == null) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Kurtarma / Anlık Konum',
                  style: TextStyle(
                    color: AppColors.onDark,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'GPS konumu alınamadı: ${err ?? "Konum servisini kontrol edin."}',
                  style: const TextStyle(color: AppColors.label),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Kapat'),
                ),
              ],
            ),
          ),
        );
      }

      final lat = pos.latitude.toStringAsFixed(6);
      final lng = pos.longitude.toStringAsFixed(6);
      final alt = pos.altitude.round();
      final acc = pos.accuracy.round();
      final mapsUrl = 'https://maps.google.com/?q=$lat,$lng';
      final rescueMessage = 'OffNav Saha Konumu\n'
          'Koordinat: $lat, $lng\n'
          'Rakım: $alt m (±$acc m)\n'
          'Harita: $mapsUrl';

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.shade900.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.sos_rounded,
                      color: Colors.redAccent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kurtarma / Koordinat Kartı',
                          style: TextStyle(
                            color: AppColors.onDark,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'SMS, WhatsApp veya telsiz anonsu için hazır konum',
                          style: TextStyle(
                            color: AppColors.label,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.chipIdle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: SelectableText(
                  'Enlem / Boylam: $lat, $lng\n'
                  'Rakım: $alt m · Hassasiyet: ±$acc m\n'
                  '$mapsUrl',
                  style: const TextStyle(
                    color: AppColors.onDark,
                    fontSize: 13.5,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: '$lat, $lng'),
                        );
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Ham koordinat kopyalandı.'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.pin_drop_outlined, size: 18),
                      label: const Text('Sadece koordinat'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: rescueMessage),
                        );
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Kurtarma metni kopyalandı; SMS veya mesaja yapıştırabilirsiniz.',
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Kurtarma metni'),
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
}
