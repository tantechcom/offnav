import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'garage_limit_exception.dart';
import '../models/membership_plan.dart';
import '../models/vehicle.dart';

class VehicleRepository {
  VehicleRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  /// Giriş yapan kullanıcının araçlarını dinler.
  Stream<List<Vehicle>> watchMyVehicles() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(const []);

    return _db
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => Vehicle.fromFirestore(d.id, d.data()))
          .toList();
      list.sort((a, b) {
        final ta = a.createdAt;
        final tb = b.createdAt;
        if (ta == null && tb == null) return 0;
        if (ta == null) return 1;
        if (tb == null) return -1;
        return tb.compareTo(ta);
      });
      return list;
    });
  }

  /// `users/{uid}/vehicles` altına yeni araç ekler.
  Future<String> addVehicle(Vehicle vehicle) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw StateError('Oturum yok; önce giriş gerekir.');
    }
    await _assertCanAddVehicle(uid);
    final ref = await _db
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .add(vehicle.toFirestore());
    return ref.id;
  }

  Future<void> _assertCanAddVehicle(String uid) async {
    final userSnap = await _db.collection('users').doc(uid).get();
    final plan = membershipPlanFromFirestore(userSnap.data()?['plan'] as String?);
    final max = plan.maxGarageVehicles;
    if (max == null) return;

    final snap = await _db.collection('users').doc(uid).collection('vehicles').get();
    final n = snap.docs.length;
    if (n >= max) {
      throw GarageLimitReachedException(
        plan: plan,
        maxVehicles: max,
        currentCount: n,
      );
    }
  }

  Future<void> updateVehicle(String vehicleId, Vehicle vehicle) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw StateError('Oturum yok; önce giriş gerekir.');
    }
    await _db
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .doc(vehicleId)
        .update(vehicle.toFirestore());
  }

  Future<void> deleteVehicle(String vehicleId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw StateError('Oturum yok; önce giriş gerekir.');
    }
    await _db
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .doc(vehicleId)
        .delete();
  }
}
