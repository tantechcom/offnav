import 'package:flutter/material.dart';

import '../data/vehicle_repository.dart';
import '../models/vehicle.dart';
import '../theme/app_theme.dart';
import '../utils/garage_route_compatibility.dart';

/// Rota detay ekranında garajdaki araçlarla rotanın zemin/donanım gereksinimlerini karşılaştıran analiz kartı.
class GarageCompatibilityCard extends StatelessWidget {
  const GarageCompatibilityCard({
    super.key,
    required this.spec,
  });

  final RouteEquipmentSpec spec;

  Color _accentFor(CompatibilityLevel level) {
    switch (level) {
      case CompatibilityLevel.compatible:
        return const Color(0xFF2E7D32);
      case CompatibilityLevel.caution:
        return const Color(0xFFEF6C00);
      case CompatibilityLevel.insufficient:
        return const Color(0xFFC62828);
      case CompatibilityLevel.noVehicle:
        return AppColors.label;
    }
  }

  IconData _iconFor(CompatibilityLevel level) {
    switch (level) {
      case CompatibilityLevel.compatible:
        return Icons.verified_rounded;
      case CompatibilityLevel.caution:
        return Icons.warning_amber_rounded;
      case CompatibilityLevel.insufficient:
        return Icons.gpp_maybe_rounded;
      case CompatibilityLevel.noVehicle:
        return Icons.directions_car_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Vehicle>>(
      stream: VehicleRepository().watchMyVehicles(),
      builder: (context, snap) {
        final vehicles = snap.data ?? const <Vehicle>[];
        final res = GarageRouteCompatibility.evaluateGarage(spec, vehicles);
        final accent = _accentFor(res.level);

        final tags = <String>[
          'Zorluk: ${spec.effectiveDifficulty}',
          if (spec.effectiveRecommendedTire != null)
            'Lastik: ${RouteEquipmentSpec.tireLabel(spec.effectiveRecommendedTire)}+',
          if (spec.effectiveRequiresLowRange) '4L Ağır Devir',
          if (spec.effectiveRequiresWinch) 'Vinç Önerilir',
          if (spec.recordedVehicleName != null &&
              spec.recordedVehicleName!.trim().isNotEmpty)
            'Kaydeden: ${spec.recordedVehicleName}',
        ];

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: res.level == CompatibilityLevel.noVehicle
                  ? AppColors.border
                  : accent.withValues(alpha: 0.65),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_iconFor(res.level), color: accent, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      res.headline,
                      style: const TextStyle(
                        color: AppColors.onDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: tags
                    .map(
                      (t) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.chipIdle,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          t,
                          style: const TextStyle(
                            color: AppColors.onDark,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              if (res.level == CompatibilityLevel.noVehicle) ...[
                const SizedBox(height: 8),
                const Text(
                  'Garaj sekmesinden aracınızın lastik, 4L ve vinç donanımını eklediğinizde '
                  'her rota için otomatik uygunluk analizi gösterilir.',
                  style: TextStyle(
                    color: AppColors.label,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ] else if (res.warnings.isNotEmpty) ...[
                const SizedBox(height: 10),
                ...res.warnings.map(
                  (w) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline, size: 15, color: accent),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            w,
                            style: const TextStyle(
                              color: AppColors.onDark,
                              fontSize: 12.5,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 8),
                const Text(
                  'Aracınızın lastik ve arazi donanımı bu parkurun gereksinimleriyle tam uyumlu görünüyor.',
                  style: TextStyle(
                    color: AppColors.label,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Keşif akışı kartlarında tek bakışta garaj uyumu rozeti.
class GarageCompatibilityBadge extends StatelessWidget {
  const GarageCompatibilityBadge({
    super.key,
    required this.spec,
    required this.vehicles,
  });

  final RouteEquipmentSpec spec;
  final List<Vehicle> vehicles;

  @override
  Widget build(BuildContext context) {
    if (vehicles.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.chipIdle,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          spec.effectiveDifficulty,
          style: const TextStyle(
            color: AppColors.onDark,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    final res = GarageRouteCompatibility.evaluateGarage(spec, vehicles);
    final (Color bg, Color fg, String text) = switch (res.level) {
      CompatibilityLevel.compatible => (
          const Color(0xFF1B5E20).withValues(alpha: 0.35),
          const Color(0xFFA5D6A7),
          '✓ Garajına Uygun · ${spec.effectiveDifficulty}',
        ),
      CompatibilityLevel.caution => (
          const Color(0xFFE65100).withValues(alpha: 0.32),
          const Color(0xFFFFCC80),
          '⚠ Donanım Kontrol · ${spec.effectiveDifficulty}',
        ),
      CompatibilityLevel.insufficient => (
          const Color(0xFFB71C1C).withValues(alpha: 0.32),
          const Color(0xFFEF9A9A),
          '✕ Yüksek Risk · ${spec.effectiveDifficulty}',
        ),
      CompatibilityLevel.noVehicle => (
          AppColors.chipIdle,
          AppColors.label,
          spec.effectiveDifficulty,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
