import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../data/user_course_repository.dart';
import '../../models/course_bundle.dart';
import '../../models/route_checkpoint.dart';
import '../../models/route_poi.dart';
import '../../models/route_share_pass.dart';
import '../../services/course_local_store.dart';
import '../../services/route_sync_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/checkpoint_utils.dart';
import '../../utils/encoded_polyline.dart';
import '../../widgets/route_polyline_preview.dart';
import '../../widgets/route_share_sheets.dart';
import 'route_create_screen.dart';

/// Yerel kayıtlı kullanıcı rotası: başlık, açıklama, checkpoint budama,
/// saha işaretleri ve mevcut rotanın üstüne kayda devam etme ekranı.
class LocalRouteEditScreen extends StatefulWidget {
  const LocalRouteEditScreen({
    super.key,
    required this.uid,
    required this.initialBundle,
  });

  final String uid;
  final CourseBundle initialBundle;

  @override
  State<LocalRouteEditScreen> createState() => _LocalRouteEditScreenState();
}

class _LocalRouteEditScreenState extends State<LocalRouteEditScreen> {
  late TextEditingController _nameCtrl;
  late TextEditingController _descCtrl;
  late List<RoutePoi> _pois;
  late List<LatLng> _originalPoints;
  late List<RouteCheckpoint> _originalCheckpoints;
  late List<LatLng> _points;
  late List<RouteCheckpoint> _checkpoints;
  late String _visibility;
  late String _difficulty;
  String? _recommendedTire;
  bool _requiresWinch = false;
  bool _requiresLowRange = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final b = widget.initialBundle;
    _nameCtrl = TextEditingController(text: b.name);
    _descCtrl = TextEditingController(text: (b.description ?? '').trim());
    _pois = List<RoutePoi>.from(b.routePois ?? const <RoutePoi>[]);
    _visibility = b.visibility.isEmpty ? RouteVisibility.city : b.visibility;
    _difficulty = b.difficulty ?? 'Orta';
    _recommendedTire = b.recommendedTire;
    _requiresWinch = b.requiresWinch;
    _requiresLowRange = b.requiresLowRange;

