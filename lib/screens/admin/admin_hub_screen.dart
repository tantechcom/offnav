import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/course_bundle.dart';
import '../../models/public_event.dart';
import '../../models/route_doc.dart';
import '../../theme/app_theme.dart';
import '../../models/route_comment.dart';
import '../../utils/course_route_metrics.dart';
import '../events/event_detail_screen.dart';
import '../map/course_explore_detail_screen.dart';

class AdminHubScreen extends StatefulWidget {
  const AdminHubScreen({super.key});

  static const String masterUid = '5ZYW6SJrEjV8ENkA0MyG1nYoOP22';

  @override
  State<AdminHubScreen> createState() => _AdminHubScreenState();
}

class _AdminHubScreenState extends State<AdminHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);

  bool get _isAdmin => FirebaseAuth.instance.currentUser?.uid == AdminHubScreen.masterUid;

  @override
  void dispose() {
    _tab.dispose();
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

  @override
  Widget build(BuildContext context) {
    if (!_isAdmin) {
      return Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: const Text('Admin'),
        ),
        body: const Center(
          child: Text('Yetki yok', style: TextStyle(color: AppColors.label)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Admin'),
        bottom: TabBar(
          controller: _tab,
          tabs: const [
            Tab(text: 'Rotalar'),
            Tab(text: 'Etkinlikler'),
            Tab(text: 'Yorumlar'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _AdminRoutesTab(snack: _snack),
          _AdminEventsTab(snack: _snack),
          _AdminCommentsTab(snack: _snack),
        ],
      ),
    );
  }
}

class _AdminCommentsTab extends StatelessWidget {
  const _AdminCommentsTab({required this.snack});

  final void Function(String msg, {bool err}) snack;

  @override
  Widget build(BuildContext context) {
    final q = FirebaseFirestore.instance
        .collectionGroup('comments')
        .orderBy('createdAt', descending: true)
        .limit(200);

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: q.snapshots(),
      builder: (context, snap) {
        final waiting =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        if (waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }
        final docs = snap.data?.docs ?? const [];
        if (docs.isEmpty) {
          return const Center(
            child: Text('Yorum yok', style: TextStyle(color: AppColors.label)),
          );
        }
        final items = docs.map(RouteComment.fromDoc).toList(growable: false);
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 100),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final c = items[i];
            final ref = docs[i].reference;
            final routeId = ref.parent.parent?.id ?? '-';
            return ListTile(
              onTap: () async {
                if (routeId == '-') return;
                try {
                  final doc = await FirebaseFirestore.instance
                      .collection('routes')
                      .doc(routeId)
                      .get();
                  if (!context.mounted) return;
                  if (!doc.exists || doc.data() == null) {
                    snack('Rota dokümanı yok', err: true);
                    return;
                  }
                  final r = RouteDoc.fromDoc(doc);
                  final b = CourseBundle.fromRouteDoc(r);
                  final km = polylineLengthKmFromEncoded(b.encodedPolyline);
                  final enc = b.encodedPolyline ?? '';
                  if (!context.mounted) return;
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CourseExploreDetailScreen(
                        courseId: b.catalogCourseId,
                        title: b.name,
                        suitableVehicles: r.type == 'user'
                            ? 'GPS ile kaydedildi · özel rota'
                            : 'Katalog / rota',
                        distanceKm: km > 0 ? km : 0,
                        durationLabel: formatRecordingDurationLabel(
                          effectiveRecordingSecondsForDisplay(b),
                        ),
                        encodedPolyline: enc,
                        usedCount: 0,
                        driverName: r.ownerName,
                        routeDescription: b.description,
                        routePois: b.routePois ?? const [],
                        isUserRecordedRoute: false,
                        focusCommentsOnOpen: true,
                      ),
                    ),
                  );
                } catch (e) {
                  if (context.mounted) snack('$e', err: true);
                }
              },
              title: Text(
                c.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.isHidden ? AppColors.label : AppColors.onDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${c.displayName} · rota $routeId · ${c.status}',
                style: const TextStyle(color: AppColors.label, fontSize: 12),
              ),
              trailing: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: AppColors.label),
                onSelected: (v) async {
                  if (v == 'hide') {
                    try {
                      await ref.update({
                        'status': 'hidden',
                        'editedAt': FieldValue.serverTimestamp(),
                      });
                      snack('Gizlendi');
                    } catch (e) {
                      snack('$e', err: true);
                    }
                  }
                  if (v == 'publish') {
                    try {
                      await ref.update({
                        'status': 'published',
                        'editedAt': FieldValue.serverTimestamp(),
                      });
                      snack('Yayınlandı');
                    } catch (e) {
                      snack('$e', err: true);
                    }
                  }
                  if (v == 'delete') {
                    // ignore: use_build_context_synchronously
                    final ok = await _confirm(context, 'Yorum silinsin mi?');
                    if (!context.mounted) return;
                    if (ok != true) return;
                    try {
                      await ref.delete();
                      snack('Silindi');
                    } catch (e) {
                      snack('$e', err: true);
                    }
                  }
                },
                itemBuilder: (context) => [
                  if (!c.isHidden)
                    const PopupMenuItem(value: 'hide', child: Text('Gizle')),
                  if (c.isHidden)
                    const PopupMenuItem(value: 'publish', child: Text('Yayınla')),
                  const PopupMenuItem(value: 'delete', child: Text('Sil')),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static Future<bool?> _confirm(BuildContext context, String title) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(title, style: const TextStyle(color: AppColors.onDark)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
  }
}

class _AdminRoutesTab extends StatelessWidget {
  const _AdminRoutesTab({required this.snack});

  final void Function(String msg, {bool err}) snack;

  @override
  Widget build(BuildContext context) {
    final col = FirebaseFirestore.instance.collection('routes');
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: col.orderBy('createdAt', descending: true).limit(200).snapshots(),
      builder: (context, snap) {
        final waiting =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        if (waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }
        final docs = snap.data?.docs ?? const [];
        if (docs.isEmpty) {
          return const Center(
            child: Text('Rota yok', style: TextStyle(color: AppColors.label)),
          );
        }
        final routes = docs.map(RouteDoc.fromDoc).toList(growable: false);
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 100),
          itemCount: routes.length,
          itemBuilder: (context, i) {
            final r = routes[i];
            return ListTile(
              title: Text(
                r.name,
                style: const TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${r.type} · ${r.visibility} · şehir ${r.cityId}',
                style: const TextStyle(color: AppColors.label, fontSize: 12),
              ),
              trailing: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: AppColors.label),
                onSelected: (v) async {
                  if (v == 'edit') {
                    final res = await _editRouteDialog(context, r);
                    if (!context.mounted) return;
                    if (res == null) return;
                    try {
                      await col.doc(r.id).update({
                        'name': res.$1,
                        'description': res.$2,
                        'updatedAt': FieldValue.serverTimestamp(),
                      });
                      snack('Güncellendi');
                    } catch (e) {
                      snack('$e', err: true);
                    }
                  }
                  if (v == 'delete') {
                    // ignore: use_build_context_synchronously
                    final ok = await _confirm(context, 'Rota silinsin mi?');
                    if (!context.mounted) return;
                    if (ok != true) return;
                    try {
                      // Alt koleksiyon yorumları için best-effort: son 500'ü sil.
                      final batch = FirebaseFirestore.instance.batch();
                      final comm = await col
                          .doc(r.id)
                          .collection('comments')
                          .limit(500)
                          .get();
                      for (final d in comm.docs) {
                        batch.delete(d.reference);
                      }
                      batch.delete(col.doc(r.id));
                      await batch.commit();
                      snack('Silindi');
                    } catch (e) {
                      snack('$e', err: true);
                    }
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                  PopupMenuItem(value: 'delete', child: Text('Sil')),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static Future<(String, String?)?> _editRouteDialog(
    BuildContext context,
    RouteDoc r,
  ) async {
    final nameCtrl = TextEditingController(text: r.name);
    final descCtrl = TextEditingController(text: r.description ?? '');
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.card,
          title: const Text('Rota düzenle', style: TextStyle(color: AppColors.onDark)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                style: const TextStyle(color: AppColors.onDark),
                decoration: const InputDecoration(
                  labelText: 'Başlık',
                  labelStyle: TextStyle(color: AppColors.label),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                minLines: 2,
                maxLines: 5,
                style: const TextStyle(color: AppColors.onDark),
                decoration: const InputDecoration(
                  labelText: 'Açıklama',
                  labelStyle: TextStyle(color: AppColors.label),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
          ],
        ),
      );
      if (ok != true) return null;
      final name = nameCtrl.text.trim();
      final desc = descCtrl.text.trim();
      return (name, desc.isEmpty ? null : desc);
    } finally {
      nameCtrl.dispose();
      descCtrl.dispose();
    }
  }

  static Future<bool?> _confirm(BuildContext context, String title) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(title, style: const TextStyle(color: AppColors.onDark)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
  }
}

class _AdminEventsTab extends StatelessWidget {
  const _AdminEventsTab({required this.snack});

  final void Function(String msg, {bool err}) snack;

  @override
  Widget build(BuildContext context) {
    final col = FirebaseFirestore.instance.collection('publicEvents');
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: col.orderBy('startAt', descending: false).limit(200).snapshots(),
      builder: (context, snap) {
        final waiting =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        if (waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }
        final docs = snap.data?.docs ?? const [];
        if (docs.isEmpty) {
          return const Center(
            child:
                Text('Etkinlik yok', style: TextStyle(color: AppColors.label)),
          );
        }
        final events =
            docs.map((d) => PublicEvent.fromDoc(d)).toList(growable: false);
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 100),
          itemCount: events.length,
          itemBuilder: (context, i) {
            final e = events[i];
            return ListTile(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => EventDetailScreen(eventId: e.id),
                  ),
                );
              },
              title: Text(
                e.title,
                style: const TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${e.cityId ?? '-'} · ${e.status}',
                style: const TextStyle(color: AppColors.label, fontSize: 12),
              ),
              trailing: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: AppColors.label),
                onSelected: (v) async {
                  if (v == 'edit') {
                    final res = await _editEventDialog(context, e);
                    if (!context.mounted) return;
                    if (res == null) return;
                    try {
                      await col.doc(e.id).update({
                        'title': res.$1,
                        'description': res.$2,
                        'updatedAt': FieldValue.serverTimestamp(),
                      });
                      snack('Güncellendi');
                    } catch (err) {
                      snack('$err', err: true);
                    }
                  }
                  if (v == 'delete') {
                    // ignore: use_build_context_synchronously
                    final ok = await _confirm(context, 'Etkinlik silinsin mi?');
                    if (!context.mounted) return;
                    if (ok != true) return;
                    try {
                      final batch = FirebaseFirestore.instance.batch();
                      final att = await col
                          .doc(e.id)
                          .collection('attendees')
                          .get();
                      for (final d in att.docs) {
                        batch.delete(d.reference);
                      }
                      batch.delete(col.doc(e.id));
                      await batch.commit();
                      snack('Silindi');
                    } catch (err) {
                      snack('$err', err: true);
                    }
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                  PopupMenuItem(value: 'delete', child: Text('Sil')),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static Future<(String, String)?> _editEventDialog(
    BuildContext context,
    PublicEvent e,
  ) async {
    final titleCtrl = TextEditingController(text: e.title);
    final descCtrl = TextEditingController(text: e.description);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.card,
          title:
              const Text('Etkinlik düzenle', style: TextStyle(color: AppColors.onDark)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: AppColors.onDark),
                decoration: const InputDecoration(
                  labelText: 'Başlık',
                  labelStyle: TextStyle(color: AppColors.label),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                minLines: 3,
                maxLines: 6,
                style: const TextStyle(color: AppColors.onDark),
                decoration: const InputDecoration(
                  labelText: 'Açıklama',
                  labelStyle: TextStyle(color: AppColors.label),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
          ],
        ),
      );
      if (ok != true) return null;
      final t = titleCtrl.text.trim();
      final d = descCtrl.text.trim();
      if (t.isEmpty || d.isEmpty) return null;
      return (t, d);
    } finally {
      titleCtrl.dispose();
      descCtrl.dispose();
    }
  }

  static Future<bool?> _confirm(BuildContext context, String title) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(title, style: const TextStyle(color: AppColors.onDark)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
  }
}

