import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/event_room.dart';
import '../../services/active_event_session.dart';
import '../../services/event_room_service.dart';
import '../../theme/app_theme.dart';
import '../map/route_create_screen.dart';
import 'leader_merge_map_screen.dart';

/// Grup Etkinlik Kayıt Odası & 6 Haneli Konvoy Lobisi (`event_future_plan.md` Bölüm 2).
class EventRoomLobbyScreen extends StatefulWidget {
  const EventRoomLobbyScreen({
    super.key,
    this.initialRoomId,
    this.linkedEventId,
    this.suggestedTitle,
  });

  final String? initialRoomId;
  final String? linkedEventId;
  final String? suggestedTitle;

  @override
  State<EventRoomLobbyScreen> createState() => _EventRoomLobbyScreenState();
}

class _EventRoomLobbyScreenState extends State<EventRoomLobbyScreen> {
  final _service = EventRoomService();
  late final TextEditingController _titleCtrl;
  final _codeCtrl = TextEditingController();
  String? _roomId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(
      text: widget.suggestedTitle ?? 'Hafta Sonu Konvoyu',
    );
    _roomId = widget.initialRoomId ?? ActiveEventSession.instance.current?.roomId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool err = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: err ? Colors.red.shade800 : null,
      ),
    );
  }

  Future<void> _createRoom() async {
    setState(() => _busy = true);
    try {
      final room = await _service.createRoom(
        title: _titleCtrl.text,
        linkedEventId: widget.linkedEventId,
      );
      if (!mounted) return;
      setState(() => _roomId = room.id);
      _snack('Konvoy odası açıldı! Kod: ${room.joinCode}');
    } catch (e) {
      _snack('$e'.replaceFirst('Bad state: ', ''), err: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinRoom() async {
    setState(() => _busy = true);
    try {
      final room = await _service.joinRoomByCode(_codeCtrl.text);
      if (!mounted) return;
      setState(() => _roomId = room.id);
      _snack('"${room.title}" konvoy odasına katıldınız!');
    } catch (e) {
      _snack('$e'.replaceFirst('Bad state: ', ''), err: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leaveLocalSession() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await ActiveEventSession.instance.clearActiveRoom(uid);
    }
    if (!mounted) return;
    setState(() => _roomId = null);
    _snack('Aktif konvoy oturumundan çıkıldı; bireysel kayıt moduna dönüldü.');
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Grup Etkinlik Kayıt Odası'),
      ),
      body: _roomId == null
          ? ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.groups_rounded, color: AppColors.primary),
                          SizedBox(width: 8),
                          Text(
                            '6 Haneli Kod ile Konvoya Katıl',
                            style: TextStyle(
                              color: AppColors.onDark,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Buluşma noktasında konvoy liderinden aldığınız 6 haneli kodu girin. '
                        'Arazide çevrimdışı kaydettiğiniz iz ve işaretler dönüşte otomatik '
                        'havuzda toplanır ve size +10 Offroad Kredisi kazandırır.',
                        style: TextStyle(
                          color: AppColors.label,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 8,
                        style: const TextStyle(
                          color: AppColors.onDark,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 4,
                        ),
                        decoration: const InputDecoration(
                          labelText: '6 Haneli Konvoy Kodu',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : _joinRoom,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.login_rounded),
                        label: const Text('Odaya Katıl'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.flag_rounded, color: Colors.amberAccent),
                          SizedBox(width: 8),
                          Text(
                            'Yeni Konvoy Odası Kur (Lider)',
                            style: TextStyle(
                              color: AppColors.onDark,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _titleCtrl,
                        style: const TextStyle(color: AppColors.onDark),
                        decoration: const InputDecoration(
                          labelText: 'Etkinlik / Konvoy Adı',
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _createRoom,
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('6 Haneli Oda Oluştur'),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : StreamBuilder<EventRoom?>(
              stream: _service.watchRoom(_roomId!),
              builder: (context, snap) {
                final room = snap.data;
                if (snap.connectionState == ConnectionState.waiting &&
                    room == null) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                }
                if (room == null) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Oda bulunamadı veya silindi.',
                          style: TextStyle(color: AppColors.label),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _leaveLocalSession,
                          child: const Text('Lobiye Dön'),
                        ),
                      ],
                    ),
                  );
                }

                final isLeader = room.leaderUid == uid;

                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.amberAccent),
                      ),
                      child: Column(
                        children: [
                          Text(
                            room.title,
                            style: const TextStyle(
                              color: AppColors.onDark,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Lider: ${room.leaderName} · Durum: ${room.state}',
                            style: const TextStyle(
                              color: AppColors.label,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SelectableText(
                            room.joinCode,
                            style: const TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 6,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextButton.icon(
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: room.joinCode),
                              );
                              _snack('Oda kodu (${room.joinCode}) kopyalandı.');
                            },
                            icon: const Icon(Icons.copy, size: 17),
                            label: const Text('6 Haneli Kodu Kopyala'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (!room.isClosed)
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const RouteCreateScreen(),
                            ),
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.deepOrange.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                        ),
                        icon: const Icon(Icons.fiber_manual_record_rounded),
                        label: const Text(
                          'Etkinlik Kaydını Başlat',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final n =
                            await _service.syncPendingEventDraftsSilently();
                        _snack(
                          n > 0
                              ? '$n çevrimdışı etkinlik taslağı gönderildi (+Offroad Kredisi)!'
                              : 'Bekleyen çevrimdışı etkinlik taslağı yok.',
                        );
                      },
                      icon: const Icon(Icons.cloud_sync_outlined),
                      label: const Text('Çevrimdışı Taslakları Şimdi Gönder'),
                    ),
                    if (isLeader) ...[
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => LeaderMergeMapScreen(room: room),
                            ),
                          );
                        },
                        icon: const Icon(Icons.fact_check_outlined),
                        label: const Text(
                          'Lider Moderasyon & Rota Birleştirme Ekranı',
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      'Odadaki Katılımcılar (${room.memberUids.length})',
                      style: const TextStyle(
                        color: AppColors.onDark,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...room.memberUids.map((mUid) {
                      final name = room.memberNames[mUid] ?? 'Katılımcı';
                      return Card(
                        color: AppColors.card,
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          leading: Icon(
                            mUid == room.leaderUid
                                ? Icons.stars_rounded
                                : Icons.person_outline,
                            color: mUid == room.leaderUid
                                ? Colors.amberAccent
                                : AppColors.label,
                          ),
                          title: Text(
                            name,
                            style: const TextStyle(color: AppColors.onDark),
                          ),
                          subtitle: mUid == room.leaderUid
                              ? const Text(
                                  'Konvoy Lideri',
                                  style: TextStyle(
                                    color: Colors.amberAccent,
                                    fontSize: 12,
                                  ),
                                )
                              : null,
                        ),
                      );
                    }),
                    const SizedBox(height: 14),
                    TextButton.icon(
                      onPressed: _leaveLocalSession,
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text(
                        'Aktif Konvoy Oturumundan Çık (Bireysel Moda Dön)',
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}
