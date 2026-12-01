import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/event_attendee.dart';
import '../models/public_event.dart';

class EventsRepository {
  EventsRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  static const _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  static String _randomCode([int len = 6]) {
    final rng = Random.secure();
    return List.generate(
      len,
      (_) => _alphabet[rng.nextInt(_alphabet.length)],
    ).join();
  }

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('publicEvents');

  CollectionReference<Map<String, dynamic>> get _inviteCol =>
      _db.collection('eventInviteCodes');

  /// Kullanıcının `cityId` değeri ile eşleşen yaklaşan yayınlar.
  Stream<List<PublicEvent>> watchUpcomingForCity(String? cityId) {
    if (cityId == null || cityId.isEmpty) {
      return Stream.value(const <PublicEvent>[]);
    }
    final now = Timestamp.now();
    return _col
        .where('cityId', isEqualTo: cityId)
        .where('status', isEqualTo: 'published')
        .where('startAt', isGreaterThanOrEqualTo: now)
        .orderBy('startAt')
        .limit(80)
        .snapshots()
        .map((s) => s.docs.map(PublicEvent.fromDoc).toList());
  }

  /// Kullanıcının farklı ilden davet kodu ile katıldığı etkinlik özetlerini izler.
  Stream<List<Map<String, dynamic>>> watchInvitedEventRefs() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(const <Map<String, dynamic>>[]);
    return _db
        .collection('users')
        .doc(uid)
        .collection('invitedEvents')
        .orderBy('grantedAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => {'eventId': d.id, ...d.data()}).toList());
  }

  Stream<PublicEvent?> watchEvent(String eventId) {
    return _col.doc(eventId).snapshots().map((d) {
      if (!d.exists || d.data() == null) return null;
      return PublicEvent.fromDoc(d);
    });
  }

  Future<PublicEvent?> getEvent(String eventId) async {
    final d = await _col.doc(eventId).get();
    if (!d.exists || d.data() == null) return null;
    return PublicEvent.fromDoc(d);
  }

