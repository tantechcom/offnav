import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/events_repository.dart';
import '../../data/route_repository.dart';
import '../../models/course_bundle.dart';
import '../../models/event_attendee.dart';
import '../../models/public_event.dart';
import '../../models/route_poi.dart';
import '../../services/course_local_store.dart';
import '../../services/route_sync_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/course_route_metrics.dart';
import '../../widgets/event_map_preview.dart';
import '../map/course_explore_detail_screen.dart';
import 'event_create_screen.dart';
import 'event_room_lobby_screen.dart';

class EventDetailScreen extends StatelessWidget {
  const EventDetailScreen({super.key, required this.eventId});

  final String eventId;

  static String _fmt(DateTime d) {
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  static String _joinDisplayName(User? user) {
    final n = user?.displayName?.trim();
    if (n != null && n.isNotEmpty) return n;
    final e = user?.email?.trim();
    if (e != null && e.isNotEmpty) return e;
    return 'Katılımcı';
  }

  Future<void> _openLinkedRoute(BuildContext context, PublicEvent e) async {
    final rid = e.linkedRouteId;
    if (rid == null || rid.isEmpty) return;
    try {
      final doc = await RouteRepository().getRouteDoc(rid);
      if (doc == null) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bağlı rota bulunamadı veya erişim süresi doldu.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      final bundle = CourseBundle.fromRouteDoc(doc, allowReshare: false);
      final km = polylineLengthKmFromEncoded(bundle.encodedPolyline);
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CourseExploreDetailScreen(
            courseId: bundle.catalogCourseId,
            title: bundle.name,
            suitableVehicles: 'Etkinlik rotası · ${doc.ownerName}',
            distanceKm: km > 0 ? km : 0,
            durationLabel: formatRecordingDurationLabel(
              effectiveRecordingSecondsForDisplay(bundle),
            ),
            encodedPolyline: bundle.encodedPolyline ?? '',
            usedCount: 0,
            driverName: doc.ownerName,
            routeDescription: bundle.description,
            routePois: bundle.routePois ?? const <RoutePoi>[],
            directSharedBundle: bundle,
            visibility: bundle.visibility,
          ),
        ),
      );
    } catch (err) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$err'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade800,
        ),
      );
    }
  }

  Future<void> _manageGuestInviteSheet(
    BuildContext context,
    EventsRepository repo,
    PublicEvent e,
  ) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final localRoutes = await CourseLocalStore.listRecordedRoutes(uid);
    if (!context.mounted) return;

    CourseBundle? pickedBundle;
    if (e.linkedRouteId != null) {
      for (final b in localRoutes) {
        if (b.catalogCourseId == e.linkedRouteId) {
          pickedBundle = b;
          break;
        }
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        var busy = false;
        return StatefulBuilder(
          builder: (context, setModal) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Bölge Dışı Ekip Davet Kodu',
                      style: TextStyle(
                        color: AppColors.onDark,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Farklı ilden davet ettiğiniz ekip bu 6 haneli kodu girdiğinde '
                      'il değiştirmeden etkinliği görür; rota bağlarsanız rotaya da 72 saatlik '
                      'uygulama içi erişim kazanır (dışarıya GPX çıkmaz).',
                      style: TextStyle(
                        color: AppColors.label,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    if (localRoutes.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String?>(
                        initialValue: pickedBundle?.catalogCourseId,
                        dropdownColor: AppColors.card,
                        style: const TextStyle(color: AppColors.onDark),
                        decoration: const InputDecoration(
                          labelText: 'Etkinliğe rota bağla (opsiyonel)',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Rota bağlama'),
                          ),
                          ...localRoutes.map(
                            (b) => DropdownMenuItem<String?>(
                              value: b.catalogCourseId,
                              child: Text(b.name),
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          setModal(() {
                            pickedBundle = localRoutes
                                .where((b) => b.catalogCourseId == val)
                                .firstOrNull;
                          });
                        },
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              setModal(() => busy = true);
                              try {
                                if (pickedBundle != null) {
                                  await RouteSyncService()
                                      .syncRecordedBundle(pickedBundle!);
                                }
                                final code = await repo.ensureGuestInviteCode(
                                  event: e,
                                  linkedRouteId: pickedBundle?.catalogCourseId,
                                  linkedRouteName: pickedBundle?.name,
                                );
                                await Clipboard.setData(
                                  ClipboardData(
                                    text: 'OffNav Etkinlik Daveti — "${e.title}"\n'
                                        'Davet Kodu: $code\n'
                                        'OffNav > Etkinlikler > "Davet Kodu" alanına girerek katılabilirsin.',
                                  ),
                                );
                                if (ctx.mounted) {
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Davet kodu ($code) oluşturuldu ve kopyalandı.',
                                      ),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              } catch (err) {
                                if (ctx.mounted) {
                                  setModal(() => busy = false);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('$err'),
                                      backgroundColor: Colors.red.shade800,
                                    ),
                                  );
                                }
                              }
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.copy_outlined),
                      label: Text(
                        e.guestInviteCode != null
                            ? 'Güncelle & Kodu Kopyala (${e.guestInviteCode})'
                            : '6 Haneli Davet Kodu Üret & Kopyala',
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = EventsRepository();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final authUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Etkinlik'),
      ),
      body: StreamBuilder<PublicEvent?>(
        stream: repo.watchEvent(eventId),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '${snap.error}',
                  style: const TextStyle(color: AppColors.label),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final e = snap.data;
          if (snap.connectionState == ConnectionState.waiting && e == null) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }
          if (e == null) {
            return const Center(
              child: Text(
                'Etkinlik bulunamadı, kaldırıldı veya erişim yetkiniz yok.',
                style: TextStyle(color: AppColors.label),
                textAlign: TextAlign.center,
              ),
            );
          }
          final isOrganizer = uid == e.organizerUid;
          final cancelled = e.isCancelled;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              if (cancelled) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade900.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.orange.shade700.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.event_busy, color: Colors.orange.shade200),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Bu etkinlik iptal edildi. Katılım kapalı.',
                          style: TextStyle(
                            color: Colors.orange.shade100,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                e.title,
                style: const TextStyle(
                  color: AppColors.onDark,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              _row(Icons.schedule, _fmt(e.startAt)),
              if (e.locationName != null)
                _row(Icons.place_outlined, e.locationName!),
              _row(Icons.person_outline, 'Organizatör: ${e.organizerName}'),
              if (e.linkedRouteId != null && e.linkedRouteId!.isNotEmpty) ...[
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  onPressed: () => _openLinkedRoute(context, e),
                  icon: const Icon(Icons.route_rounded),
                  label: Text(
                    'Etkinlik Parkurunu Aç: ${e.linkedRouteName ?? 'Rota'}',
                  ),
                ),
              ],
              if (!cancelled) ...[
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EventRoomLobbyScreen(
                          initialRoomId: e.eventRoomId,
                          linkedEventId: e.id,
                          suggestedTitle: e.title,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.groups_rounded),
                  label: Text(
                    e.eventRoomId != null
                        ? 'Grup Etkinlik Kayıt Lobisine Gir'
                        : 'Grup Etkinlik Kayıt Odası Aç / Katıl',
                  ),
                ),
              ],
              if (isOrganizer && !cancelled) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _manageGuestInviteSheet(context, repo, e),
                  icon: const Icon(Icons.confirmation_number_outlined),
                  label: Text(
                    e.guestInviteCode != null
                        ? 'Bölge Dışı Davet Kodu: ${e.guestInviteCode}'
                        : 'Bölge Dışı Ekip Davet Kodu Üret',
                  ),
                ),
              ],
              if (e.hasValidMeetPoint) ...[
                const SizedBox(height: 16),
                const Text(
                  'Buluşma noktası',
                  style: TextStyle(
                    color: AppColors.onDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                EventMapPreview(
                  key: ValueKey<String>('detail_map_$eventId'),
                  latitude: e.meetLat!,
                  longitude: e.meetLng!,
                  height: 200,
                  zoom: 14.5,
                ),
              ],
              const SizedBox(height: 16),
              const Text(
                'İmkanlar',
                style: TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              _row(
                Icons.shopping_bag_outlined,
                e.amenitiesShopping
                    ? 'Yakında alışveriş / market benzeri imkân var.'
                    : 'Alışveriş tarafı organizatör tarafından işaretlenmedi veya yok.',
              ),
              _row(
                Icons.local_gas_station_outlined,
                e.amenitiesFuel
                    ? 'Yakında akaryakıt istasyonu var.'
                    : 'Akaryakıt tarafı organizatör tarafından işaretlenmedi veya yok.',
              ),
              const SizedBox(height: 16),
              const Text(
                'Açıklama',
                style: TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                e.description.isEmpty ? '—' : e.description,
                style: TextStyle(
                  color: AppColors.label.withValues(alpha: 0.95),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              StreamBuilder<int>(
                stream: repo.watchAttendeeCount(eventId),
                builder: (context, cSnap) {
                  final n = cSnap.data ?? 0;
                  return Text(
                    'Katılımcı sayısı: $n',
                    style: const TextStyle(
                      color: AppColors.onDark,
                      fontWeight: FontWeight.w600,
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              const Text(
                'Katılımcılar',
                style: TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              StreamBuilder<List<EventAttendee>>(
                stream: repo.watchAttendees(eventId),
                builder: (context, aSnap) {
                  if (aSnap.connectionState == ConnectionState.waiting &&
                      !aSnap.hasData) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    );
                  }
                  final list = aSnap.data ?? const <EventAttendee>[];
                  if (list.isEmpty) {
                    return Text(
                      'Henüz kayıtlı katılımcı yok.',
                      style: TextStyle(
                        color: AppColors.label.withValues(alpha: 0.9),
                        fontSize: 14,
                      ),
                    );
                  }
                  return Column(
                    children: list
                        .map(
                          (a) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.person,
                                  size: 18,
                                  color: AppColors.label,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    a.displayName,
                                    style: const TextStyle(
                                      color: AppColors.onDark,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
              const SizedBox(height: 16),
              StreamBuilder<bool>(
                stream: repo.watchAmAttending(eventId),
                builder: (context, aSnap) {
                  final going = aSnap.data ?? false;
                  if (cancelled) {
                    return const SizedBox.shrink();
                  }
                  return Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            try {
                              if (going) {
                                await repo.leaveEvent(eventId);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Katılım iptal edildi.'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              } else {
                                await repo.joinEvent(
                                  eventId,
                                  displayName: _joinDisplayName(authUser),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Katılım kaydedildi.'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              }
                            } catch (err) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('$err'),
                                    behavior: SnackBarBehavior.floating,
                                    backgroundColor: Colors.red.shade800,
                                  ),
                                );
                              }
                            }
                          },
                          icon: Icon(
                            going ? Icons.exit_to_app : Icons.how_to_reg,
                          ),
                          label: Text(going ? 'Katılımdan çekil' : 'Katıl'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (isOrganizer) ...[
                const SizedBox(height: 12),
                if (!cancelled)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => EventCreateScreen(editEventId: eventId),
                        ),
                      );
                    },
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Düzenle'),
                  ),
                if (!cancelled) const SizedBox(height: 8),
                if (!cancelled)
                  OutlinedButton.icon(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: AppColors.card,
                          title: const Text(
                            'Etkinliği iptal et',
                            style: TextStyle(color: AppColors.onDark),
                          ),
                          content: const Text(
                            'Etkinlik listede görünür kalır ancak iptal olarak işaretlenir; '
                            'yeni katılım kapanır.',
                            style: TextStyle(color: AppColors.label),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Vazgeç'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.orange.shade800,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text('İptal et'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true && context.mounted) {
                        try {
                          await repo.cancelEvent(eventId);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Etkinlik iptal edildi.'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        } catch (err) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('$err'),
                                backgroundColor: Colors.red.shade800,
                              ),
                            );
                          }
                        }
                      }
                    },
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Etkinliği iptal et'),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: AppColors.card,
                        title: const Text(
                          'Etkinliği sil',
                          style: TextStyle(color: AppColors.onDark),
                        ),
                        content: const Text(
                          'Bu etkinlik ve tüm katılımcı kayıtları kalıcı olarak silinecek.',
                          style: TextStyle(color: AppColors.label),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Vazgeç'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.red.shade800,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Sil'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true && context.mounted) {
                      try {
                        await repo.deleteEvent(eventId);
                        if (context.mounted) Navigator.of(context).pop();
                      } catch (err) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('$err'),
                              backgroundColor: Colors.red.shade800,
                            ),
                          );
                        }
                      }
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Etkinliği sil'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  static Widget _row(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.label),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AppColors.onDark, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}
