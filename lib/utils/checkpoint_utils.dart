import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../models/route_checkpoint.dart';

/// Eski veya yeni rota izleri için checkpoint üretimi, doğrulaması ve segment ayrımı.
abstract final class CheckpointUtils {
  static const double defaultAutoIntervalMeters = 250.0;

  /// Ham iz noktalarından her [intervalMeters] mesafede bir sanal checkpoint üretir.
  /// Eski (checkpoint içermeyen) rotaların geriye dönük düzenlenebilmesini sağlar.
  static List<RouteCheckpoint> synthesizeFromPoints(
    List<LatLng> points, {
    double intervalMeters = defaultAutoIntervalMeters,
  }) {
    if (points.isEmpty) return const [];
    final out = <RouteCheckpoint>[
      RouteCheckpoint(
        id: 1,
        pointIndex: 0,
        latitude: points.first.latitude,
        longitude: points.first.longitude,
        isVerified: true,
        label: 'Başlangıç',
      ),
    ];
    if (points.length == 1) return out;

    var distSinceLastCp = 0.0;
    var nextId = 2;
    for (var i = 1; i < points.length; i++) {
      distSinceLastCp += Geolocator.distanceBetween(
        points[i - 1].latitude,
        points[i - 1].longitude,
        points[i].latitude,
        points[i].longitude,
      );
      if (distSinceLastCp >= intervalMeters) {
        out.add(
          RouteCheckpoint(
            id: nextId++,
            pointIndex: i,
            latitude: points[i].latitude,
            longitude: points[i].longitude,
            label: 'Otomatik',
          ),
        );
        distSinceLastCp = 0.0;
      }
    }

    final lastIdx = points.length - 1;
    if (out.last.pointIndex != lastIdx && distSinceLastCp >= 40.0) {
      out.add(
        RouteCheckpoint(
          id: nextId,
          pointIndex: lastIdx,
          latitude: points.last.latitude,
          longitude: points.last.longitude,
          label: 'Son nokta',
        ),
      );
    }
    return out;
  }

  /// Kayıtlı checkpoint listesini mevcut `points` sınırlarına göre temizler ve numaralandırır;
  /// boşsa otomatik üretir.
  static List<RouteCheckpoint> normalizeForPoints(
    List<LatLng> points,
    List<RouteCheckpoint>? existing,
  ) {
    if (points.isEmpty) return const [];
    if (existing == null || existing.isEmpty) {
      return synthesizeFromPoints(points);
    }
    final valid = existing
        .where((c) => c.pointIndex >= 0 && c.pointIndex < points.length)
        .toList()
      ..sort((a, b) => a.pointIndex.compareTo(b.pointIndex));
    if (valid.isEmpty) {
      return synthesizeFromPoints(points);
    }
    final deduped = <RouteCheckpoint>[];
    for (final c in valid) {
      if (deduped.isNotEmpty && deduped.last.pointIndex == c.pointIndex) {
        // Doğrulanmış veya segment başlatan bayrağı koru.
        final prev = deduped.last;
        deduped[deduped.length - 1] = c.copyWith(
          isVerified: prev.isVerified || c.isVerified,
          startsNewSegment: prev.startsNewSegment || c.startsNewSegment,
        );
      } else {
        deduped.add(c);
      }
    }
    if (deduped.first.pointIndex != 0) {
      deduped.insert(
        0,
        RouteCheckpoint(
          id: 1,
          pointIndex: 0,
          latitude: points.first.latitude,
          longitude: points.first.longitude,
          isVerified: true,
          label: 'Başlangıç',
        ),
      );
    }
    return [
      for (var i = 0; i < deduped.length; i++)
        deduped[i].copyWith(
          id: i + 1,
          latitude: points[deduped[i].pointIndex].latitude,
          longitude: points[deduped[i].pointIndex].longitude,
        ),
    ];
  }

  /// `startsNewSegment == true` olan checkpoint sınırlarında izi ayrı alt segmentlere böler.
  /// Böylece kopukluklarda vadi/dağ üstünden hayali düz çizgi çekilmez.
  static List<List<LatLng>> splitIntoSegments(
    List<LatLng> points,
    List<RouteCheckpoint>? checkpoints,
  ) {
    if (points.length < 2) return const [];
    if (checkpoints == null || checkpoints.isEmpty) {
      return [points];
    }
    final breaks = checkpoints
        .where((c) => c.startsNewSegment && c.pointIndex > 0 && c.pointIndex < points.length)
        .map((c) => c.pointIndex)
        .toSet()
        .toList()
      ..sort();
    if (breaks.isEmpty) return [points];

    final segments = <List<LatLng>>[];
    var start = 0;
    for (final brk in breaks) {
      if (brk - start >= 2) {
        segments.add(points.sublist(start, brk));
      }
      start = brk;
    }
    if (points.length - start >= 2) {
      segments.add(points.sublist(start));
    }
    return segments;
  }

  /// Segment kopukluklarını atlayarak verilen `targetPointIndex` noktasına kadarki gerçek sürüş mesafesi (m).
  static double distanceMetersUpToIndex(
    List<LatLng> points,
    int targetPointIndex,
    List<RouteCheckpoint>? checkpoints,
  ) {
    if (points.length < 2 || targetPointIndex <= 0) return 0;
    final limit = targetPointIndex.clamp(0, points.length - 1);
    final breakIndices = <int>{
      if (checkpoints != null)
        for (final c in checkpoints)
          if (c.startsNewSegment) c.pointIndex,
    };
    var sum = 0.0;
    for (var i = 1; i <= limit; i++) {
      if (breakIndices.contains(i)) continue;
      sum += Geolocator.distanceBetween(
        points[i - 1].latitude,
        points[i - 1].longitude,
        points[i].latitude,
        points[i].longitude,
      );
    }
    return sum;
  }
}
