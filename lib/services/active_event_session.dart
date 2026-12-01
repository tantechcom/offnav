import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/event_room.dart';

/// Kullanıcının o an dahil olduğu aktif Grup Etkinlik Odası bilgisini cihazda tutar.
class ActiveEventRoomInfo {
  const ActiveEventRoomInfo({
    required this.roomId,
    required this.joinCode,
    required this.title,
    required this.leaderUid,
    required this.leaderName,
    required this.cityId,
    this.linkedEventId,
  });

  final String roomId;
  final String joinCode;
  final String title;
  final String leaderUid;
  final String leaderName;
  final String cityId;
  final String? linkedEventId;

  Map<String, dynamic> toJson() => {
        'roomId': roomId,
        'joinCode': joinCode,
        'title': title,
        'leaderUid': leaderUid,
        'leaderName': leaderName,
        'cityId': cityId,
        'linkedEventId': linkedEventId,
      };

  factory ActiveEventRoomInfo.fromJson(Map<String, dynamic> m) {
    return ActiveEventRoomInfo(
      roomId: m['roomId'] as String? ?? '',
      joinCode: m['joinCode'] as String? ?? '',
      title: m['title'] as String? ?? 'Konvoy Etkinliği',
      leaderUid: m['leaderUid'] as String? ?? '',
      leaderName: m['leaderName'] as String? ?? 'Lider',
      cityId: m['cityId'] as String? ?? '',
      linkedEventId: m['linkedEventId'] as String?,
    );
  }

  factory ActiveEventRoomInfo.fromRoom(EventRoom room) {
    return ActiveEventRoomInfo(
      roomId: room.id,
      joinCode: room.joinCode,
      title: room.title,
      leaderUid: room.leaderUid,
      leaderName: room.leaderName,
      cityId: room.cityId,
      linkedEventId: room.linkedEventId,
    );
  }
}

/// Bağlama duyarlı grup kaydı oturumu + çevrimdışı `eventDrafts` kuyruğu.
class ActiveEventSession {
  ActiveEventSession._();

  static final ActiveEventSession instance = ActiveEventSession._();

  final ValueNotifier<ActiveEventRoomInfo?> notifier =
      ValueNotifier<ActiveEventRoomInfo?>(null);

  ActiveEventRoomInfo? get current => notifier.value;
  bool get isActive => notifier.value != null;

  static Future<File> _sessionFile(String uid) async {
    final base = await getApplicationDocumentsDirectory();
    final safe = uid.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${base.path}/event_sessions/active_session_$safe.json');
  }

  static Future<File> _queueFile(String uid) async {
    final base = await getApplicationDocumentsDirectory();
    final safe = uid.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${base.path}/event_sessions/pending_drafts_$safe.json');
  }

  Future<void> restoreForUser(String? uid) async {
    if (kIsWeb || uid == null || uid.isEmpty) {
      notifier.value = null;
      return;
    }
    try {
      final f = await _sessionFile(uid);
      if (!await f.exists()) {
        notifier.value = null;
        return;
      }
      final raw = jsonDecode(await f.readAsString());
      if (raw is Map<String, dynamic>) {
        final info = ActiveEventRoomInfo.fromJson(raw);
        if (info.roomId.isNotEmpty) {
          notifier.value = info;
          return;
        }
      }
    } catch (_) {}
    notifier.value = null;
  }

  Future<void> setActiveRoom(String uid, ActiveEventRoomInfo info) async {
    notifier.value = info;
    if (kIsWeb) return;
    try {
      final f = await _sessionFile(uid);
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode(info.toJson()), flush: true);
    } catch (_) {}
  }

  Future<void> clearActiveRoom(String uid) async {
    notifier.value = null;
    if (kIsWeb) return;
    try {
      final f = await _sessionFile(uid);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Çevrimdışı arazide kaydedilen etkinlik taslağını yerel kuyruğa ekler.
  Future<void> enqueueLocalDraft(String uid, EventDraftDoc draft) async {
    if (kIsWeb) return;
    final list = await readPendingDrafts(uid);
    list.removeWhere((d) => d.id == draft.id);
    list.add(draft);
    await _writeQueue(uid, list);
  }

  Future<List<EventDraftDoc>> readPendingDrafts(String uid) async {
    if (kIsWeb) return <EventDraftDoc>[];
    try {
      final f = await _queueFile(uid);
      if (!await f.exists()) return <EventDraftDoc>[];
      final raw = jsonDecode(await f.readAsString());
      if (raw is! List) return <EventDraftDoc>[];
      return raw
          .whereType<Map>()
          .map((m) => EventDraftDoc.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return <EventDraftDoc>[];
    }
  }

  Future<void> removePendingDraft(String uid, String draftId) async {
    if (kIsWeb) return;
    final list = await readPendingDrafts(uid);
    list.removeWhere((d) => d.id == draftId);
    await _writeQueue(uid, list);
  }

  Future<void> _writeQueue(String uid, List<EventDraftDoc> list) async {
    try {
      final f = await _queueFile(uid);
      await f.parent.create(recursive: true);
      await f.writeAsString(
        jsonEncode(list.map((e) => e.toJson()).toList()),
        flush: true,
      );
    } catch (_) {}
  }
}
