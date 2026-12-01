import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/membership_plan.dart';
import '../models/user_profile.dart';

class UserRepository {
  UserRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  static const String _masterAdminUid = '5ZYW6SJrEjV8ENkA0MyG1nYoOP22';
  static const int cityChangeCooldownDays = 30;

  Future<void> saveProfile({
    required String displayName,
    required String email,
    String? phone,
    String? cityId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');

    final ref = _db.collection('users').doc(user.uid);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final existingData = snap.data();
      final oldCity = (existingData?['cityId'] as String?)?.trim() ?? '';
      final nextCity = (cityId ?? '').trim();

      final payload = <String, dynamic>{
        'displayName': displayName,
        'email': email,
        'phone': phone ?? '',
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (nextCity.isNotEmpty) {
        final isChangingExistingCity =
            oldCity.isNotEmpty && oldCity != nextCity;
        if (isChangingExistingCity && user.uid != _masterAdminUid) {
          final lastChanged =
              (existingData?['cityChangedAt'] as Timestamp?)?.toDate();
          if (lastChanged != null) {
            final elapsed = DateTime.now().difference(lastChanged);
            if (elapsed.inDays < cityChangeCooldownDays) {
              final left = cityChangeCooldownDays - elapsed.inDays;
              throw StateError(
                'Hassas doğa rotalarını korumak amacıyla il değişikliği 30 günde bir yapılabilir '
                '(Kalan: $left gün). Farklı ildeki bir etkinliğe veya rotaya katılmak için '
                'Davet / Paylaşım Kodu kullanabilirsiniz.',
              );
            }
          }
        }
        payload['cityId'] = nextCity;
        if (oldCity != nextCity) {
          payload['cityChangedAt'] = FieldValue.serverTimestamp();
        }
      }

      if (!snap.exists) {
        payload['createdAt'] = FieldValue.serverTimestamp();
        payload['plan'] = MembershipPlan.amateur.firestoreValue;
        payload['rewardPoints'] = 0;
        payload['rewardBonusConsumed'] = true;
        payload['rewardBonusUntil'] = null;
        payload['offroadCredits'] = 0;
        tx.set(ref, payload);
      } else {
        tx.update(ref, payload);
      }
    });
  }

  Stream<UserProfile?> watchProfile() {
    final user = _auth.currentUser;
    if (user == null) return Stream.value(null);

    return _db.collection('users').doc(user.uid).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) {
        return UserProfile(
          uid: user.uid,
          email: user.email ?? '',
          displayName: user.displayName ?? '',
          plan: MembershipPlan.amateur,
          phone: null,
          cityId: null,
        );
      }
      final m = snap.data()!;
      return UserProfile(
        uid: user.uid,
        email: (m['email'] as String?) ?? user.email ?? '',
        displayName: (m['displayName'] as String?) ?? user.displayName ?? '',
        plan: membershipPlanFromFirestore(m['plan'] as String?),
        phone: (m['phone'] as String?)?.trim().isEmpty == true
            ? null
            : m['phone'] as String?,
        cityId: (m['cityId'] as String?)?.trim().isEmpty == true
            ? null
            : m['cityId'] as String?,
        cityChangedAt: (m['cityChangedAt'] as Timestamp?)?.toDate(),
        rewardPoints: (m['rewardPoints'] as num?)?.toInt() ?? 0,
        rewardBonusConsumed: m['rewardBonusConsumed'] as bool? ?? true,
        rewardBonusUntil: (m['rewardBonusUntil'] as Timestamp?)?.toDate(),
        offroadCredits: (m['offroadCredits'] as num?)?.toInt() ?? 0,
      );
    });
  }

  Future<void> addRewardPoints(int delta) async {
    if (delta <= 0) return;
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');
    final ref = _db.collection('users').doc(user.uid);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw StateError('Profil bulunamadı');
      final data = snap.data()!;
      final points = (data['rewardPoints'] as num?)?.toInt() ?? 0;
      tx.update(ref, {
        'rewardPoints': points + delta,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> redeemRewardBonus() async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');
    final ref = _db.collection('users').doc(user.uid);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw StateError('Profil bulunamadı');
      final data = snap.data()!;
      final points = (data['rewardPoints'] as num?)?.toInt() ?? 0;
      if (points < 100) {
        throw StateError('Ödül için en az 100 puan gerekli.');
      }
      final consumed = data['rewardBonusConsumed'] as bool? ?? true;
      final until = (data['rewardBonusUntil'] as Timestamp?)?.toDate();
      if (!consumed && until != null && until.isAfter(DateTime.now())) {
        throw StateError('Aktif ödül hakkın zaten var.');
      }
      tx.update(ref, {
        'rewardPoints': points - 100,
        'rewardBonusConsumed': false,
        'rewardBonusUntil': Timestamp.fromDate(
          DateTime.now().add(const Duration(hours: 24)),
        ),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> consumeRewardBonusIfNeeded({
    required int currentDownloadedCount,
    required MembershipPlan plan,
  }) async {
    if (plan != MembershipPlan.amateur) return;
    final user = _auth.currentUser;
    if (user == null) throw StateError('Oturum yok');
    final ref = _db.collection('users').doc(user.uid);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final data = snap.data()!;
      final consumed = data['rewardBonusConsumed'] as bool? ?? true;
      final until = (data['rewardBonusUntil'] as Timestamp?)?.toDate();
      if (consumed || until == null || !until.isAfter(DateTime.now())) return;
      final baseMax = plan.maxDownloadedCourses;
      if (baseMax != null && currentDownloadedCount >= baseMax) {
        tx.update(ref, {
          'rewardBonusConsumed': true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }
}
