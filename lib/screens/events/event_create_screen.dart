import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../data/events_repository.dart';
import '../../data/user_repository.dart';
import '../../models/membership_plan.dart';
import '../../models/user_profile.dart';
import '../../theme/app_theme.dart';
import '../profile_edit_screen.dart';
import 'meet_point_pick_screen.dart';

class EventCreateScreen extends StatefulWidget {
  const EventCreateScreen({super.key, this.editEventId});

  /// Doluysa mevcut etkinlik düzenlenir ([EventsRepository.updateEvent]).
  final String? editEventId;

  @override
  State<EventCreateScreen> createState() => _EventCreateScreenState();
}

class _EventCreateScreenState extends State<EventCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _locCtrl = TextEditingController();
  final _eventsRepo = EventsRepository();
  final _userRepo = UserRepository();
  DateTime _startAt = DateTime.now().add(const Duration(hours: 1));
  bool _busy = false;
  LatLng? _meet;
  bool _amenitiesShopping = false;
  bool _amenitiesFuel = false;
  bool _editFormReady = true;
  Object? _editLoadError;

  bool get _isEdit => widget.editEventId != null;

  @override
  void initState() {
    super.initState();
    final id = widget.editEventId;
    if (id != null) {
      _editFormReady = false;
      _loadForEdit(id);
    }
  }

  Future<void> _loadForEdit(String id) async {
    final e = await _eventsRepo.getEvent(id);
    if (!mounted) return;
    if (e == null) {
      setState(() {
        _editLoadError = 'Etkinlik bulunamadı';
        _editFormReady = true;
      });
      return;
    }
    setState(() {
      _titleCtrl.text = e.title;
      _descCtrl.text = e.description;
      _locCtrl.text = (e.locationName ?? '').trim();
      _startAt = e.startAt;
      _amenitiesShopping = e.amenitiesShopping;
      _amenitiesFuel = e.amenitiesFuel;
      if (e.hasValidMeetPoint) {
        _meet = LatLng(e.meetLat!, e.meetLng!);
      }
      _editFormReady = true;
      _editLoadError = null;
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _locCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _startAt,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startAt),
    );
    if (t == null || !mounted) return;
    setState(() {
      _startAt = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    });
  }

  Future<void> _openMeetPick() async {
    final r = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute<LatLng>(
        builder: (_) => MeetPointPickScreen(initial: _meet),
      ),
    );
    if (r != null && mounted) setState(() => _meet = r);
  }

  Future<void> _submit(UserProfile? profile) async {
    if (profile?.plan.canCreatePublicEvents != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Etkinlik oluşturmak için Profesyonel plan gerekir.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final cid = profile?.cityId?.trim();
    if (cid == null || cid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Önce profilden il seçin.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_meet == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Haritadan buluşma noktası işaretleyin.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final m = _meet!;
      if (_isEdit) {
        final eid = widget.editEventId!;
        await _eventsRepo.updateEvent(
          eventId: eid,
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          startAt: _startAt,
          meetLat: m.latitude,
          meetLng: m.longitude,
          amenitiesShopping: _amenitiesShopping,
          amenitiesFuel: _amenitiesFuel,
          locationName: _locCtrl.text.trim().isEmpty ? null : _locCtrl.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Etkinlik güncellendi.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pop(eid);
      } else {
        final id = await _eventsRepo.createEvent(
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          startAt: _startAt,
          cityId: cid,
          meetLat: m.latitude,
          meetLng: m.longitude,
          amenitiesShopping: _amenitiesShopping,
          amenitiesFuel: _amenitiesFuel,
          locationName: _locCtrl.text.trim().isEmpty ? null : _locCtrl.text.trim(),
          organizerName: profile?.displayName,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Etkinlik oluşturuldu.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pop(id);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red.shade800,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _fmtStart() {
    final d = _startAt;
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(_isEdit ? 'Etkinlik düzenle' : 'Etkinlik oluştur'),
      ),
      body: StreamBuilder<UserProfile?>(
        stream: _userRepo.watchProfile(),
        builder: (context, snap) {
          if (!_editFormReady) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }
          if (_editLoadError != null) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                '$_editLoadError',
                style: const TextStyle(color: AppColors.label, height: 1.45),
              ),
            );
          }
          final profile = snap.data;
          if (profile != null && profile.plan.canCreatePublicEvents != true) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Bu özellik yalnızca Profesyonel plandaki hesaplar içindir.',
                style: TextStyle(color: AppColors.label, height: 1.45),
              ),
            );
          }

          final noCity = profile != null &&
              (profile.cityId == null || profile.cityId!.trim().isEmpty);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (noCity) ...[
                    Container(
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
                            'İl gerekli',
                            style: TextStyle(
                              color: AppColors.onDark,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Etkinlik, profilinizdeki il ile yayınlanır ve yalnızca aynı ilden görülür.',
                            style: TextStyle(
                              color: AppColors.label.withValues(alpha: 0.95),
                              height: 1.4,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const ProfileEditScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.edit_location_alt_outlined),
                            label: const Text('Profilde il seç'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  TextFormField(
                    controller: _titleCtrl,
                    style: const TextStyle(color: AppColors.onDark),
                    decoration: const InputDecoration(
                      labelText: 'Başlık',
                      labelStyle: TextStyle(color: AppColors.label),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().length < 3) {
                        return 'En az 3 karakter';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _descCtrl,
                    style: const TextStyle(color: AppColors.onDark),
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Açıklama',
                      labelStyle: TextStyle(color: AppColors.label),
                      alignLabelWithHint: true,
                    ),
                    validator: (v) {
                      if (v == null || v.trim().length < 8) {
                        return 'En az 8 karakter';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _locCtrl,
                    style: const TextStyle(color: AppColors.onDark),
                    decoration: const InputDecoration(
                      labelText: 'Yer tarifi (yol üstü buluşma)',
                      hintText: 'Örn: D350 çıkışı, shell istasyonu karşısı',
                      labelStyle: TextStyle(color: AppColors.label),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Parkur girişi değil; katılımcının yolda bulabileceği kısa tarif.',
                    style: TextStyle(
                      color: AppColors.label.withValues(alpha: 0.85),
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Buluşma noktası (harita)',
                      style: TextStyle(color: AppColors.label, fontSize: 13),
                    ),
                    subtitle: Text(
                      _meet == null
                          ? 'Haritaya dokunarak işaretleyin'
                          : '${_meet!.latitude.toStringAsFixed(5)}, ${_meet!.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(
                        color: AppColors.onDark,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: _openMeetPick,
                      child: const Text('Seç'),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Yakında alışveriş imkânı',
                      style: TextStyle(color: AppColors.onDark),
                    ),
                    subtitle: const Text(
                      'Market / dinlenme tesisi vb.',
                      style: TextStyle(color: AppColors.label, fontSize: 12),
                    ),
                    value: _amenitiesShopping,
                    onChanged: (v) => setState(() => _amenitiesShopping = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Yakında akaryakıt',
                      style: TextStyle(color: AppColors.onDark),
                    ),
                    value: _amenitiesFuel,
                    onChanged: (v) => setState(() => _amenitiesFuel = v),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Başlangıç zamanı',
                      style: TextStyle(color: AppColors.label, fontSize: 13),
                    ),
                    subtitle: Text(
                      _fmtStart(),
                      style: const TextStyle(
                        color: AppColors.onDark,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: _pickDateTime,
                      child: const Text('Seç'),
                    ),
                  ),
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: (noCity || _busy) ? null : () => _submit(profile),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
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
                        : Text(
                            _isEdit ? 'Kaydet' : 'Yayınla',
                            style: const TextStyle(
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
