import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../data/course_library_exception.dart';
import '../../data/user_course_repository.dart';
import '../../data/route_repository.dart';
import '../../data/user_repository.dart';
import '../../models/course_bundle.dart';
import '../../models/course_summary.dart';
import '../../models/route_comment.dart';
import '../../models/user_downloaded_course.dart';
import '../../models/user_profile.dart';
import '../../models/route_poi.dart';
import '../../models/route_share_pass.dart';
import '../../services/course_local_store.dart';
import '../../theme/app_theme.dart';
import '../../utils/garage_route_compatibility.dart';
import '../../widgets/garage_compatibility_card.dart';
import '../../widgets/route_polyline_preview.dart';
import '../../widgets/route_share_sheets.dart';
import 'course_route_map_screen.dart';
import 'route_create_screen.dart';

class CourseExploreDetailScreen extends StatefulWidget {
  const CourseExploreDetailScreen({
    super.key,
    required this.courseId,
    required this.title,
    required this.suitableVehicles,
    required this.distanceKm,
    required this.durationLabel,
    required this.encodedPolyline,
    required this.usedCount,
    required this.driverName,
    this.routeDescription,
    this.routePois = const <RoutePoi>[],
    this.isUserRecordedRoute = false,
    this.focusCommentsOnOpen = false,
    this.directSharedBundle,
    this.visibility,
    this.equipmentSpec,
  });

  final String courseId;
  final String title;
  final String suitableVehicles;
  final double distanceKm;
  final String durationLabel;
  final String encodedPolyline;
  final int usedCount;
  final String driverName;
  /// Rota metin açıklaması (sürücü notu).
  final String? routeDescription;
  final List<RoutePoi> routePois;

  /// Yalnızca bu cihazda kayıtlı `user_route_*` rotaları; buluttaki topluluk rotası değil.
  final bool isUserRecordedRoute;

  /// Admin veya derin bağlantı: açılışta yorum alanına kaydır.
  final bool focusCommentsOnOpen;

  /// 6 haneli paylaşım biletiyle açılmış rota paketi (dışa aktarıma ve kalıcı kopyalamaya kapalı).
  final CourseBundle? directSharedBundle;

  /// Rota görünürlük seviyesi (`city`, `private`, `shared_pass`, `public`).
  final String? visibility;

  /// Faz 5 — Rota zorluk ve garaj donanım gereksinimleri.
  final RouteEquipmentSpec? equipmentSpec;

  @override
  State<CourseExploreDetailScreen> createState() =>
      _CourseExploreDetailScreenState();
}

class _CourseExploreDetailScreenState extends State<CourseExploreDetailScreen> {
  static const _masterUid = '5ZYW6SJrEjV8ENkA0MyG1nYoOP22';
  final _userRepo = UserRepository();
  final _userCourseRepo = UserCourseRepository();
  final _routeRepo = RouteRepository();
  bool _busy = false;
  bool _descExpanded = false;
  String? _pressedAction;
  bool _heroPreviewPressed = false;
  final _commentCtrl = TextEditingController();
  final _commentFocus = FocusNode();
  final GlobalKey _commentComposerKey = GlobalKey();
  bool _sendingComment = false;