  Stream<bool> watchAmAttending(String eventId) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(false);
    return _col
        .doc(eventId)
        .collection('attendees')
        .doc(uid)
        .snapshots()
        .map((d) => d.exists);
  }

  Stream<int> watchAttendeeCount(String eventId) {
    return _col
        .doc(eventId)
        .collection('attendees')
        .snapshots()
        .map((s) => s.docs.length);
  }

  Stream<List<EventAttendee>> watchAttendees(String eventId) {
    return _col
        .doc(eventId)
        .collection('attendees')
        .orderBy('joinedAt', descending: false)
        .snapshots()
        .map((s) {
      final list = s.docs
          .map((d) => EventAttendee.fromDoc(d.id, d))
          .toList(growable: false);
      return list;
    });
  }

  Future<void> joinEvent(String eventId, {required String displayName}) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Oturum yok');
    final ev = await _col.doc(eventId).get();
    if (!ev.exists) throw StateError('Etkinlik yok');
    final st = ev.data()?['status'] as String? ?? 'published';
    if (st != 'published') throw StateError('Etkinlik iptal edilmiş veya kapalı');
    await _col.doc(eventId).collection('attendees').doc(uid).set({
      'joinedAt': FieldValue.serverTimestamp(),
      'displayName':
          displayName.trim().isEmpty ? 'Katılımcı' : displayName.trim(),
    });
  }

  Future<void> leaveEvent(String eventId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Oturum yok');
    await _col.doc(eventId).collection('attendees').doc(uid).delete();
  }

  /// Organizatör için bölge dışı misafir davet kodu üretir (veya mevcut kodu döndürür)
  /// ve opsiyonel bağlı rotayı günceller.
  Future<String> ensureGuestInviteCode({
    required PublicEvent event,
    String? linkedRouteId,
    String? linkedRouteName,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid != event.organizerUid) {
      throw StateError('Yalnızca organizatör davet kodu oluşturabilir.');
    }

    var code = event.guestInviteCode ?? '';
    if (code.isEmpty) {
      code = _randomCode();
      for (var i = 0; i < 5; i++) {
        final ex = await _inviteCol.doc(code).get();
        if (!ex.exists) break;
        code = _randomCode();
      }
    }

    final routeId = linkedRouteId ?? event.linkedRouteId;
    final routeName = linkedRouteName ?? event.linkedRouteName;
    final expiresAt = event.startAt.add(const Duration(hours: 72));

    final batch = _db.batch();
    batch.set(_inviteCol.doc(code), {
      'code': code,
      'eventId': event.id,
      'title': event.title,
      'cityId': event.cityId ?? '',
      'organizerUid': event.organizerUid,
      'organizerName': event.organizerName,
      'startAt': Timestamp.fromDate(event.startAt),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'linkedRouteId': routeId,
      'linkedRouteName': routeName,
      'revoked': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    batch.update(_col.doc(event.id), {
      'guestInviteCode': code,
      'linkedRouteId': ?routeId,
      'linkedRouteName': ?routeName,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
    return code;
  }

  /// Farklı ilden gelen misafir ekibin 6 haneli etkinlik davet koduyla katılımını sağlar.
  /// Varsa etkinliğe bağlı rotayı da otomatik olarak (72 saat süreli, yeniden paylaşıma kapalı) açar.
  Future<String> redeemEventInviteCode(String rawCode) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');
    final code = rawCode.trim().toUpperCase();
    if (code.length < 4) {
      throw StateError('Lütfen 6 haneli etkinlik davet kodunu girin.');
    }

    final invSnap = await _inviteCol.doc(code).get();
    if (!invSnap.exists || invSnap.data() == null) {
      throw StateError('Etkinlik davet kodu bulunamadı.');
    }
    final m = invSnap.data()!;
    if (m['revoked'] == true) {
      throw StateError('Bu davet kodu organizatör tarafından kapatılmış.');
    }
    final expiresAt = (m['expiresAt'] as Timestamp?)?.toDate();
    if (expiresAt != null && expiresAt.isBefore(DateTime.now())) {
      throw StateError('Bu etkinlik davet kodunun süresi dolmuş.');
    }

    final eventId = m['eventId'] as String? ?? '';
    if (eventId.isEmpty) throw StateError('Geçersiz etkinlik kodu.');

    final linkedRouteId = (m['linkedRouteId'] as String?)?.trim();
    final linkedRouteName =
        (m['linkedRouteName'] as String?)?.trim() ?? 'Etkinlik Rotası';
    final organizerUid = m['organizerUid'] as String? ?? '';
    final organizerName = m['organizerName'] as String? ?? 'Organizatör';
    final expTs = expiresAt != null ? Timestamp.fromDate(expiresAt) : null;

    final batch = _db.batch();
    batch.set(
      _col.doc(eventId).collection('guestAccess').doc(user.uid),
      {
        'guestUid': user.uid,
        'grantedByCode': code,
        'expiresAt': expTs,
        'grantedAt': FieldValue.serverTimestamp(),
      },
    );
    batch.set(
      _db
          .collection('users')
          .doc(user.uid)
          .collection('invitedEvents')
          .doc(eventId),
      {
        'eventId': eventId,
        'title': m['title'] ?? 'Davetli Etkinlik',
        'cityId': m['cityId'] ?? '',
        'organizerName': organizerName,
        'startAt': m['startAt'],
        'linkedRouteId': linkedRouteId,
        'code': code,
        'grantedAt': FieldValue.serverTimestamp(),
      },
    );

    if (linkedRouteId != null && linkedRouteId.isNotEmpty) {
      batch.set(
        _db
            .collection('routes')
            .doc(linkedRouteId)
            .collection('sharedWith')
            .doc(user.uid),
        {
          'guestUid': user.uid,
          'ownerUid': organizerUid,
          'grantedByPass': 'EVENT_$code',
          'allowReshare': false,
          'expiresAt': expTs,
          'grantedAt': FieldValue.serverTimestamp(),
        },
      );
      batch.set(
        _db
            .collection('users')
            .doc(user.uid)
            .collection('sharedRoutes')
            .doc(linkedRouteId),
        {
          'routeId': linkedRouteId,
          'routeName': linkedRouteName,
          'ownerUid': organizerUid,
          'ownerName': organizerName,
          'passCode': code,
          'allowReshare': false,
          'expiresAt': expTs,
          'grantedAt': FieldValue.serverTimestamp(),
        },
      );
    }

    await batch.commit();
    return eventId;
  }

  Future<String> createEvent({
    required String title,
    required String description,
    required DateTime startAt,
    required String cityId,
    required double meetLat,
    required double meetLng,
    required bool amenitiesShopping,
    required bool amenitiesFuel,
    String? locationName,
    String? organizerName,
    String? linkedRouteId,
    String? linkedRouteName,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');
    final ref = _col.doc();
    final data = <String, dynamic>{
      'title': title.trim(),
      'description': description.trim(),
      'organizerUid': user.uid,
      'organizerName': organizerName?.trim().isNotEmpty == true
          ? organizerName!.trim()
          : (user.displayName ?? user.email ?? 'Organizatör'),
      'startAt': Timestamp.fromDate(startAt),
      'createdAt': FieldValue.serverTimestamp(),
      'cityId': cityId,
      'status': 'published',
      'meetLat': meetLat,
      'meetLng': meetLng,
      'amenitiesShopping': amenitiesShopping,
      'amenitiesFuel': amenitiesFuel,
      if (linkedRouteId != null && linkedRouteId.isNotEmpty)
        'linkedRouteId': linkedRouteId,
      if (linkedRouteName != null && linkedRouteName.isNotEmpty)
        'linkedRouteName': linkedRouteName,
    };
    final loc = locationName?.trim();
    if (loc != null && loc.isNotEmpty) {
      data['locationName'] = loc;
    }
    await ref.set(data);
    return ref.id;
  }

  Future<void> updateEvent({
    required String eventId,
    required String title,
    required String description,
    required DateTime startAt,
    required double meetLat,
    required double meetLng,
    required bool amenitiesShopping,
    required bool amenitiesFuel,
    String? locationName,
    String? linkedRouteId,
    String? linkedRouteName,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Oturum yok');
    final snap = await _col.doc(eventId).get();
    if (!snap.exists) throw StateError('Etkinlik bulunamadı');
    final org = snap.data()?['organizerUid'] as String?;
    if (org != uid) throw StateError('Yalnızca organizatör düzenleyebilir');
    final data = <String, dynamic>{
      'title': title.trim(),
      'description': description.trim(),
      'startAt': Timestamp.fromDate(startAt),
      'meetLat': meetLat,
      'meetLng': meetLng,
      'amenitiesShopping': amenitiesShopping,
      'amenitiesFuel': amenitiesFuel,
      'updatedAt': FieldValue.serverTimestamp(),
      'linkedRouteId': ?linkedRouteId,
      'linkedRouteName': ?linkedRouteName,
    };
    final loc = locationName?.trim();
    if (loc != null && loc.isNotEmpty) {
      data['locationName'] = loc;
    } else {
      data['locationName'] = FieldValue.delete();
    }
    await _col.doc(eventId).update(data);
  }

  Future<void> cancelEvent(String eventId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Oturum yok');
    final snap = await _col.doc(eventId).get();
    if (!snap.exists) throw StateError('Etkinlik bulunamadı');
    final org = snap.data()?['organizerUid'] as String?;
    if (org != uid) throw StateError('Yalnızca organizatör iptal edebilir');
    await _col.doc(eventId).update({
      'status': 'cancelled',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteEvent(String eventId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Oturum yok');
    final snap = await _col.doc(eventId).get();
    if (!snap.exists) throw StateError('Etkinlik bulunamadı');
    final org = snap.data()?['organizerUid'] as String?;
    if (org != uid) throw StateError('Sadece düzenleyen silebilir');
    final batch = _db.batch();
    final att = await _col.doc(eventId).collection('attendees').get();
    for (final d in att.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_col.doc(eventId));
    await batch.commit();
  }
}
