import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/events_repository.dart';
import '../../data/user_repository.dart';
import '../../models/membership_plan.dart';
import '../../models/public_event.dart';
import '../../models/user_profile.dart';
import '../../services/ads_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/event_map_preview.dart';
import '../profile_edit_screen.dart';
import 'event_create_screen.dart';
import 'event_detail_screen.dart';
import 'event_room_lobby_screen.dart';

/// Yaklaşan genel etkinlikler — kullanıcı profilindeki `cityId` + misafir davet kodlarıyla filtrelenir.
class EventsHubScreen extends StatefulWidget {
  const EventsHubScreen({super.key});

  @override
  State<EventsHubScreen> createState() => _EventsHubScreenState();
}

class _EventsHubScreenState extends State<EventsHubScreen> {
  final _eventsRepo = EventsRepository();
  final _userRepo = UserRepository();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AdsService.instance.showInterstitialOncePerSession();
    });
  }

  static String _fmt(DateTime d) {
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _openInviteCodeDialog() async {
    final ctrl = TextEditingController();
    String? errText;
    var busy = false;
    final eventId = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModal) => AlertDialog(
          backgroundColor: AppColors.card,
          title: const Text(
            'Etkinlik Davet Kodu',
            style: TextStyle(
              color: AppColors.onDark,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Farklı bir ildeki etkinliğe davet edildiyseniz organizatörün paylaştığı 6 haneli '
                'kodu girin. Profil ilinizi değiştirmeden etkinliğe ve bağlı rotasına erişirsiniz.',
                style: TextStyle(
                  color: AppColors.label,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                textCapitalization: TextCapitalization.characters,
                maxLength: 8,
                style: const TextStyle(
                  color: AppColors.onDark,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 4,
                ),
                decoration: InputDecoration(
                  hintText: 'Örn: 8N4K2P',
                  hintStyle: const TextStyle(
                    color: AppColors.label,
                    letterSpacing: 1,
                    fontSize: 14,
                  ),
                  counterText: '',
                  errorText: errText,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setModal(() {
                        busy = true;
                        errText = null;
                      });
                      try {
                        final id =
                            await _eventsRepo.redeemEventInviteCode(ctrl.text);
                        if (ctx.mounted) Navigator.pop(ctx, id);
                      } catch (e) {
                        if (ctx.mounted) {
                          setModal(() {
                            busy = false;
                            errText = '$e'.replaceFirst('Bad state: ', '');
                          });
                        }
                      }
                    },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Katıl'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (eventId != null && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EventDetailScreen(eventId: eventId),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Etkinlikler'),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EventRoomLobbyScreen(),
                ),
              );
            },
            style: TextButton.styleFrom(foregroundColor: Colors.amberAccent),
            icon: const Icon(Icons.groups_rounded, size: 18),
            label: const Text(
              'Konvoy Odası',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          TextButton.icon(
            onPressed: _openInviteCodeDialog,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.confirmation_number_outlined, size: 18),
            label: const Text(
              'Davet Kodu',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
      body: StreamBuilder<UserProfile?>(
        stream: _userRepo.watchProfile(),
        builder: (context, profSnap) {
          final profile = profSnap.data;
          final canCreate = profile?.plan.canCreatePublicEvents == true;
          final cityId = profile?.cityId?.trim();
          final hasCity = cityId != null && cityId.isNotEmpty;

          if (!hasCity) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
              children: [
                _InvitedEventsSection(eventsRepo: _eventsRepo),
                Icon(
                  Icons.location_city_outlined,
                  size: 56,
                  color: AppColors.label.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 16),
                const Text(
                  'İl seçin',
                  style: TextStyle(
                    color: AppColors.onDark,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Etkinlik listesi yalnızca kayıtlı olduğunuz ile sınırlandırılır. '
                  'Profilden ilinizi seçerek yaklaşan buluşmaları görebilirsiniz.',
                  style: TextStyle(
                    color: AppColors.label.withValues(alpha: 0.95),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ProfileEditScreen(),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 20,
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Profile git — il seç'),
                ),
              ],
            );
          }

          return StreamBuilder<List<PublicEvent>>(
            stream: _eventsRepo.watchUpcomingForCity(cityId),
            builder: (context, evSnap) {
              if (evSnap.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Liste yüklenemedi: ${evSnap.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.label),
                    ),
                  ),
                );
              }
              final waiting =
                  evSnap.connectionState == ConnectionState.waiting &&
                      !evSnap.hasData;
              if (waiting) {
                return const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                );
              }
              final list = evSnap.data ?? const <PublicEvent>[];
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                children: [
                  _InvitedEventsSection(
                    eventsRepo: _eventsRepo,
                    excludeCityId: cityId,
                  ),
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 18, 8, 24),
                      child: Column(
                        children: [
                          Icon(
                            Icons.event_available_outlined,
                            size: 56,
                            color: AppColors.label.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Bu ilde yaklaşan etkinlik yok',
                            style: TextStyle(
                              color: AppColors.onDark,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            canCreate
                                ? 'Profesyonel planda yeni etkinlik oluşturabilirsiniz.'
                                : 'Yeni etkinlikleri Profesyonel plan organizatörleri ekler.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.label.withValues(alpha: 0.95),
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ...list.map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => EventDetailScreen(eventId: e.id),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  e.title,
                                  style: const TextStyle(
                                    color: AppColors.onDark,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.schedule,
                                      size: 16,
                                      color: AppColors.label,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _fmt(e.startAt),
                                      style: const TextStyle(
                                        color: AppColors.label,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                                if (e.locationName != null) ...[
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.place_outlined,
                                        size: 16,
                                        color: AppColors.label,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          e.locationName!,
                                          style: const TextStyle(
                                            color: AppColors.label,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (e.hasValidMeetPoint) ...[
                                  const SizedBox(height: 10),
                                  EventMapPreview(
                                    key: ValueKey<String>('hub_map_${e.id}'),
                                    latitude: e.meetLat!,
                                    longitude: e.meetLng!,
                                    height: 110,
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Text(
                                  'Organizatör: ${e.organizerName}',
                                  style: const TextStyle(
                                    color: AppColors.onDark,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
      floatingActionButton: StreamBuilder<UserProfile?>(
        stream: _userRepo.watchProfile(),
        builder: (context, snap) {
          final canCreate = snap.data?.plan.canCreatePublicEvents == true;
          if (!canCreate) return const SizedBox.shrink();
          return FloatingActionButton.extended(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EventCreateScreen(),
                ),
              );
            },
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: const Text('Etkinlik oluştur'),
          );
        },
      ),
    );
  }
}

class _InvitedEventsSection extends StatelessWidget {
  const _InvitedEventsSection({
    required this.eventsRepo,
    this.excludeCityId,
  });

  final EventsRepository eventsRepo;
  final String? excludeCityId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: eventsRepo.watchInvitedEventRefs(),
      builder: (context, snap) {
        final refs = (snap.data ?? const <Map<String, dynamic>>[]).where((m) {
          final cid = (m['cityId'] as String?)?.trim() ?? '';
          if (excludeCityId != null && cid == excludeCityId) return false;
          final startTs = m['startAt'];
          if (startTs is Timestamp) {
            final cutoff = DateTime.now().subtract(const Duration(hours: 72));
            if (startTs.toDate().isBefore(cutoff)) return false;
          }
          return true;
        }).toList();

        if (refs.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.shield_outlined, size: 18, color: AppColors.primary),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Davetli Olduğum Bölge Dışı Etkinlikler',
                      style: TextStyle(
                        color: AppColors.onDark,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...refs.map((m) {
                final eid = m['eventId'] as String? ?? '';
                final title = m['title'] as String? ?? 'Davetli Etkinlik';
                final org = m['organizerName'] as String? ?? 'Organizatör';
                final cid = m['cityId'] as String? ?? '';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => EventDetailScreen(eventId: eid),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.groups_2_outlined,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      color: AppColors.onDark,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Plaka $cid · Organizatör: $org',
                                    style: const TextStyle(
                                      color: AppColors.label,
                                      fontSize: 12,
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
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
