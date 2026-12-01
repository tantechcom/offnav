import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../theme/app_theme.dart';

/// Arazide patika, sırt ve uydu detaylarını görmek için tek dokunuşluk katman seçici.
class MapTypeSelectorButton extends StatelessWidget {
  const MapTypeSelectorButton({
    super.key,
    required this.current,
    required this.onChanged,
  });

  final MapType current;
  final ValueChanged<MapType> onChanged;

  static String labelTr(MapType type) => switch (type) {
        MapType.hybrid => 'Uydu',
        MapType.terrain => 'Arazi',
        _ => 'Standart',
      };

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<MapType>(
      tooltip: 'Harita katmanı (${labelTr(current)})',
      icon: const Icon(Icons.layers_outlined),
      color: AppColors.card,
      onSelected: onChanged,
      itemBuilder: (context) => [
        _item(
          type: MapType.normal,
          icon: Icons.map_outlined,
          title: 'Standart harita',
          subtitle: 'Yol ve yerleşim görünümü',
        ),
        _item(
          type: MapType.terrain,
          icon: Icons.terrain_outlined,
          title: 'Arazi (Topografik)',
          subtitle: 'Eşyükselti ve kabartma detayları',
        ),
        _item(
          type: MapType.hybrid,
          icon: Icons.satellite_alt_outlined,
          title: 'Uydu + Etiketler',
          subtitle: 'Orman içi patika ve zemin görünümü',
        ),
      ],
    );
  }

  PopupMenuItem<MapType> _item({
    required MapType type,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = current == type;
    return PopupMenuItem<MapType>(
      value: type,
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: selected ? AppColors.primary : AppColors.label,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.onDark,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.label,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          if (selected)
            const Icon(Icons.check_rounded, size: 18, color: AppColors.primary),
        ],
      ),
    );
  }
}
