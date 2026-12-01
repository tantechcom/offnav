import 'package:flutter/material.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../models/event_room.dart';
import '../../models/route_poi.dart';
import '../../services/event_room_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/course_route_metrics.dart';
import '../../widgets/map_type_selector_button.dart';

/// Lider Moderasyon Ekranı (`event_future_plan.md` Bölüm 4):
/// - Katılımcıların çizdiği rotaları ortalama almadan haritada farklı renklerle üst üste gösterir.
/// - Alt şeritten seçilen katılımcının rotası parlar/kalınlaşır -> "Ana Rota Olarak Belirle" ile `routes`'a çıkar.
/// - 50m çapındaki yakın pinleri "İncelenecek Küme" (Cluster) olarak gruplar; lider en doğru pini `publicPins`'e onaylar.
class LeaderMergeMapScreen extends StatefulWidget {
  const LeaderMergeMapScreen({
    super.key,
    required this.room,
  });

  final EventRoom room;

  @override
  State<LeaderMergeMapScreen> createState() => _LeaderMergeMapScreenState();
}

class _LeaderMergeMapScreenState extends State<LeaderMergeMapScreen> {
  static const _palette = <Color>[
    Color(0xFF4FC3F7),
    Color(0xFFFFB74D),
    Color(0xFF81C784),
    Color(0xFFBA68C8),
    Color(0xFFE57373),
    Color(0xFF4DB6AC),
  ];

  final _service = EventRoomService();
  GoogleMapController? _mapCtrl;
  MapType _mapType = MapType.terrain;

  String? _selectedDraftId;
  final Set<String> _resolvedCandidateKeys = <String>{};
  final List<RoutePoi> _approvedRoutePois = <RoutePoi>[];
  bool _publishing = false;

  static String _catLabel(String? c) {
    switch (c) {
      case 'fallen_tree':
        return 'Ağaç / Engel';
      case 'mud':
        return 'Çamur';
      case 'quick_risk':
        return 'Tehlike / Risk';
      case 'rocky':
        return 'Taşlık';
      case 'junction':
        return 'Kavşak / Sapak';
      case 'camp_water':
        return 'Kamp / Su';
      default:
        return 'Saha İşareti';
    }
  }

  List<LatLng> _decode(String encoded) {
    if (encoded.trim().isEmpty) return const <LatLng>[];
    return PolylinePoints.decodePolyline(encoded)
        .map((p) => LatLng(p.latitude, p.longitude))
        .toList(growable: false);
  }

