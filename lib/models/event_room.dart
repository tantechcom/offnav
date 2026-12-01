import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

import 'route_checkpoint.dart';
import 'route_poi.dart';

/// Firestore `eventRooms/{roomId}` — Grup etkinlik kayıt odası ve 6 haneli lobi.
class EventRoom {
  const EventRoom({
    required this.id,
    required this.title,
    required this.joinCode,
    required this.leaderUid,
    required this.leaderName,
    required this.cityId,
    required this.state,
    required this.memberUids,
    required this.memberNames,
    required this.createdAt,
    this.linkedEventId,
    this.publishedRouteId,
  });

  final String id;
  final String title;
  final String joinCode;
  final String leaderUid;
  final String leaderName;
  final String cityId;
  /// `open` | `recording` | `awaiting_merge` | `closed`
  final String state;
  final List<String> memberUids;
  final Map<String, String> memberNames;
  final DateTime createdAt;
  final String? linkedEventId;
  final String? publishedRouteId;

  bool get isClosed => state == 'closed';

  factory EventRoom.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    final rawMembers = m['memberUids'];
    final members = rawMembers is List
        ? rawMembers.map((e) => '$e').toList()
        : const <String>[];
    final rawNames = m['memberNames'];
    final names = <String, String>{};
    if (rawNames is Map) {
      for (final entry in rawNames.entries) {
        names['${entry.key}'] = '${entry.value}';
      }
    }
    return EventRoom(
      id: doc.id,
      title: m['title'] as String? ?? 'Konvoy Etkinliği',
      joinCode: m['joinCode'] as String? ?? '',
      leaderUid: m['leaderUid'] as String? ?? '',
      leaderName: m['leaderName'] as String? ?? 'Lider',
      cityId: m['cityId'] as String? ?? '',
      state: m['state'] as String? ?? 'open',
      memberUids: members,
      memberNames: names,
      createdAt: (m['createdAt'] as Timestamp?)?.toDate() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      linkedEventId: m['linkedEventId'] as String?,
      publishedRouteId: m['publishedRouteId'] as String?,
    );
  }
}

/// Firestore `eventDrafts/{draftId}` — Katılımcıların senkronize ettiği ham grup kayıt taslağı.
class EventDraftDoc {
  const EventDraftDoc({
    required this.id,
    required this.eventRoomId,
    required this.eventId,
    required this.ownerUid,
    required this.ownerName,
    required this.leaderUid,
    required this.cityId,
    required this.title,
    required this.encodedPolyline,
    required this.status,
    this.description,
    this.routePois = const <RoutePoi>[],
    this.checkpoints = const <RouteCheckpoint>[],
    this.recordingDurationSeconds,
    this.difficulty,
    this.recommendedTire,
    this.requiresWinch = false,
    this.requiresLowRange = false,
    this.recordedVehicleName,
    this.visibility = 'public',
    this.groupId = '',
    this.createdAt,
  });