    if (b.hasPolyline) {
      final decoded = PolylinePoints.decodePolyline(b.encodedPolyline!);
      _originalPoints = decoded
          .map((p) => LatLng(p.latitude, p.longitude))
          .toList(growable: false);
    } else {
      _originalPoints = const [];
    }
    _originalCheckpoints = CheckpointUtils.normalizeForPoints(
      _originalPoints,
      b.checkpoints,
    );
    _points = List<LatLng>.from(_originalPoints);
    _checkpoints = List<RouteCheckpoint>.from(_originalCheckpoints);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool err = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: err ? Colors.red.shade800 : null,
      ),
    );
  }

  void _trimLastCheckpoint() {
    if (_checkpoints.length <= 1) return;
    final targetCp = _checkpoints[_checkpoints.length - 2];
    final cutIdx = targetCp.pointIndex.clamp(0, _points.length - 1);
    setState(() {
      _points = _points.sublist(0, cutIdx + 1);
      _checkpoints = _checkpoints.sublist(0, _checkpoints.length - 1);
      _pois.removeWhere((poi) {
        var minD = double.infinity;
        for (final tp in _points) {
          final d = Geolocator.distanceBetween(
            poi.latitude,
            poi.longitude,
            tp.latitude,
            tp.longitude,
          );
          if (d < minD) minD = d;
        }
        return minD > 120.0;
      });
    });
  }

  void _resetTrim() {
    setState(() {
      _points = List<LatLng>.from(_originalPoints);
      _checkpoints = List<RouteCheckpoint>.from(_originalCheckpoints);
      _pois = List<RoutePoi>.from(
        widget.initialBundle.routePois ?? const <RoutePoi>[],
      );
    });
  }

  CourseBundle _buildWorkingBundle() {
    final b0 = widget.initialBundle;
    final name = _nameCtrl.text.trim().isEmpty ? b0.name : _nameCtrl.text.trim();
    final d = _descCtrl.text.trim();
    final description = d.isEmpty ? b0.description : d;
    final encoded =
        _points.length >= 2 ? encodePolyline(_points) : b0.encodedPolyline;

    double? cLat = b0.centerLat;
    double? cLng = b0.centerLng;
    if (_points.isNotEmpty) {
      cLat =
          _points.map((e) => e.latitude).reduce((a, b) => a + b) / _points.length;
      cLng = _points.map((e) => e.longitude).reduce((a, b) => a + b) /
          _points.length;
    }

    return CourseBundle(
      catalogCourseId: b0.catalogCourseId,
      name: name,
      description: description,
      encodedPolyline: encoded,
      centerLat: cLat,
      centerLng: cLng,
      defaultZoom: b0.defaultZoom,
      routePois: _pois.isEmpty ? null : List<RoutePoi>.from(_pois),
      checkpoints:
          _checkpoints.isEmpty ? null : List<RouteCheckpoint>.from(_checkpoints),
      recordingDurationSeconds: b0.recordingDurationSeconds,
      syncedToCloud: false,
      visibility: _visibility,
      difficulty: _difficulty,
      recommendedTire: _recommendedTire,
      requiresWinch: _requiresWinch,
      requiresLowRange: _requiresLowRange,
      recordedVehicleName: b0.recordedVehicleName,
    );
  }

  Future<void> _continueRecordingOnMap() async {
    final working = _buildWorkingBundle();
    final res = await Navigator.of(context).push<CourseBundle?>(
      MaterialPageRoute(
        builder: (_) => RouteCreateScreen(initialExtendBundle: working),
      ),
    );
    if (res != null && mounted) {
      Navigator.of(context).pop(res);
    }
  }

  Future<void> _editPoi(int index) async {
    final poi = _pois[index];
    String? category = poi.category;
    final noteCtrl = TextEditingController(text: poi.note);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: StatefulBuilder(
            builder: (context, setModal) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'İşaret',
                    style: TextStyle(
                      color: AppColors.onDark,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _catChip('Ağaç / engel', 'fallen_tree', category, setModal,
                          (v) => category = v),
                      _catChip('Çamur', 'mud', category, setModal,
                          (v) => category = v),
                      _catChip('Tehlike', 'quick_risk', category, setModal,
                          (v) => category = v),
                      _catChip('Taşlık', 'rocky', category, setModal,
                          (v) => category = v),
                      _catChip('Kavşak / sapak', 'junction', category, setModal,
                          (v) => category = v),
                      _catChip('Kamp / su', 'camp_water', category, setModal,
                          (v) => category = v),
                      _catChip('Diğer', 'other', category, setModal,
                          (v) => category = v),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    style: const TextStyle(color: AppColors.onDark),
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Açıklama',
                      labelStyle: TextStyle(color: AppColors.label),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('İptal'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Kaydet'),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        );
      },
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (ok != true || !mounted) return;
    final cat = category ?? 'other';
    setState(() {
      _pois[index] = RoutePoi(
        latitude: poi.latitude,
        longitude: poi.longitude,
        note: note,
        category: cat,
      );
    });
  }

  static Widget _catChip(
    String label,
    String value,
    String? selected,
    void Function(void Function()) setModal,
    void Function(String) onPick,
  ) {
    final sel = selected == value;
    return FilterChip(
      label: Text(label),
      selected: sel,
      onSelected: (_) {
        setModal(() => onPick(value));
      },
    );
  }

  static String _categoryLabelTr(String? c) {
    switch (c) {
      case 'fallen_tree':
        return 'Ağaç / engel';
      case 'mud':
        return 'Çamur';
      case 'quick_risk':
        return 'Tehlike';
      case 'rocky':
        return 'Taşlık';
      case 'junction':
        return 'Kavşak / sapak';
      case 'camp_water':
        return 'Kamp / su';
      default:
        return 'Diğer';
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _snack('Rota adı gerekli.', err: true);
      return;
    }
    final updated = _buildWorkingBundle();

    setState(() => _busy = true);
    try {
      await CourseLocalStore.writeBundle(widget.uid, updated);
      var synced = false;
      try {
        await RouteSyncService().syncRecordedBundle(
          updated,
          timeout: const Duration(milliseconds: 2500),
        );
        await UserCourseRepository()
            .updateMyCourseMetadataByCatalogCourseId(
              catalogCourseId: updated.catalogCourseId,
              name: updated.name,
              description: updated.description,
            )
            .timeout(const Duration(milliseconds: 2000));
        synced = true;
      } catch (_) {
        unawaited(RouteSyncService().syncPendingRoutesSilently());
      }
      if (!mounted) return;
      _snack(
        synced
            ? 'Rota güncellendi ve bulutla eşitlendi.'
            : 'Rota cihazda güncellendi; internet bağlantısında buluta yansıyacak.',
      );
      Navigator.of(context).pop(
        synced ? updated.copyWith(syncedToCloud: true) : updated,
      );
    } catch (e) {
      if (mounted) _snack('$e', err: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.initialBundle;
    final previewEncoded =
        _points.length >= 2 ? encodePolyline(_points) : b.encodedPolyline;
    final km = _points.length >= 2
        ? CheckpointUtils.distanceMetersUpToIndex(
              _points,
              _points.length - 1,
              _checkpoints,
            ) /
            1000.0
        : 0.0;
    final trimmedCount = _originalCheckpoints.length - _checkpoints.length;

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Rotayı düzenle'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _save,
            child: Text(
              'Kaydet',
              style: TextStyle(
                color: _busy ? Colors.white54 : Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          RoutePolylinePreview(
            encodedPolyline: previewEncoded,
            height: 150,
            borderRadius: 14,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.flag_circle_outlined,
                      color: AppColors.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Checkpoint & Kayda Devam (${_checkpoints.length} CP · ${km.toStringAsFixed(2)} km)',
                        style: const TextStyle(
                          color: AppColors.onDark,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  trimmedCount > 0
                      ? 'Sondan $trimmedCount hatalı checkpoint budandı. Kaydet ile kalıcı yapabilir veya buradan kayda devam edebilirsiniz.'
                      : 'Rotanın sonundaki hatalı sapağı checkpoint bazlı budayabilir veya arazide bu rotanın üstüne kayda devam edebilirsiniz.',
                  style: const TextStyle(
                    color: AppColors.label,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            !_busy && _checkpoints.length > 1 ? _trimLastCheckpoint : null,
                        icon: const Icon(Icons.backspace_outlined, size: 17),
                        label: const Text('Son CP’yi sil'),
                      ),
                    ),
                    if (trimmedCount > 0) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: _busy ? null : _resetTrim,
                        child: const Text('Geri al'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : _continueRecordingOnMap,
                  icon: const Icon(Icons.add_road_rounded),
                  label: const Text('Haritada kayda devam et / ekle'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => RouteShareOwnerSheet.show(
                            context,
                            _buildWorkingBundle(),
                          ),
                  icon: const Icon(Icons.confirmation_number_outlined),
                  label: const Text('Uygulama İçi Paylaşım Bileti Üret'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Görünürlük & Doğa Koruma',
                  style: TextStyle(
                    color: AppColors.onDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final v in const [
                      RouteVisibility.city,
                      RouteVisibility.privateOnly,
                      RouteVisibility.sharedPass,
                    ])
                      ChoiceChip(
                        label: Text(RouteVisibility.label(v)),
                        selected: _visibility == v,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.chipIdle,
                        labelStyle: TextStyle(
                          color:
                              _visibility == v ? Colors.white : AppColors.onDark,
                          fontSize: 12,
                          fontWeight: _visibility == v
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        onSelected: (_) => setState(() => _visibility = v),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  RouteVisibility.subtitle(_visibility),
                  style: const TextStyle(
                    color: AppColors.label,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
                const Divider(height: 22),
                const Text(
                  'Zorluk & Garaj Donanım Uyumu',
                  style: TextStyle(
                    color: AppColors.onDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final d in const ['Kolay', 'Orta', 'Zor', 'Ekstrem'])
                      ChoiceChip(
                        label: Text(d),
                        selected: _difficulty == d,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.chipIdle,
                        labelStyle: TextStyle(
                          color:
                              _difficulty == d ? Colors.white : AppColors.onDark,
                          fontSize: 12,
                        ),
                        onSelected: (_) => setState(() => _difficulty = d),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final entry in const <(String?, String)>[
                      (null, 'Farketmez'),
                      ('at', 'A/T+'),
                      ('mt', 'M/T+'),
                      ('extreme', 'Extreme'),
                    ])
                      ChoiceChip(
                        label: Text(entry.$2),
                        selected: _recommendedTire == entry.$1,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.chipIdle,
                        labelStyle: TextStyle(
                          color: _recommendedTire == entry.$1
                              ? Colors.white
                              : AppColors.onDark,
                          fontSize: 12,
                        ),
                        onSelected: (_) =>
                            setState(() => _recommendedTire = entry.$1),
                      ),
                    FilterChip(
                      label: const Text('4L Ağır Devir'),
                      selected: _requiresLowRange,
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.chipIdle,
                      labelStyle: TextStyle(
                        color:
                            _requiresLowRange ? Colors.white : AppColors.onDark,
                        fontSize: 12,
                      ),
                      onSelected: (v) => setState(() => _requiresLowRange = v),
                    ),
                    FilterChip(
                      label: const Text('Vinç Önerilir'),
                      selected: _requiresWinch,
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.chipIdle,
                      labelStyle: TextStyle(
                        color:
                            _requiresWinch ? Colors.white : AppColors.onDark,
                        fontSize: 12,
                      ),
                      onSelected: (v) => setState(() => _requiresWinch = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _nameCtrl,
            style: const TextStyle(color: AppColors.onDark),
            decoration: const InputDecoration(
              labelText: 'Rota adı',
              labelStyle: TextStyle(color: AppColors.label),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _descCtrl,
            style: const TextStyle(color: AppColors.onDark),
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Açıklama',
              alignLabelWithHint: true,
              labelStyle: TextStyle(color: AppColors.label),
              hintText: 'Arazi notların; kayıt özeti otomatik eklenebilir.',
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Saha işaretleri',
            style: TextStyle(
              color: AppColors.onDark,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _pois.isEmpty
                ? 'Bu rotada düzenlenecek işaret yok.'
                : '${_pois.length} işaret — dokunarak not ve kategori değiştir.',
            style: TextStyle(
              color: AppColors.label.withValues(alpha: 0.95),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 12),
          ...List.generate(_pois.length, (i) {
            final p = _pois[i];
            return Card(
              color: AppColors.card,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  _categoryLabelTr(p.category),
                  style: const TextStyle(
                    color: AppColors.onDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  p.note.isEmpty ? 'Not yok' : p.note,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.label, fontSize: 13),
                ),
                trailing: const Icon(
                  Icons.edit_outlined,
                  color: AppColors.label,
                ),
                onTap: _busy ? null : () => _editPoi(i),
              ),
            );
          }),
          const SizedBox(height: 24),
          Text(
            'Kimlik: ${b.catalogCourseId}',
            style: TextStyle(
              color: AppColors.label.withValues(alpha: 0.7),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
