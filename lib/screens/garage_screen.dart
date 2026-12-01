import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/user_repository.dart';
import '../data/vehicle_repository.dart';
import '../models/membership_plan.dart';
import '../models/user_profile.dart';
import '../models/vehicle.dart';
import '../theme/app_theme.dart';
import '../widgets/city_profile_hint_banner.dart';
import 'profile_edit_screen.dart';
import 'vehicle_detail_screen.dart';
import 'vehicle_form_screen.dart';

class GarageScreen extends StatelessWidget {
  const GarageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vehiclesRepo = VehicleRepository();
    final userRepo = UserRepository();

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Garajım'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.account_circle_outlined),
            onSelected: (v) async {
              if (v == 'profile' && context.mounted) {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ProfileEditScreen(),
                  ),
                );
              }
              if (v == 'logout') {
                await FirebaseAuth.instance.signOut();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'profile',
                child: Text('Profilim'),
              ),
              PopupMenuItem(
                value: 'logout',
                child: Text('Çıkış yap'),
              ),
            ],
          ),
        ],
      ),
      body: StreamBuilder(
        stream: userRepo.watchProfile(),
        builder: (context, userSnap) {
          return StreamBuilder<List<Vehicle>>(
            stream: vehiclesRepo.watchMyVehicles(),
            builder: (context, vehSnap) {
              final p = userSnap.data;
              final list = vehSnap.data ?? const <Vehicle>[];
              final waiting = userSnap.connectionState == ConnectionState.waiting ||
                  vehSnap.connectionState == ConnectionState.waiting;

              if (waiting && !vehSnap.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                );
              }
              if (vehSnap.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Liste yüklenemedi: ${vehSnap.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.label),
                    ),
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CityProfileHintBanner(profile: p),
                  if (p != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.displayName.isNotEmpty
                                ? 'Merhaba, ${p.displayName}'
                                : 'Garajın',
                            style: const TextStyle(
                              color: AppColors.onDark,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _garageUsageLine(p, list.length),
                            style: TextStyle(
                              color: AppColors.label.withValues(alpha: 0.95),
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(child: _vehicleList(context, list)),
                ],
              );
            },
          );
        },
      ),
      floatingActionButton: StreamBuilder(
        stream: userRepo.watchProfile(),
        builder: (context, userSnap) {
          return StreamBuilder<List<Vehicle>>(
            stream: vehiclesRepo.watchMyVehicles(),
            builder: (context, vehSnap) {
              final p = userSnap.data;
              final list = vehSnap.data ?? const <Vehicle>[];
              final atLimit = _atGarageLimit(p, list.length);

              return FloatingActionButton.extended(
                onPressed: () {
                  if (atLimit) {
                    final plan = p?.plan;
                    final msg = plan == null
                        ? 'Garaj kotası doldu.'
                        : '${plan.displayNameTr} planın doldu. '
                            'Üst paket ve ödeme akışı yakında eklenecek; '
                            'şimdilik yönetici ataması veya hesabın planını '
                            'Firebase üzerinden güncellemek gerekebilir.';
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(msg),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const VehicleFormScreen(),
                    ),
                  );
                },
                backgroundColor:
                    atLimit ? AppColors.border : AppColors.primary,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add),
                label: Text(atLimit ? 'Kota doldu' : 'Araç ekle'),
              );
            },
          );
        },
      ),
    );
  }

  static Widget _vehicleList(BuildContext context, List<Vehicle> list) {
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.garage_outlined,
                size: 64,
                color: AppColors.label.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 16),
              const Text(
                'Henüz garajında araç yok.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.onDark,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Aşağıdaki düğmeyle ilk aracını ekle.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.label.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      itemCount: list.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, i) {
        final v = list[i];
        return Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => VehicleDetailScreen(vehicle: v),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.directions_car,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          v.name.isNotEmpty ? v.name : 'Adsız araç',
                          style: const TextStyle(
                            color: AppColors.onDark,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _vehicleSubtitle(v),
                          style: const TextStyle(
                            color: AppColors.label,
                            fontSize: 13,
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
        );
      },
    );
  }

  static bool _atGarageLimit(UserProfile? p, int count) {
    if (p == null) return false;
    final max = p.plan.maxGarageVehicles;
    if (max == null) return false;
    return count >= max;
  }

  static String _garageUsageLine(UserProfile p, int count) {
    final max = p.plan.maxGarageVehicles;
    final label = p.plan.displayNameTr;
    if (max == null) {
      return 'Plan: $label · Araç sayısı: $count (sınırsız)';
    }
    return 'Plan: $label · Garaj: $count / $max';
  }

  static String _vehicleSubtitle(Vehicle v) {
    final parts = <String>[
      _tireTypeLabel(v.tireType),
      _tireSizeSummary(v),
      _winchLabel(v.winch),
    ].where((e) => e.isNotEmpty).join(' · ');
    return parts;
  }

  static String _tireSizeSummary(Vehicle v) {
    if (vehicleTypeIsAtvOrUtv(v.vehicleType)) {
      final f =
          v.tireSizeFront.isNotEmpty ? v.tireSizeFront : v.tireSize;
      final r = v.tireSizeRear;
      if (f.isEmpty && r.isEmpty) return '';
      if (r.isEmpty) return f;
      if (f.isEmpty) return r;
      if (f == r) return f;
      return 'Ön $f · Arka $r';
    }
    return v.tireSize;
  }

  static String _tireTypeLabel(String k) {
    switch (k) {
      case 'at':
        return 'A/T';
      case 'mt':
        return 'M/T';
      case 'extreme':
        return 'Extreme';
      case 'cavus':
        return 'Çavuş';
      case 'asphalt':
        return 'Asfalt';
      case 'atv_snow':
        return 'Kar';
      case 'atv_mud':
        return 'Çamur';
      case 'atv_summer':
        return 'Yazlık';
      default:
        return '';
    }
  }

  static String _winchLabel(String k) {
    switch (k) {
      case 'none':
        return 'Vinç yok';
      case 'front':
        return 'Vinç ön';
      case 'rear':
        return 'Vinç arka';
      case 'both':
        return 'Vinç ön+arka';
      default:
        return '';
    }
  }
}
