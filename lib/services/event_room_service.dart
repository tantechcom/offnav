import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/user_repository.dart';
import '../models/event_room.dart';
import '../models/route_poi.dart';
import 'active_event_session.dart';

/// Faz 6 (`event_future_plan.md`) — Grup Etkinlik Odası, `eventDrafts` senkronu,
/// idempotent Offroad Kredisi ve Lider Moderasyon yayını servisi.
class EventRoomService {
  EventRoomService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    UserRepository? userRepository,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _userRepo = userRepository ?? UserRepository();

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final UserRepository _userRepo;

  static const int creditsPerEventDraft = 10;
  static const _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  static String _randomCode([int len = 6]) {
    final rng = Random.secure();
    return List.generate(
      len,
      (_) => _alphabet[rng.nextInt(_alphabet.length)],
    ).join();
  }

  CollectionReference<Map<String, dynamic>> get _rooms =>
      _db.collection('eventRooms');

  CollectionReference<Map<String, dynamic>> get _drafts =>
      _db.collection('eventDrafts');

  CollectionReference<Map<String, dynamic>> get _publicPins =>
      _db.collection('publicPins');

  String _resolveUserName(User user, String? profileName) {
    final p = (profileName ?? '').trim();
    if (p.isNotEmpty) return p;
    final d = (user.displayName ?? '').trim();
    if (d.isNotEmpty) return d;
    final e = (user.email ?? '').trim();
    if (e.contains('@')) return e.split('@').first;
    return 'Sürücü';
  }