  @override
  void initState() {
    super.initState();
    // Katalog rotaları için yorum koleksiyonu tek yerde dursun diye köprü dokümanı oluştur.
    if (!widget.isUserRecordedRoute) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          await _routeRepo.ensureCatalogRouteDocExists(
            routeId: widget.courseId,
            title: widget.title,
          );
        } catch (_) {}
      });
    }
    if (widget.focusCommentsOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future<void>.delayed(const Duration(milliseconds: 450), () {
          if (mounted) _scrollToCommentsAndFocus(focusField: true);
        });
      });
    }
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  void _scrollToCommentsAndFocus({bool focusField = false}) {
    final ctx = _commentComposerKey.currentContext;
    if (ctx != null && mounted) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        alignment: 0.15,
      );
    }
    if (focusField) {
      _commentFocus.requestFocus();
    }
  }

  Future<void> _onToggleLike() async {
    final authUid = FirebaseAuth.instance.currentUser?.uid;
    if (authUid == null) {
      _showInfo('Beğenmek için oturum açın.');
      return;
    }
    setState(() => _busy = true);
    try {
      final doc = await _routeRepo.getRouteDoc(widget.courseId);
      if (doc == null) {
        _showInfo(
          'Bu rota beğeni için henüz bulutta yok. İnternet varken senkron olun.',
        );
        return;
      }
      await _routeRepo.toggleRouteLike(widget.courseId);
    } catch (e) {
      if (mounted) _showInfo('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final compact = screenWidth < 380;
    final metricAspect = compact ? 2.1 : 2.5;

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: ListView(
        primary: true,
        padding: EdgeInsets.zero,
        children: [
          _heroPreview(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    color: AppColors.onDark,
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.suitableVehicles,
                  style: const TextStyle(color: AppColors.label, fontSize: 14),
                ),
                if (widget.directSharedBundle != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Davetli Erişim · Doğa koruma politikası gereği dışarıya dosya aktarımı ve yeniden paylaşım kapalıdır.',
                            style: TextStyle(
                              color: AppColors.onDark,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (widget.isUserRecordedRoute) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.chipIdle,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          RouteVisibility.label(widget.visibility),
                          style: const TextStyle(
                            color: AppColors.onDark,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Spacer(),
                      FilledButton.tonalIcon(
                        onPressed: _busy ? null : () => _shareOwnRoute(context),
                        icon: const Icon(
                          Icons.confirmation_number_outlined,
                          size: 17,
                        ),
                        label: const Text('Paylaşım Bileti'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: metricAspect,
                  children: [
                    _metricChip(
                      'Mesafe',
                      '${widget.distanceKm.toStringAsFixed(2)} km',
                      compact: compact,
                    ),
                    _metricChip(
                      'Toplam süre',
                      widget.durationLabel,
                      compact: compact,
                    ),
                    _metricChip(
                      'Parkuru kullanan',
                      '⭐ ${widget.usedCount}',
                      compact: compact,
                    ),
                    StreamBuilder<int>(
                      stream:
                          _routeRepo.watchRouteLikeCount(widget.courseId),
                      builder: (context, likeSnap) {
                        final n = likeSnap.data ?? 0;
                        return _metricChip(
                          'Beğenen',
                          '❤️ $n',
                          compact: compact,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _actionGrid(compact: compact),
                const SizedBox(height: 14),
                GarageCompatibilityCard(
                  spec: widget.equipmentSpec ??
                      RouteEquipmentSpec(
                        difficulty: widget.directSharedBundle?.difficulty,
                        recommendedTire:
                            widget.directSharedBundle?.recommendedTire,
                        requiresWinch:
                            widget.directSharedBundle?.requiresWinch ?? false,
                        requiresLowRange:
                            widget.directSharedBundle?.requiresLowRange ??
                                false,
                        recordedVehicleName:
                            widget.directSharedBundle?.recordedVehicleName,
                        pois: widget.routePois,
                      ),
                ),
                const SizedBox(height: 14),
                _driverSection(),
                const SizedBox(height: 18),
                _fieldMarksSection(),
                const SizedBox(height: 18),
                const Text(
                  'Yorumlar',
                  style: TextStyle(
                    color: AppColors.onDark,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                _commentsSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _commentsSection() {
    final routeId = widget.courseId;
    return Column(
      children: [
        _commentComposer(routeId),
        const SizedBox(height: 12),
        StreamBuilder<List<RouteComment>>(
          stream: _routeRepo.watchComments(routeId),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              return const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              );
            }
            final list = snap.data ?? const <RouteComment>[];
            if (list.isEmpty) {
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Henüz yorum yok, ilk yorum yapan siz olun.',
                  style: TextStyle(
                    color: AppColors.label.withValues(alpha: 0.95),
                  ),
                ),
              );
            }
            return Column(
              children: list
                  .where((c) => !c.isHidden)
                  .map(_commentTile)
                  .toList(growable: false),
            );
          },
        ),
      ],
    );
  }

  Widget _commentComposer(String routeId) {
    return Container(
      key: _commentComposerKey,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _commentCtrl,
              focusNode: _commentFocus,
              minLines: 1,
              maxLines: 4,
              style: const TextStyle(color: AppColors.onDark),
              decoration: const InputDecoration(
                hintText: 'Yorum yaz…',
                hintStyle: TextStyle(color: AppColors.label),
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Gönder',
            onPressed: _sendingComment
                ? null
                : () async {
                    final text = _commentCtrl.text.trim();
                    if (text.isEmpty) return;
                    setState(() => _sendingComment = true);
                    try {
                      final profile = await _userRepo.watchProfile().first;
                      final name = (profile?.displayName ?? '').trim();
                      await _routeRepo.addComment(
                        routeId: routeId,
                        text: text,
                        displayName: name.isEmpty ? 'Sürücü' : name,
                      );
                      _commentCtrl.clear();
                      if (mounted) {
                        FocusScope.of(context).unfocus();
                      }
                    } catch (e) {
                      if (mounted) _showInfo('$e');
                    } finally {
                      if (mounted) setState(() => _sendingComment = false);
                    }
                  },
            icon: _sendingComment
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send_rounded, color: AppColors.primary),
          ),
        ],
      ),
    );
  }

  Widget _commentTile(RouteComment c) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final canEdit = uid.isNotEmpty && uid == c.uid;
    final isAdmin = uid.isNotEmpty && uid == _masterUid;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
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
                    c.displayName.isEmpty ? 'Sürücü' : c.displayName,
                    style: const TextStyle(
                      color: AppColors.onDark,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (canEdit || isAdmin)
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, color: AppColors.label),
                    onSelected: (v) async {
                      if (v == 'edit') {
                        final updated = await _editCommentDialog(c.text);
                        if (!mounted) return;
                        if (updated == null) return;
                        try {
                          await _routeRepo.updateComment(
                            routeId: widget.courseId,
                            commentId: c.id,
                            text: updated,
                          );
                        } catch (e) {
                          if (mounted) _showInfo('$e');
                        }
                      }
                      if (v == 'delete') {
                        final ok = await _confirmDialog('Yorum silinsin mi?');
                        if (!mounted) return;
                        if (ok != true) return;
                        try {
                          await _routeRepo.deleteComment(
                            routeId: widget.courseId,
                            commentId: c.id,
                          );
                        } catch (e) {
                          if (mounted) _showInfo('$e');
                        }
                      }
                    },
                    itemBuilder: (context) => [
                      if (canEdit) const PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                      const PopupMenuItem(value: 'delete', child: Text('Sil')),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              c.text,
              style: const TextStyle(color: AppColors.onDark, height: 1.35),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _editCommentDialog(String initial) async {
    final ctrl = TextEditingController(text: initial);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.card,
          title: const Text('Yorumu düzenle', style: TextStyle(color: AppColors.onDark)),
          content: TextField(
            controller: ctrl,
            minLines: 2,
            maxLines: 6,
            style: const TextStyle(color: AppColors.onDark),
            decoration: const InputDecoration(
              labelText: 'Yorum',
              labelStyle: TextStyle(color: AppColors.label),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
          ],
        ),
      );
      if (ok != true) return null;
      return ctrl.text.trim();
    } finally {
      ctrl.dispose();
    }
  }

  Future<bool?> _confirmDialog(String title) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(title, style: const TextStyle(color: AppColors.onDark)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
  }

  Widget _metricChip(
    String label,
    String value, {
    required bool compact,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 9 : 11,
      ),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: AppColors.label,
              fontSize: compact ? 11 : 12,
            ),
          ),
          SizedBox(height: compact ? 1 : 2),
          Text(
            value,
            style: TextStyle(
              color: AppColors.onDark,
              fontWeight: FontWeight.w700,
              fontSize: compact ? 15 : 16,
            ),
          ),
        ],
      ),
    );
  }

  /// Üst rota önizlemesi: alt gölge + dokunmada kısa ölçek animasyonu.
  Widget _heroRoutePreviewBanner(BuildContext context) {
    return AnimatedScale(
      scale: _heroPreviewPressed ? 0.985 : 1,
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOutCubic,
      alignment: Alignment.center,
      child: DecoratedBox(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.22),
              offset: const Offset(0, 8),
              blurRadius: 20,
              spreadRadius: -4,
            ),
          ],
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _heroPreviewPressed = true),
          onTapUp: (_) => setState(() => _heroPreviewPressed = false),
          onTapCancel: () => setState(() => _heroPreviewPressed = false),
          onTap: () => _openPreviewFullscreen(context),
          child: RoutePolylinePreview(
            encodedPolyline: widget.encodedPolyline,
            height: 260,
            borderRadius: 0,
            strokeScale: 1.15,
          ),
        ),
      ),
    );
  }

  Widget _heroPreview(BuildContext context) {
    if (widget.directSharedBundle != null) {
      return Stack(
        children: [
          _heroRoutePreviewBanner(context),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 12,
            child: CircleAvatar(
              backgroundColor: Colors.black54,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
          Positioned(
            right: 14,
            bottom: 14,
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _openRouteMap(context),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Haritada aç'),
            ),
          ),
        ],
      );
    }
    if (widget.isUserRecordedRoute) {
      return Stack(
        children: [
          _heroRoutePreviewBanner(context),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 12,
            child: CircleAvatar(
              backgroundColor: Colors.black54,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
          Positioned(
            right: 14,
            bottom: 14,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : () => _continueUserRoute(context),
                  icon: const Icon(Icons.add_road_rounded, size: 18),
                  label: const Text('Kayda devam et'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _openRouteMap(context),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Haritada aç'),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return StreamBuilder<UserProfile?>(
      stream: _userRepo.watchProfile(),
      builder: (context, profileSnap) {
        return StreamBuilder<List<UserDownloadedCourse>>(
          stream: _userCourseRepo.watchDownloaded(),
          builder: (context, downloadedSnap) {
            final profile = profileSnap.data;
            final downloaded = downloadedSnap.data ?? const <UserDownloadedCourse>[];
            final isDownloaded =
                downloaded.any((d) => d.catalogCourseId == widget.courseId);
            final downloadEnabled = !_busy && profile != null && !isDownloaded;
            return Stack(
              children: [
                _heroRoutePreviewBanner(context),
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 8,
                  left: 12,
                  child: CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  bottom: 14,
                  child: isDownloaded
                      ? FilledButton.icon(
                          onPressed: _busy ? null : () => _openRouteMap(context),
                          icon: const Icon(Icons.map_outlined),
                          label: const Text('Haritada aç'),
                        )
                      : FilledButton.icon(
                          onPressed: downloadEnabled
                              ? () => _onDownload(profile, downloaded)
                              : null,
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('İndir'),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _openRouteMap(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourseRouteMapScreen(
          title: widget.title,
          catalogCourseId: widget.courseId,
          directBundle: widget.directSharedBundle,
        ),
      ),
    );
  }

  Future<void> _shareOwnRoute(BuildContext context) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    CourseBundle? bundle;
    if (uid != null) {
      bundle = await CourseLocalStore.readBundle(uid, widget.courseId);
    }
    bundle ??= CourseBundle(
      catalogCourseId: widget.courseId,
      name: widget.title,
      description: widget.routeDescription,
      encodedPolyline: widget.encodedPolyline,
      routePois: widget.routePois.isEmpty ? null : widget.routePois,
      visibility: widget.visibility ?? RouteVisibility.city,
    );
    if (!context.mounted) return;
    await RouteShareOwnerSheet.show(context, bundle);
  }

  Future<void> _continueUserRoute(BuildContext context) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final nav = Navigator.of(context);
    CourseBundle? bundle;
    if (uid != null) {
      bundle = await CourseLocalStore.readBundle(uid, widget.courseId);
    }
    bundle ??= CourseBundle(
      catalogCourseId: widget.courseId,
      name: widget.title,
      description: widget.routeDescription,
      encodedPolyline: widget.encodedPolyline,
      routePois: widget.routePois.isEmpty ? null : widget.routePois,
    );
    if (!mounted) return;
    await nav.push<CourseBundle?>(
      MaterialPageRoute(
        builder: (_) => RouteCreateScreen(initialExtendBundle: bundle),
      ),
    );
  }

  void _showInfo(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _onDownload(
    UserProfile profile,
    List<UserDownloadedCourse> downloaded,
  ) async {
    await _guarded(() async {
      final course = _asCourseSummary();
      final fallback = CourseBundle(
        catalogCourseId: widget.courseId,
        name: widget.title,
        description: widget.routeDescription,
        encodedPolyline: widget.encodedPolyline,
        defaultZoom: 12,
        routePois: widget.routePois.isEmpty ? null : widget.routePois,
      );
      await _userCourseRepo.addDownload(
        plan: profile.plan,
        profileForRewards: profile,
        currentDownloadedCount: downloaded.length,
        existingDownloaded: downloaded,
        course: course,
        fallbackBundle: fallback,
      );
      _showInfo('"${widget.title}" indirildi.');
    });
  }

  Future<void> _onStart() async {
    await _guarded(() async {
      if (widget.isUserRecordedRoute || widget.directSharedBundle != null) {
        if (!mounted) return;
        _openRouteMap(context);
        return;
      }
      final downloaded = await _userCourseRepo.watchDownloaded().first;
      final isDownloaded =
          downloaded.any((d) => d.catalogCourseId == widget.courseId);
      if (!isDownloaded) {
        _showInfo('Önce parkuru indirmeniz gerekiyor.');
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CourseRouteMapScreen(
            title: widget.title,
            catalogCourseId: widget.courseId,
          ),
        ),
      );
    });
  }

  Future<void> _guarded(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on DownloadLimitReachedException catch (e) {
      _showInfo(e.messageTr);
    } on DuplicateDownloadException catch (e) {
      _showInfo(e.messageTr);
    } catch (e) {
      _showInfo('İşlem hatası: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  CourseSummary _asCourseSummary() {
    return CourseSummary(
      id: widget.courseId,
      name: widget.title,
      description: widget.routeDescription,
      encodedPolyline: widget.encodedPolyline,
      centerLat: null,
      centerLng: null,
      defaultZoom: 12,
    );
  }

  Widget _actionGrid({required bool compact}) {
    return Row(
      children: [
        Expanded(
          child: _bigActionButton(
            icon: Icons.navigation_outlined,
            label: 'Başla',
            onTap: _busy ? null : _onStart,
            compact: compact,
            actionKey: 'start',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: StreamBuilder<bool>(
            stream: _routeRepo.watchILikedRoute(widget.courseId),
            builder: (context, likedSnap) {
              final liked = likedSnap.data ?? false;
              return _bigActionButton(
                icon: liked ? Icons.favorite : Icons.favorite_border,
                label: 'Beğen',
                onTap: _busy ? null : _onToggleLike,
                compact: compact,
                actionKey: 'like',
              );
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _bigActionButton(
            icon: Icons.mode_comment_outlined,
            label: 'Yorum Yap',
            onTap: _busy
                ? null
                : () => _scrollToCommentsAndFocus(focusField: true),
            compact: compact,
            actionKey: 'comment',
          ),
        ),
      ],
    );
  }

  Widget _bigActionButton({
    required IconData icon,
    required String label,
    VoidCallback? onTap,
    required bool compact,
    required String actionKey,
  }) {
    final isPressed = _pressedAction == actionKey;
    final bgColor = isPressed
        ? AppColors.primary.withValues(alpha: 0.20)
        : AppColors.card;
    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPressed ? AppColors.primary : AppColors.border,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        onTapDown: onTap == null
            ? null
            : (_) {
                setState(() => _pressedAction = actionKey);
              },
        onTapCancel: () {
          if (_pressedAction == actionKey) {
            setState(() => _pressedAction = null);
          }
        },
        onTapUp: onTap == null
            ? null
            : (_) async {
                if (_pressedAction == actionKey) {
                  setState(() => _pressedAction = null);
                }
                await HapticFeedback.lightImpact();
              },
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: compact ? 11 : 14),
          child: Column(
            children: [
              Icon(
                icon,
                size: compact ? 22 : 26,
                color: isPressed ? Colors.white : AppColors.onDark,
              ),
              SizedBox(height: compact ? 5 : 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isPressed ? Colors.white : AppColors.onDark,
                  fontWeight: FontWeight.w600,
                  fontSize: compact ? 12 : 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _driverSection() {
    final raw = widget.routeDescription?.trim();
    final desc = (raw != null && raw.isNotEmpty)
        ? raw
        : 'Bu parkur için sürücü notu bulunmuyor.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.border,
                child: Icon(Icons.person_outline, size: 17, color: Colors.white),
              ),
              const SizedBox(width: 8),
              Text(
                widget.driverName,
                style: const TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => setState(() => _descExpanded = !_descExpanded),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Sürücü açıklaması',
                      style: TextStyle(
                        color: AppColors.label,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    _descExpanded ? Icons.expand_less : Icons.expand_more,
                    color: AppColors.label,
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _descExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                desc,
                style: const TextStyle(color: AppColors.onDark, height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldMarksSection() {
    final pois = widget.routePois;
    if (pois.isEmpty) return const SizedBox.shrink();

    final chipLabels = <String>{};
    for (final p in pois) {
      final c = (p.category ?? '').trim();
      final label = switch (c) {
        'mud' => 'Çamur',
        'fallen_tree' => 'Ağaç devrilmesi',
        'rocky' => 'Taşlık',
        'quick_risk' => 'Risk',
        'junction' => 'Kavşak / sapak',
        'camp_water' => 'Kamp / su',
        _ => 'Diğer',
      };
      chipLabels.add(label);
      if (chipLabels.length >= 5) break;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Saha işaretleri',
            style: TextStyle(
              color: AppColors.onDark,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Rota boyunca genel zemin / riskler ve belirli noktalarda ek notlar.',
            style: TextStyle(color: AppColors.label, height: 1.35),
          ),
          const SizedBox(height: 12),
          if (chipLabels.isNotEmpty) ...[
            const Text(
              'Rota genel',
              style: TextStyle(
                color: AppColors.label,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in chipLabels)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.chipIdle,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      child: Text(
                        t,
                        style: const TextStyle(
                          color: AppColors.onDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          const Text(
            'Nokta notları',
            style: TextStyle(
              color: AppColors.label,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          ...List<Widget>.generate(pois.length, (i) {
            final p = pois[i];
            final note = p.note.trim().isEmpty ? 'Not yok' : p.note.trim();
            return Padding(
              padding: EdgeInsets.only(bottom: i == pois.length - 1 ? 0 : 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Nokta ${i + 1}: $note',
                      style: const TextStyle(
                        color: AppColors.onDark,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _openPreviewFullscreen(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.92,
            child: DecoratedBox(
              decoration: const BoxDecoration(color: AppColors.scaffold),
              child: Column(
                children: [
                  Expanded(
                    child: RoutePolylinePreview(
                      encodedPolyline: widget.encodedPolyline,
                      borderRadius: 0,
                      strokeScale: 1.25,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon: const Icon(Icons.arrow_back),
                            label: const Text('Geri'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              Navigator.of(context).maybePop();
                            },
                            icon: const Icon(Icons.home_outlined),
                            label: const Text('Ana menü'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
