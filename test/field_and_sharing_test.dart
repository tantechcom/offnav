import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:offnav/models/course_bundle.dart';
import 'package:offnav/models/event_room.dart';
import 'package:offnav/models/route_checkpoint.dart';
import 'package:offnav/models/route_poi.dart';
import 'package:offnav/models/route_share_pass.dart';
import 'package:offnav/models/vehicle.dart';
import 'package:offnav/utils/checkpoint_utils.dart';
import 'package:offnav/utils/garage_route_compatibility.dart';

void main() {
  group('CheckpointUtils (Faz 3)', () {
    test('synthesizeFromPoints 250m aralıklı sanal checkpoint üretir', () {
      // Yaklaşık her 0.001 derece enlem ~ 111m
      final pts = List<LatLng>.generate(
        8,
        (i) => LatLng(37.700 + i * 0.001, 29.000),
      );
      final cps = CheckpointUtils.synthesizeFromPoints(pts, intervalMeters: 250);
      expect(cps.length, greaterThanOrEqualTo(3));
      expect(cps.first.pointIndex, 0);
      expect(cps.last.pointIndex, pts.length - 1);
    });

    test('splitIntoSegments startsNewSegment kopukluğunda kuş uçuşu çizgi çekmez', () {
      final pts = <LatLng>[
        const LatLng(37.700, 29.000),
        const LatLng(37.701, 29.000),
        const LatLng(37.702, 29.000),
        // Kopuk yeni etap başlangıcı (index 3)
        const LatLng(37.720, 29.020),
        const LatLng(37.721, 29.020),
      ];
      final cps = <RouteCheckpoint>[
        const RouteCheckpoint(
          id: 1,
          pointIndex: 0,
          latitude: 37.700,
          longitude: 29.000,
          isVerified: true,
        ),
        const RouteCheckpoint(
          id: 2,
          pointIndex: 3,
          latitude: 37.720,
          longitude: 29.020,
          isVerified: true,
          startsNewSegment: true,
        ),
      ];

      final segments = CheckpointUtils.splitIntoSegments(pts, cps);
      expect(segments.length, 2);
      expect(segments[0].length, 3);
      expect(segments[1].length, 2);

      // Mesafe hesabında da kopuk vadi aralığı (~2.6km) toplanmamalı (~333m olmalı)
      final distM = CheckpointUtils.distanceMetersUpToIndex(pts, 4, cps);
      expect(distM, lessThan(500));
    });
  });

  group('GarageRouteCompatibility (Faz 5)', () {
    Vehicle makeVehicle({
      required String name,
      required String tireType,
      required bool lowRange,
      required String winch,
      bool skidPlate = false,
    }) {
      return Vehicle(
        vehicleType: 'pickup',
        name: name,
        fuelType: 'Dizel',
        liftKit: true,
        tireType: tireType,
        tireSize: '285/75/R16',
        transmission: 'auto',
        lowRange: lowRange,
        diffCenter: true,
        diffRear: true,
        diffFront: false,
        comm: 'vehicle',
        winch: winch,
        skidPlate: skidPlate,
        rockSlider: false,
        compressor: true,
        hiJack: false,
        trunkItems: const [],
      );
    }

    test('Tam donanımlı araç Zor + MT + Vinç rotasında tam uyumlu çıkar', () {
      final spec = const RouteEquipmentSpec(
        difficulty: 'Zor',
        recommendedTire: 'mt',
        requiresLowRange: true,
        requiresWinch: true,
      );
      final hilux = makeVehicle(
        name: 'Hilux',
        tireType: 'mt',
        lowRange: true,
        winch: 'front',
      );
      final res = GarageRouteCompatibility.evaluateGarage(spec, [hilux]);
      expect(res.level, CompatibilityLevel.compatible);
      expect(res.warnings, isEmpty);
    });

    test('Asfalt lastikli ve vinçsiz araçta eksik donanım uyarıları üretilir', () {
      final spec = const RouteEquipmentSpec(
        difficulty: 'Zor',
        recommendedTire: 'mt',
        requiresLowRange: true,
        requiresWinch: true,
      );
      final stock = makeVehicle(
        name: 'Stock SUV',
        tireType: 'asphalt',
        lowRange: false,
        winch: 'none',
      );
      final res = GarageRouteCompatibility.evaluateGarage(spec, [stock]);
      expect(res.level, CompatibilityLevel.insufficient);
      expect(res.warnings.length, greaterThanOrEqualTo(3));
    });

    test('Etiketsiz rotada çamur POI sayısından otomatik M/T çıkarımı yapılır', () {
      final spec = RouteEquipmentSpec(
        pois: const [
          RoutePoi(latitude: 37.7, longitude: 29.0, note: 'Derin balçık', category: 'mud'),
          RoutePoi(latitude: 37.71, longitude: 29.01, note: ' Batak geçiş', category: 'mud'),
        ],
      );
      expect(spec.effectiveRecommendedTire, 'mt');
    });
  });

  group('EventPinCluster 50m Kümeleme (Faz 6)', () {
    test('50m içindeki pinleri tek kümede toplar, uzaktakini ayrı küme yapar', () {
      final d1 = const EventDraftDoc(
        id: 'd1',
        eventRoomId: 'r1',
        eventId: 'e1',
        ownerUid: 'u1',
        ownerName: 'Ali',
        leaderUid: 'L1',
        cityId: '20',
        title: 'Taslak 1',
        encodedPolyline: '',
        status: 'pending_moderation',
        routePois: [
          RoutePoi(latitude: 37.70000, longitude: 29.00000, note: 'Devrik çam', category: 'fallen_tree'),
          RoutePoi(latitude: 37.71000, longitude: 29.01000, note: 'Kamp suyu', category: 'camp_water'),
        ],
      );
      final d2 = const EventDraftDoc(
        id: 'd2',
        eventRoomId: 'r1',
        eventId: 'e1',
        ownerUid: 'u2',
        ownerName: 'Veli',
        leaderUid: 'L1',
        cityId: '20',
        title: 'Taslak 2',
        encodedPolyline: '',
        status: 'pending_moderation',
        routePois: [
          // Ali'nin ilk pinine ~12 metre mesafede -> aynı kümeye girmeli!
          RoutePoi(latitude: 37.70010, longitude: 29.00005, note: 'Ağaç yolu kapatmış', category: 'fallen_tree'),
        ],
      );

      final clusters = EventPinCluster.buildClusters([d1, d2], radiusMeters: 50.0);
      expect(clusters.length, 2);
      final multi = clusters.firstWhere((c) => c.candidates.length == 2);
      expect(multi.candidates.map((e) => e.ownerName).toSet(), {'Ali', 'Veli'});
    });
  });

  group('CourseBundle & RouteVisibility JSON (Faz 1-5)', () {
    test('Tüm yeni saha, paylaşım ve donanım alanları kayıpsız serileşir', () {
      final original = CourseBundle(
        catalogCourseId: 'user_route_123',
        name: 'Sandıras Yaylası',
        description: 'Kış çıkışı',
        encodedPolyline: '_p~iF~ps|U_ulLnnqC',
        recordingDurationSeconds: 5400,
        syncedToCloud: true,
        visibility: RouteVisibility.sharedPass,
        allowReshare: false,
        difficulty: 'Zor',
        recommendedTire: 'mt',
        requiresWinch: true,
        requiresLowRange: true,
        recordedVehicleName: 'Hilux (M/T · 4L · Vinç)',
        routePois: const [
          RoutePoi(latitude: 37.1, longitude: 28.8, note: 'Çamur', category: 'mud'),
        ],
        checkpoints: const [
          RouteCheckpoint(
            id: 1,
            pointIndex: 0,
            latitude: 37.1,
            longitude: 28.8,
            isVerified: true,
          ),
        ],
      );

      final restored = CourseBundle.fromJson(original.toJson());
      expect(restored.visibility, RouteVisibility.sharedPass);
      expect(restored.allowReshare, isFalse);
      expect(restored.difficulty, 'Zor');
      expect(restored.recommendedTire, 'mt');
      expect(restored.requiresWinch, isTrue);
      expect(restored.requiresLowRange, isTrue);
      expect(restored.recordedVehicleName, 'Hilux (M/T · 4L · Vinç)');
      expect(restored.checkpoints?.length, 1);
      expect(restored.routePois?.length, 1);
      expect(restored.recordingDurationSeconds, 5400);
    });
  });
}