  void _fitPoints(List<LatLng> pts) {
    final c = _mapCtrl;
    if (c == null || pts.isEmpty) return;
    if (pts.length == 1) {
      c.animateCamera(CameraUpdate.newLatLngZoom(pts.first, 14));
      return;
    }
    var minLat = pts.first.latitude;
    var maxLat = pts.first.latitude;
    var minLng = pts.first.longitude;
    var maxLng = pts.first.longitude;
    for (final p in pts) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    if ((maxLat - minLat).abs() < 1e-5 && (maxLng - minLng).abs() < 1e-5) {
      c.animateCamera(CameraUpdate.newLatLngZoom(pts.first, 15));
      return;
    }
    c.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(minLat, minLng),
          northeast: LatLng(maxLat, maxLng),
        ),
        64,
      ),
    );
  }

  Future<void> _openClusterSheet(EventPinCluster cluster) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        var busy = false;
        return StatefulBuilder(
          builder: (context, setModal) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.hub_outlined,
                            color: Colors.amberAccent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '50m Küme İncelemesi (${cluster.candidates.length} İşaret)',
                              style: const TextStyle(
                                color: AppColors.onDark,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '50 metre çapında işaretlenmiş aday pinleri karşılaştırın. '
                        'Onayladığınız en doğru pin "publicPins" koleksiyonuna ve ana rotaya eklenir; '
                        'kümedeki diğer taslak pinler temizlenir.',
                        style: TextStyle(
                          color: AppColors.label,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ...cluster.candidates.map((cand) {
                        final note = cand.poi.note.trim().isEmpty
                            ? '(Açıklama girilmemiş)'
                            : cand.poi.note.trim();
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.scaffold,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${cand.ownerName} · ${_catLabel(cand.poi.category)}',
                                      style: const TextStyle(
                                        color: AppColors.onDark,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  FilledButton.tonal(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            setModal(() => busy = true);
                                            try {
                                              await _service
                                                  .approveClusterCandidateToPublicPins(
                                                room: widget.room,
                                                chosen: cand,
                                              );
                                              if (mounted) {
                                                setState(() {
                                                  for (final c
                                                      in cluster.candidates) {
                                                    _resolvedCandidateKeys
                                                        .add(c.uniqueKey);
                                                  }
                                                  _approvedRoutePois
                                                      .add(cand.poi);
                                                });
                                              }
                                              if (ctx.mounted) {
                                                Navigator.pop(ctx);
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      '${cand.ownerName} pini onaylandı (publicPins).',
                                                    ),
                                                    behavior: SnackBarBehavior
                                                        .floating,
                                                  ),
                                                );
                                              }
                                            } catch (e) {
                                              if (ctx.mounted) {
                                                setModal(() => busy = false);
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text('$e'),
                                                    backgroundColor:
                                                        Colors.red.shade800,
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                    child: const Text('Onayla'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                note,
                                style: const TextStyle(
                                  color: AppColors.label,
                                  fontSize: 13,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () {
                                setState(() {
                                  for (final c in cluster.candidates) {
                                    _resolvedCandidateKeys.add(c.uniqueKey);
                                  }
                                });
                                Navigator.pop(ctx);
                              },
                        icon: const Icon(Icons.delete_sweep_outlined),
                        label: const Text('Bu kümedeki tüm pinleri yoksay'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmPublish(
    EventDraftDoc selected,
    List<EventDraftDoc> allDrafts,
    int remainingClusters,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: const Text(
          'Ana Rota Olarak Belirle',
          style: TextStyle(color: AppColors.onDark),
        ),
        content: Text(
          '"${selected.ownerName}" tarafından kaydedilen iz ana rota olarak '
          '`routes` koleksiyonunda yayınlanacak ve diğer ${allDrafts.length - 1} taslak temizlenecek.\n\n'
          '${remainingClusters > 0 ? 'Not: Henüz incelenmemiş $remainingClusters pin kümesi var; yalnızca onayladığınız (${_approvedRoutePois.length}) pinler veya seçili rotanın pinleri aktarılır.\n\n' : ''}'
          'Diğer katılımcıların kazandığı Offroad Kredileri geri alınmaz.',
          style: const TextStyle(color: AppColors.label, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Onayla & Yayınla'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _publishing = true);
    try {
      final poisToSave = _approvedRoutePois.isNotEmpty
          ? _approvedRoutePois
          : selected.routePois;
      await _service.publishSelectedPrimaryRoute(
        room: widget.room,
        selectedDraft: selected,
        allDrafts: allDrafts,
        approvedPois: poisToSave,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ana rota yayınlandı ve diğer taslaklar temizlendi!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade800,
        ),
      );
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text('Lider Moderasyon · ${widget.room.title}'),
      ),
      body: StreamBuilder<List<EventDraftDoc>>(
        stream: _service.watchDraftsForRoom(
          roomId: widget.room.id,
          leaderUid: widget.room.leaderUid,
        ),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting &&
              !snap.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }
          final drafts = snap.data ?? const <EventDraftDoc>[];
          if (drafts.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Henüz `eventDrafts` havuzuna senkronize olmuş katılımcı kaydı yok.\n'
                  'Katılımcılar internet çeken bölgeye ulaştığında kayıtları otomatik buraya düşer.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.label, height: 1.45),
                ),
              ),
            );
          }

          final selected = drafts
                  .where((d) => d.id == _selectedDraftId)
                  .firstOrNull ??
              drafts.first;
          _selectedDraftId = selected.id;

          final polylines = <Polyline>{};
          final allDecoded = <String, List<LatLng>>{};
          for (var i = 0; i < drafts.length; i++) {
            final d = drafts[i];
            final pts = _decode(d.encodedPolyline);
            allDecoded[d.id] = pts;
            if (pts.length < 2) continue;
            final isSel = d.id == selected.id;
            final baseColor = _palette[i % _palette.length];
            polylines.add(
              Polyline(
                polylineId: PolylineId(d.id),
                points: pts,
                width: isSel ? 8 : 4,
                zIndex: isSel ? 20 : 5,
                color: isSel ? baseColor : baseColor.withValues(alpha: 0.38),
                consumeTapEvents: true,
                onTap: () => setState(() => _selectedDraftId = d.id),
              ),
            );
          }

          final clusters = EventPinCluster.buildClusters(
            drafts,
            resolvedKeys: _resolvedCandidateKeys,
            radiusMeters: 50.0,
          );

          final markers = <Marker>{
            for (final cl in clusters)
              Marker(
                markerId: MarkerId(cl.clusterId),
                position: LatLng(cl.centerLat, cl.centerLng),
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  cl.candidates.length > 1
                      ? BitmapDescriptor.hueViolet
                      : BitmapDescriptor.hueOrange,
                ),
                infoWindow: InfoWindow(
                  title: cl.candidates.length > 1
                      ? 'İncelenecek 50m Küme (${cl.candidates.length} Pin)'
                      : 'İncelenecek Pin (${cl.candidates.first.ownerName})',
                  snippet: 'Karşılaştırmak ve onaylamak için dokunun',
                  onTap: () => _openClusterSheet(cl),
                ),
                onTap: () => _openClusterSheet(cl),
              ),
            for (var i = 0; i < _approvedRoutePois.length; i++)
              Marker(
                markerId: MarkerId('approved_$i'),
                position: LatLng(
                  _approvedRoutePois[i].latitude,
                  _approvedRoutePois[i].longitude,
                ),
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueGreen,
                ),
                infoWindow: InfoWindow(
                  title: 'Onaylandı · ${_catLabel(_approvedRoutePois[i].category)}',
                  snippet: _approvedRoutePois[i].note,
                ),
              ),
          };

          final initialPts = allDecoded[selected.id] ?? const <LatLng>[];
          final initialTarget = initialPts.isNotEmpty
              ? initialPts.first
              : const LatLng(39.0, 35.0);

          return Stack(
            children: [
              GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: initialTarget,
                  zoom: initialPts.isNotEmpty ? 13 : 6,
                ),
                mapType: _mapType,
                polylines: polylines,
                markers: markers,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                onMapCreated: (c) {
                  _mapCtrl = c;
                  if (initialPts.isNotEmpty) {
                    Future<void>.delayed(
                      const Duration(milliseconds: 250),
                      () => _fitPoints(initialPts),
                    );
                  }
                },
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    MapTypeSelectorButton(
                      current: _mapType,
                      onChanged: (m) => setState(() => _mapType = m),
                    ),
                    if (clusters.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        onPressed: () => _openClusterSheet(clusters.first),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.deepPurple.shade700,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.hub_outlined, size: 18),
                        label: Text('50m Kümeler (${clusters.length})'),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 16,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.card.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Katılımcı Taslakları (${drafts.length}) — İsim seçerek rotayı parlatın',
                        style: const TextStyle(
                          color: AppColors.label,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: List.generate(drafts.length, (i) {
                            final d = drafts[i];
                            final isSel = d.id == selected.id;
                            final km =
                                polylineLengthKmFromEncoded(d.encodedPolyline);
                            final color = _palette[i % _palette.length];
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                avatar: CircleAvatar(
                                  backgroundColor: color,
                                  radius: 6,
                                ),
                                label: Text(
                                  '${d.ownerName} (${km.toStringAsFixed(1)} km · ${d.routePois.length} pin)',
                                ),
                                selected: isSel,
                                selectedColor:
                                    AppColors.primary.withValues(alpha: 0.35),
                                backgroundColor: AppColors.chipIdle,
                                labelStyle: TextStyle(
                                  color: AppColors.onDark,
                                  fontWeight: isSel
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  fontSize: 12.5,
                                ),
                                onSelected: (_) {
                                  setState(() => _selectedDraftId = d.id);
                                  final pts = allDecoded[d.id];
                                  if (pts != null && pts.isNotEmpty) {
                                    _fitPoints(pts);
                                  }
                                },
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _publishing
                            ? null
                            : () => _confirmPublish(
                                  selected,
                                  drafts,
                                  clusters.length,
                                ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: _publishing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline),
                        label: Text(
                          '${selected.ownerName} İzi -> Ana Rota Olarak Belirle',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