  /// Lider yeni bir 6 haneli Grup Etkinlik Kayıt Odası açar ve otomatik aktif oturuma alır.
  Future<EventRoom> createRoom({
    required String title,
    String? linkedEventId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');
    final profile = await _userRepo.watchProfile().first;
    final cityId = (profile?.cityId ?? '').trim();
    if (cityId.isEmpty) {
      throw StateError('Etkinlik odası açmak için önce profilinizden il seçin.');
    }
    final leaderName = _resolveUserName(user, profile?.displayName);

    var code = _randomCode();
    for (var i = 0; i < 5; i++) {
      final q =
          await _rooms.where('joinCode', isEqualTo: code).limit(1).get();
      if (q.docs.isEmpty) break;
      code = _randomCode();
    }

    final ref = _rooms.doc();
    final now = DateTime.now();
    await ref.set({
      'title': title.trim().isEmpty ? 'Konvoy Kaydı' : title.trim(),
      'joinCode': code,
      'leaderUid': user.uid,
      'leaderName': leaderName,
      'cityId': cityId,
      'state': 'open',
      'memberUids': <String>[user.uid],
      'memberNames': <String, String>{user.uid: leaderName},
      'linkedEventId': ?linkedEventId,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (linkedEventId != null && linkedEventId.isNotEmpty) {
      try {
        await _db.collection('publicEvents').doc(linkedEventId).update({
          'eventRoomId': ref.id,
        });
      } catch (_) {}
    }

    final room = EventRoom(
      id: ref.id,
      title: title.trim().isEmpty ? 'Konvoy Kaydı' : title.trim(),
      joinCode: code,
      leaderUid: user.uid,
      leaderName: leaderName,
      cityId: cityId,
      state: 'open',
      memberUids: <String>[user.uid],
      memberNames: <String, String>{user.uid: leaderName},
      createdAt: now,
      linkedEventId: linkedEventId,
    );

    await ActiveEventSession.instance.setActiveRoom(
      user.uid,
      ActiveEventRoomInfo.fromRoom(room),
    );
    return room;
  }

  /// Katılımcı 6 haneli `joinCode` ile lobiye katılır ve cihazda `ActiveEventSession` başlar.
  Future<EventRoom> joinRoomByCode(String rawCode) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');
    final code = rawCode.trim().toUpperCase();
    if (code.length < 4) {
      throw StateError('Lütfen 6 haneli konvoy oda kodunu girin.');
    }

    final snap =
        await _rooms.where('joinCode', isEqualTo: code).limit(1).get();
    if (snap.docs.isEmpty) {
      throw StateError('Bu koda ait aktif etkinlik odası bulunamadı.');
    }
    final doc = snap.docs.first;
    final room = EventRoom.fromDoc(doc);
    if (room.isClosed) {
      throw StateError('Bu etkinlik odası tamamlanmış ve kapatılmış.');
    }

    final profile = await _userRepo.watchProfile().first;
    final myName = _resolveUserName(user, profile?.displayName);

    final updatedMembers = <String>{...room.memberUids, user.uid}.toList();
    final updatedNames = <String, String>{
      ...room.memberNames,
      user.uid: myName,
    };

    await doc.reference.update({
      'memberUids': updatedMembers,
      'memberNames': updatedNames,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final joined = EventRoom(
      id: room.id,
      title: room.title,
      joinCode: room.joinCode,
      leaderUid: room.leaderUid,
      leaderName: room.leaderName,
      cityId: room.cityId,
      state: room.state,
      memberUids: updatedMembers,
      memberNames: updatedNames,
      createdAt: room.createdAt,
      linkedEventId: room.linkedEventId,
      publishedRouteId: room.publishedRouteId,
    );

    await ActiveEventSession.instance.setActiveRoom(
      user.uid,
      ActiveEventRoomInfo.fromRoom(joined),
    );
    return joined;
  }

  Stream<EventRoom?> watchRoom(String roomId) {
    return _rooms.doc(roomId).snapshots().map((d) {
      if (!d.exists || d.data() == null) return null;
      return EventRoom.fromDoc(d);
    });
  }

  Future<void> setRoomState(String roomId, String state) async {
    await _rooms.doc(roomId).update({
      'state': state,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Taslağı `eventDrafts` havuzuna yazar ve idempotent olarak anında Offroad Kredisi tanımlar.
  /// KURAL: Lider sonradan başka birinin rotasını/pinini seçse bile bu kredi ASLA geri alınmaz.
  Future<bool> syncSingleDraftAndGrantCredit(EventDraftDoc draft) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');

    final draftRef = _drafts.doc(draft.id);
    final userRef = _db.collection('users').doc(user.uid);
    final creditLedgerRef = userRef.collection('creditedDrafts').doc(draft.id);

    var grantedNow = false;
    await _db.runTransaction((tx) async {
      final creditSnap = await tx.get(creditLedgerRef);
      final userSnap = await tx.get(userRef);

      tx.set(draftRef, {
        ...draft.toJson(),
        'visibility': 'public',
        'groupId': '',
        'syncedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!creditSnap.exists && userSnap.exists) {
        final curCredits =
            (userSnap.data()?['offroadCredits'] as num?)?.toInt() ?? 0;
        tx.set(creditLedgerRef, {
          'draftId': draft.id,
          'eventRoomId': draft.eventRoomId,
          'credits': creditsPerEventDraft,
          'grantedAt': FieldValue.serverTimestamp(),
        });
        tx.update(userRef, {
          'offroadCredits': curCredits + creditsPerEventDraft,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        grantedNow = true;
      }
    });

    await ActiveEventSession.instance.removePendingDraft(user.uid, draft.id);
    return grantedNow;
  }

  /// Çevrimdışı kuyruktaki tüm bekleyen etkinlik taslaklarını sessizce senkronize eder.
  Future<int> syncPendingEventDraftsSilently() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return 0;
    final pending = await ActiveEventSession.instance.readPendingDrafts(uid);
    if (pending.isEmpty) return 0;
    var okCount = 0;
    for (final d in pending) {
      try {
        await syncSingleDraftAndGrantCredit(d)
            .timeout(const Duration(seconds: 6));
        okCount++;
      } catch (_) {}
    }
    return okCount;
  }

  /// Liderin moderasyon ekranı için odaya ait tüm taslakları canlı izler.
  Stream<List<EventDraftDoc>> watchDraftsForRoom({
    required String roomId,
    required String leaderUid,
  }) {
    return _drafts
        .where('eventRoomId', isEqualTo: roomId)
        .where('leaderUid', isEqualTo: leaderUid)
        .snapshots()
        .map((s) => s.docs.map(EventDraftDoc.fromDoc).toList());
  }

  /// Lider bir katılımcının rotasını "Ana Rota Olarak Belirle" dediğinde:
  /// Yalnızca seçilen taslağı `routes` koleksiyonuna (`visibility: 'public'`, `groupId: ''`) taşır,
  /// diğer taslakları temizler/arşivler. Katılımcıların Offroad Kredilerine DOKUNULMAZ.
  Future<String> publishSelectedPrimaryRoute({
    required EventRoom room,
    required EventDraftDoc selectedDraft,
    required List<EventDraftDoc> allDrafts,
    required List<RoutePoi> approvedPois,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid != room.leaderUid) {
      throw StateError('Yalnızca etkinlik lideri ana rotayı yayınlayabilir.');
    }

    final routeId = room.publishedRouteId ?? 'event_route_${room.id}';
    final routeRef = _db.collection('routes').doc(routeId);

    final batch = _db.batch();
    batch.set(routeRef, {
      'type': 'event',
      'approvedByUid': uid,
      'ownerUid': selectedDraft.ownerUid,
      'ownerName': '${selectedDraft.ownerName} · ${room.title}',
      'cityId': room.cityId,
      'visibility': 'public',
      'groupId': '',
      'eventRoomId': room.id,
      'name': room.title,
      'description': selectedDraft.description,
      'encodedPolyline': selectedDraft.encodedPolyline,
      'routePois': approvedPois.map((e) => e.toJson()).toList(),
      'checkpoints': selectedDraft.checkpoints.map((e) => e.toJson()).toList(),
      'recordingDurationSeconds': selectedDraft.recordingDurationSeconds,
      'difficulty': selectedDraft.difficulty,
      'recommendedTire': selectedDraft.recommendedTire,
      'requiresWinch': selectedDraft.requiresWinch,
      'requiresLowRange': selectedDraft.requiresLowRange,
      'recordedVehicleName': selectedDraft.recordedVehicleName,
      'likeCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    for (final d in allDrafts) {
      batch.delete(_drafts.doc(d.id));
    }

    batch.update(_rooms.doc(room.id), {
      'state': 'closed',
      'publishedRouteId': routeId,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (room.linkedEventId != null && room.linkedEventId!.isNotEmpty) {
      batch.update(
        _db.collection('publicEvents').doc(room.linkedEventId!),
        {
          'linkedRouteId': routeId,
          'linkedRouteName': room.title,
        },
      );
    }

    await batch.commit();
    return routeId;
  }

  /// Lider 50m küme incelemesinde en doğru pini onayladığında `publicPins` koleksiyonuna yazar.
  Future<void> approveClusterCandidateToPublicPins({
    required EventRoom room,
    required CandidateEventPin chosen,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid != room.leaderUid) {
      throw StateError('Yalnızca etkinlik lideri pin onaylayabilir.');
    }

    await _publicPins.add({
      'lat': chosen.poi.latitude,
      'lng': chosen.poi.longitude,
      'category': chosen.poi.category ?? 'other',
      'title': chosen.poi.category ?? 'Saha İşareti',
      'note': chosen.poi.note,
      'ownerUid': chosen.ownerUid,
      'ownerName': chosen.ownerName,
      'approvedByUid': uid,
      'eventRoomId': room.id,
      'eventId': room.linkedEventId ?? room.id,
      'cityId': room.cityId,
      'visibility': 'public',
      'groupId': '',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