  final String id;
  final String eventRoomId;
  final String eventId;
  final String ownerUid;
  final String ownerName;
  final String leaderUid;
  final String cityId;
  final String title;
  final String? description;
  final String encodedPolyline;
  final List<RoutePoi> routePois;
  final List<RouteCheckpoint> checkpoints;
  final int? recordingDurationSeconds;
  final String? difficulty;
  final String? recommendedTire;
  final bool requiresWinch;
  final bool requiresLowRange;
  final String? recordedVehicleName;
  /// `pending_moderation` | `merged_primary` | `discarded`
  final String status;
  /// Sosyal & topluluk tohum alanları (`event_future_plan.md`)
  final String visibility;
  final String groupId;
  final DateTime? createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'eventRoomId': eventRoomId,
        'eventId': eventId,
        'ownerUid': ownerUid,
        'ownerName': ownerName,
        'leaderUid': leaderUid,
        'cityId': cityId,
        'title': title,
        'description': description,
        'encodedPolyline': encodedPolyline,
        'routePois': routePois.map((e) => e.toJson()).toList(),
        'checkpoints': checkpoints.map((e) => e.toJson()).toList(),
        'recordingDurationSeconds': recordingDurationSeconds,
        'difficulty': difficulty,
        'recommendedTire': recommendedTire,
        'requiresWinch': requiresWinch,
        'requiresLowRange': requiresLowRange,
        'recordedVehicleName': recordedVehicleName,
        'status': status,
        'visibility': visibility,
        'groupId': groupId,
      };

  factory EventDraftDoc.fromJson(Map<String, dynamic> m) {
    final pois = <RoutePoi>[];
    if (m['routePois'] is List) {
      for (final e in m['routePois'] as List) {
        if (e is Map) pois.add(RoutePoi.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    final cps = <RouteCheckpoint>[];
    if (m['checkpoints'] is List) {
      for (final e in m['checkpoints'] as List) {
        if (e is Map) {
          cps.add(RouteCheckpoint.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }
    return EventDraftDoc(
      id: m['id'] as String? ?? '',
      eventRoomId: m['eventRoomId'] as String? ?? '',
      eventId: m['eventId'] as String? ?? '',
      ownerUid: m['ownerUid'] as String? ?? '',
      ownerName: m['ownerName'] as String? ?? 'Katılımcı',
      leaderUid: m['leaderUid'] as String? ?? '',
      cityId: m['cityId'] as String? ?? '',
      title: m['title'] as String? ?? 'Etkinlik Taslağı',
      description: m['description'] as String?,
      encodedPolyline: m['encodedPolyline'] as String? ?? '',
      routePois: pois,
      checkpoints: cps,
      recordingDurationSeconds: (m['recordingDurationSeconds'] as num?)?.toInt(),
      difficulty: m['difficulty'] as String?,
      recommendedTire: m['recommendedTire'] as String?,
      requiresWinch: m['requiresWinch'] as bool? ?? false,
      requiresLowRange: m['requiresLowRange'] as bool? ?? false,
      recordedVehicleName: m['recordedVehicleName'] as String?,
      status: m['status'] as String? ?? 'pending_moderation',
      visibility: m['visibility'] as String? ?? 'public',
      groupId: m['groupId'] as String? ?? '',
    );
  }

  factory EventDraftDoc.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    return EventDraftDoc.fromJson({
      ...m,
      'id': doc.id,
    });
  }
}

/// Bir taslak içindeki tekil katılımcı saha işareti adayı.
class CandidateEventPin {
  const CandidateEventPin({
    required this.draftId,
    required this.ownerUid,
    required this.ownerName,
    required this.poiIndex,
    required this.poi,
  });

  final String draftId;
  final String ownerUid;
  final String ownerName;
  final int poiIndex;
  final RoutePoi poi;

  String get uniqueKey => '${draftId}_$poiIndex';
}

/// 50 metre çapındaki yakın katılımcı pinlerinin oluşturduğu "İncelenecek Küme".
class EventPinCluster {
  const EventPinCluster({
    required this.clusterId,
    required this.centerLat,
    required this.centerLng,
    required this.candidates,
  });

  final String clusterId;
  final double centerLat;
  final double centerLng;
  final List<CandidateEventPin> candidates;

  /// `drafts` içindeki tüm saha işaretlerini 50 metre yarıçaplı kümelere ayırır.
  static List<EventPinCluster> buildClusters(
    List<EventDraftDoc> drafts, {
    Set<String> resolvedKeys = const <String>{},
    double radiusMeters = 50.0,
  }) {
    final all = <CandidateEventPin>[];
    for (final d in drafts) {
      for (var i = 0; i < d.routePois.length; i++) {
        final c = CandidateEventPin(
          draftId: d.id,
          ownerUid: d.ownerUid,
          ownerName: d.ownerName,
          poiIndex: i,
          poi: d.routePois[i],
        );
        if (!resolvedKeys.contains(c.uniqueKey)) {
          all.add(c);
        }
      }
    }

    final visited = List<bool>.filled(all.length, false);
    final clusters = <EventPinCluster>[];

    for (var i = 0; i < all.length; i++) {
      if (visited[i]) continue;
      visited[i] = true;
      final group = <CandidateEventPin>[all[i]];
      final seed = all[i].poi;

      for (var j = i + 1; j < all.length; j++) {
        if (visited[j]) continue;
        final other = all[j].poi;
        final dist = Geolocator.distanceBetween(
          seed.latitude,
          seed.longitude,
          other.latitude,
          other.longitude,
        );
        if (dist <= radiusMeters) {
          visited[j] = true;
          group.add(all[j]);
        }
      }

      final avgLat =
          group.map((e) => e.poi.latitude).reduce((a, b) => a + b) /
              group.length;
      final avgLng =
          group.map((e) => e.poi.longitude).reduce((a, b) => a + b) /
              group.length;

      clusters.add(
        EventPinCluster(
          clusterId: 'cluster_${i}_${group.first.uniqueKey}',
          centerLat: avgLat,
          centerLng: avgLng,
          candidates: group,
        ),
      );
    }

    return clusters;
  }
}
