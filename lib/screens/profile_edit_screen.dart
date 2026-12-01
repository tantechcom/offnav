import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/turkey_provinces.dart';
import '../data/user_repository.dart';
import '../models/membership_plan.dart';
import '../models/user_profile.dart';
import '../services/ads_service.dart';
import '../theme/app_theme.dart';
import 'admin/admin_hub_screen.dart';

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _busy = false;
  String? _cityId;
  String? _syncedUid;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw StateError('Oturum yok');

      final name = _nameCtrl.text.trim();
      final phone = _phoneCtrl.text.trim();

      await user.updateDisplayName(name);
      await UserRepository().saveProfile(
        displayName: name,
        email: user.email ?? '',
        phone: phone.isEmpty ? null : phone,
        cityId: _cityId,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil güncellendi.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Profil güncellenemedi: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Profilim'),
      ),
      body: StreamBuilder(
        stream: UserRepository().watchProfile(),
        builder: (context, snap) {
          final profile = snap.data;
          if (profile != null && profile.uid != _syncedUid) {
            _syncedUid = profile.uid;
            _nameCtrl.text = profile.displayName;
            _phoneCtrl.text = profile.phone ?? '';
            _cityId = profile.cityId;
          }

          final missingCity = profile != null &&
              (profile.cityId == null || profile.cityId!.trim().isEmpty);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (profile != null) _RewardsCard(profile: profile),
                  if (profile != null) const SizedBox(height: 20),
                  if (missingCity) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Etkinlikler — il kaydı',
                            style: TextStyle(
                              color: AppColors.onDark,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Yaklaşan etkinlik listesi ve yeni etkinlik yayını, '
                            'yalnızca profilinizde seçtiğiniz ile sınırlıdır. '
                            'Aşağıdan ilinizi seçip kaydedin.',
                            style: TextStyle(
                              color: AppColors.label,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Text(
                    user?.email ?? '',
                    style: const TextStyle(color: AppColors.label),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _nameCtrl,
                    style: const TextStyle(color: AppColors.onDark),
                    decoration: const InputDecoration(labelText: 'Ad Soyad'),
                    validator: (v) {
                      if (v == null || v.trim().length < 2) {
                        return 'Ad soyad en az 2 karakter olmalı';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey<String>(
                      'city_${user?.uid ?? ''}_${_cityId ?? 'x'}',
                    ),
                    initialValue: _cityId,
                    decoration: const InputDecoration(
                      labelText: 'İl',
                      hintText: 'Etkinlik listesi bu ile filtrelenir',
                    ),
                    dropdownColor: AppColors.card,
                    style: const TextStyle(color: AppColors.onDark),
                    items: TurkeyProvinces.all
                        .map(
                          (p) => DropdownMenuItem<String>(
                            value: p.$1,
                            child: Text('${p.$1} — ${p.$2}'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _cityId = v),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'İl seçin';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _phoneCtrl,
                    style: const TextStyle(color: AppColors.onDark),
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Telefon (isteğe bağlı)',
                      hintText: '05xx xxx xx xx',
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (user?.uid == AdminHubScreen.masterUid) ...[
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AdminHubScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.admin_panel_settings_outlined),
                      label: const Text('Admin paneli'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Kaydet',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RewardsCard extends StatefulWidget {
  const _RewardsCard({required this.profile});

  final UserProfile profile;

  @override
  State<_RewardsCard> createState() => _RewardsCardState();
}

class _RewardsCardState extends State<_RewardsCard> {
  bool _busy = false;

  void _snack(String msg, {bool err = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: err ? Colors.red.shade800 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final isAmateur = p.plan == MembershipPlan.amateur;
    final canRedeem = isAmateur &&
        p.rewardPoints >= 100 &&
        !p.hasActiveRewardBonus &&
        !_busy;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.chipIdle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ödül Merkezi',
            style: TextStyle(
              color: AppColors.onDark,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Puan: ${p.rewardPoints} · 100 puan = 24 saat için +1 indirme hakkı',
            style: const TextStyle(color: AppColors.label, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            'Offroad Kredisi: ${p.offroadCredits} (Grup etkinlik kayıtlarından kazanılır)',
            style: const TextStyle(
              color: Colors.amberAccent,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (p.hasActiveRewardBonus)
            Text(
              'Aktif bonus var: ${p.rewardBonusUntil}',
              style: const TextStyle(color: AppColors.primary, fontSize: 12),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: (!isAmateur || _busy)
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        await AdsService.instance.showRewarded(
                          onUserEarnedReward: () async {
                            try {
                              await UserRepository().addRewardPoints(5);
                              if (mounted) {
                                _snack('Ödüllü reklam tamamlandı: +5 puan');
                              }
                            } catch (e) {
                              if (mounted) _snack('$e', err: true);
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                          onFailed: () {
                            if (mounted) {
                              _snack('Ödüllü reklam şu an yüklenemedi.', err: true);
                              setState(() => _busy = false);
                            }
                          },
                        );
                      },
                icon: const Icon(Icons.ondemand_video_outlined),
                label: const Text('Reklam izle (+5)'),
              ),
              OutlinedButton(
                onPressed: canRedeem
                    ? () async {
                        setState(() => _busy = true);
                        try {
                          await UserRepository().redeemRewardBonus();
                          _snack('100 puan harcandı. 24 saatlik +1 indirme açıldı.');
                        } catch (e) {
                          _snack('$e', err: true);
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      }
                    : null,
                child: const Text('100 puan harca'),
              ),
            ],
          ),
          if (!isAmateur)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Ödüllü puan akışı şu an yalnızca Amatör planda aktif.',
                style: TextStyle(color: AppColors.label, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}
