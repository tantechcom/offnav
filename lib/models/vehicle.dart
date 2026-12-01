import 'package:cloud_firestore/cloud_firestore.dart';

/// Garajda saklanan araç kapasite matrisi (Firestore ile uyumlu alan adları).
class Vehicle {
  const Vehicle({
    this.id,
    this.createdAt,
    required this.vehicleType,
    required this.name,
    required this.fuelType,
    required this.liftKit,
    required this.tireType,
    required this.tireSize,
    this.tireSizeFront = '',
    this.tireSizeRear = '',
    required this.transmission,
    required this.lowRange,
    required this.diffCenter,
    required this.diffRear,
    required this.diffFront,
    required this.comm,
    required this.winch,
    required this.skidPlate,
    required this.rockSlider,
    required this.compressor,
    required this.hiJack,
    required this.trunkItems,
  });

  /// Firestore doküman kimliği (liste/detay için; yeni kayıtta null olabilir).
  final String? id;

  final DateTime? createdAt;

  final String vehicleType;
  final String name;
  final String fuelType;
  final bool liftKit;
  final String tireType;
  final String tireSize;
  /// ATV/UTV ön lastik (örn. `21x10-12`); diğer türlerde boş.
  final String tireSizeFront;
  /// ATV/UTV arka lastik.
  final String tireSizeRear;
  final String transmission;
  final bool lowRange;
  final bool diffCenter;
  final bool diffRear;
  final bool diffFront;
  final String comm;
  final String winch;
  final bool skidPlate;
  final bool rockSlider;
  final bool compressor;
  final bool hiJack;
  final List<String> trunkItems;

  factory Vehicle.fromFirestore(String docId, Map<String, dynamic> data) {
    final ts = data['createdAt'];
    DateTime? createdAt;
    if (ts is Timestamp) createdAt = ts.toDate();

    return Vehicle(
      id: docId,
      createdAt: createdAt,
      vehicleType: data['vehicleType'] as String? ?? '',
      name: data['name'] as String? ?? '',
      fuelType: data['fuelType'] as String? ?? '',
      liftKit: data['liftKit'] as bool? ?? false,
      tireType: data['tireType'] as String? ?? '',
      tireSize: data['tireSize'] as String? ?? '',
      tireSizeFront: data['tireSizeFront'] as String? ?? '',
      tireSizeRear: data['tireSizeRear'] as String? ?? '',
      transmission: data['transmission'] as String? ?? '',
      lowRange: data['lowRange'] as bool? ?? false,
      diffCenter: data['diffCenter'] as bool? ?? false,
      diffRear: data['diffRear'] as bool? ?? false,
      diffFront: data['diffFront'] as bool? ?? false,
      comm: data['comm'] as String? ?? '',
      winch: data['winch'] as String? ?? '',
      skidPlate: data['skidPlate'] as bool? ?? false,
      rockSlider: data['rockSlider'] as bool? ?? false,
      compressor: data['compressor'] as bool? ?? false,
      hiJack: data['hiJack'] as bool? ?? false,
      trunkItems: List<String>.from(data['trunkItems'] as List? ?? const []),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'vehicleType': vehicleType,
      'name': name,
      'fuelType': fuelType,
      'liftKit': liftKit,
      'tireType': tireType,
      'tireSize': tireSize,
      'tireSizeFront': tireSizeFront,
      'tireSizeRear': tireSizeRear,
      'transmission': transmission,
      'lowRange': lowRange,
      'diffCenter': diffCenter,
      'diffRear': diffRear,
      'diffFront': diffFront,
      'comm': comm,
      'winch': winch,
      'skidPlate': skidPlate,
      'rockSlider': rockSlider,
      'compressor': compressor,
      'hiJack': hiJack,
      'trunkItems': trunkItems,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}

bool vehicleTypeIsAtvOrUtv(String vehicleType) {
  return vehicleType == 'atv' || vehicleType == 'utv';
}
