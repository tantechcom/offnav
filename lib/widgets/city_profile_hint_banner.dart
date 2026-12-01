import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../screens/profile_edit_screen.dart';
import '../theme/app_theme.dart';

/// Etkinliklerin şehir filtrelemesi için profilde `cityId` gerekir; eksikse yönlendirme.
class CityProfileHintBanner extends StatelessWidget {
  const CityProfileHintBanner({super.key, required this.profile});

  final UserProfile? profile;

  bool get _needsCity {
    final p = profile;
    if (p == null) return false;
    final c = p.cityId?.trim();
    return c == null || c.isEmpty;
  }

  @override
  Widget build(BuildContext context) {
    if (!_needsCity) return const SizedBox.shrink();
    return Material(
      color: AppColors.chipIdle,
      elevation: 0,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const ProfileEditScreen(),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.location_city_outlined,
                color: AppColors.primary.withValues(alpha: 0.95),
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'İl seçimi gerekli',
                      style: TextStyle(
                        color: AppColors.onDark,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Yaklaşan etkinlikleri görmek ve (Profesyonel) düzenlemek için '
                      'profilinizde kayıtlı ili seçin.',
                      style: TextStyle(
                        color: AppColors.label.withValues(alpha: 0.95),
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ProfileEditScreen(),
                    ),
                  );
                },
                child: const Text('Profil'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
