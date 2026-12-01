import 'dart:convert';
import 'dart:io';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../models/route_checkpoint.dart';
import '../models/route_poi.dart';

/// Kayıt esnasında her checkpoint'te diske yazılan kesinti/çökme kurtarma taslağı.
class ActiveRecordingDraft {
  const ActiveRecordingDraft({
    required this.draftRouteId,
    required this.trackPoints,
    required this.pois,
    required this.checkpoints,
    required this.accumulatedActiveSeconds,
    required this.updatedAtMs,
    this.extendingCourseId,
    this.extendingRouteName,
    this.extendingRouteDescription,
  });

  final String draftRouteId;
  final List<LatLng> trackPoints;
  final List<RoutePoi> pois;
  final List<RouteCheckpoint> checkpoints;
  final int accumulatedActiveSeconds;
  final int updatedAtMs;

  /// Mevcut kayıtlı bir rotanın üstüne devam ediliyorsa o rotanın kimliği.
  final String? extendingCourseId;
  final String? extendingRouteName;
  final String? extendingRouteDescription;

  DateTime get updatedAt => DateTime.fromMillisecondsSinceEpoch(updatedAtMs);

  Map<String, dynamic> toJson() => {
        'draftRouteId': draftRouteId,
        'trackPoints': [
          for (final p in trackPoints) [p.latitude, p.longitude],
        ],
        'pois': [for (final p in pois) p.toJson()],
        'checkpoints': [for (final c in checkpoints) c.toJson()],
        'accumulatedActiveSeconds': accumulatedActiveSeconds,
        'updatedAtMs': updatedAtMs,
        if (extendingCourseId != null) 'extendingCourseId': extendingCourseId,
        if (extendingRouteName != null)
          'extendingRouteName': extendingRouteName,
        if (extendingRouteDescription != null)
          'extendingRouteDescription': extendingRouteDescription,
      };

  factory ActiveRecordingDraft.fromJson(Map<String, dynamic> m) {
    final pts = <LatLng>[];
    final rawPts = m['trackPoints'];
    if (rawPts is List) {
      for (final item in rawPts) {
        if (item is List && item.length >= 2) {
          pts.add(
            LatLng(
              (item[0] as num).toDouble(),
              (item[1] as num).toDouble(),
            ),
          );
        }
      }
    }
    final pois = <RoutePoi>[];
    final rawPois = m['pois'];
    if (rawPois is List) {
      for (final e in rawPois) {
        if (e is Map) pois.add(RoutePoi.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    final cps = <RouteCheckpoint>[];
    final rawCps = m['checkpoints'];
    if (rawCps is List) {
      for (final e in rawCps) {
        if (e is Map) {
          cps.add(RouteCheckpoint.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }
    return ActiveRecordingDraft(
      draftRouteId: m['draftRouteId'] as String? ??
          'user_route_${DateTime.now().millisecondsSinceEpoch}',
      trackPoints: pts,
      pois: pois,
      checkpoints: cps,
      accumulatedActiveSeconds:
          (m['accumulatedActiveSeconds'] as num?)?.toInt() ?? 0,
      updatedAtMs: (m['updatedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      extendingCourseId: m['extendingCourseId'] as String?,
      extendingRouteName: m['extendingRouteName'] as String?,
      extendingRouteDescription: m['extendingRouteDescription'] as String?,
    );
  }
}

abstract final class RecordingDraftStore {
  static const _draftFileName = '_active_recording_draft.json';

  static Future<File> _draftFile(String uid) async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory('${root.path}/offnav_course_bundles/$uid');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}/$_draftFileName');
  }

  static Future<void> writeDraft(
    String uid,
    ActiveRecordingDraft draft,
  ) async {
    if (uid.isEmpty || draft.trackPoints.isEmpty) return;
    try {
      final f = await _draftFile(uid);
      await f.writeAsString(jsonEncode(draft.toJson()));
    } catch (_) {}
  }

  static Future<ActiveRecordingDraft?> readDraft(String uid) async {
    if (uid.isEmpty) return null;
    try {
      final f = await _draftFile(uid);
      if (!await f.exists()) return null;
      final map = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final draft = ActiveRecordingDraft.fromJson(map);
      if (draft.trackPoints.isEmpty) return null;
      return draft;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearDraft(String uid) async {
    if (uid.isEmpty) return;
    try {
      final f = await _draftFile(uid);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }
}
