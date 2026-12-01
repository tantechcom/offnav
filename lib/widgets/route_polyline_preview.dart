import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';

import '../theme/app_theme.dart';

/// Polyline’dan şema önizleme — Material 3 / OffNav renk uyumu; harita karosu yok.
class RoutePolylinePreview extends StatelessWidget {
  const RoutePolylinePreview({
    super.key,
    required this.encodedPolyline,
    this.height,
    this.borderRadius = 12,
    this.strokeScale = 1,
  });

  final String? encodedPolyline;
  final double? height;
  final double borderRadius;
  final double strokeScale;

  @override
  Widget build(BuildContext context) {
    final pts = _decodePolyline(encodedPolyline);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: height != null
          ? SizedBox(
              height: height,
              width: double.infinity,
              child: pts != null && pts.length >= 2
                  ? CustomPaint(
                      painter: _RoutePolylinePainter(
                        encodedKey: encodedPolyline ?? '',
                        points: pts,
                        strokeScale: strokeScale,
                      ),
                    )
                  : const _RoutePreviewPlaceholder(),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final h = constraints.maxHeight;
                final w = constraints.maxWidth;
                if (!h.isFinite || !w.isFinite || h <= 0 || w <= 0) {
                  return const _RoutePreviewPlaceholder();
                }
                return SizedBox(
                  width: w,
                  height: h,
                  child: pts != null && pts.length >= 2
                      ? CustomPaint(
                          painter: _RoutePolylinePainter(
                            encodedKey: encodedPolyline ?? '',
                            points: pts,
                            strokeScale: strokeScale,
                          ),
                        )
                      : const _RoutePreviewPlaceholder(),
                );
              },
            ),
    );
  }

  static List<PointLatLng>? _decodePolyline(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final pts = PolylinePoints.decodePolyline(raw.trim());
      return pts.length >= 2 ? pts : null;
    } catch (_) {
      return null;
    }
  }
}

class _RoutePreviewPlaceholder extends StatelessWidget {
  const _RoutePreviewPlaceholder();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.chipIdle,
            AppColors.card,
            AppColors.primary.withValues(alpha: 0.06),
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.route_outlined,
          size: 40,
          color: AppColors.label.withValues(alpha: 0.35),
        ),
      ),
    );
  }
}

class _RoutePolylinePainter extends CustomPainter {
  _RoutePolylinePainter({
    required this.encodedKey,
    required this.points,
    this.strokeScale = 1,
  });

  final String encodedKey;
  final List<PointLatLng> points;
  final double strokeScale;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _drawBackground(canvas, rect);

    double minLat = points.first.latitude;
    double maxLat = minLat;
    double minLng = points.first.longitude;
    double maxLng = minLng;
    for (final p in points) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
    var latPad = (maxLat - minLat) * 0.12;
    var lngPad = (maxLng - minLng) * 0.12;
    if (latPad < 1e-6) latPad = 0.001;
    if (lngPad < 1e-6) lngPad = 0.001;
    minLat -= latPad;
    maxLat += latPad;
    minLng -= lngPad;
    maxLng += lngPad;

    const inset = 14.0;
    final innerW = size.width - inset * 2;
    final innerH = size.height - inset * 2;
    if (innerW <= 0 || innerH <= 0) return;

    Offset project(PointLatLng p) {
      final x = inset + (p.longitude - minLng) / (maxLng - minLng) * innerW;
      final y = inset + (maxLat - p.latitude) / (maxLat - minLat) * innerH;
      return Offset(x, y);
    }

    final path = Path()..moveTo(project(points.first).dx, project(points.first).dy);
    for (var i = 1; i < points.length; i++) {
      final o = project(points[i]);
      path.lineTo(o.dx, o.dy);
    }

    final glow = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10 * strokeScale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
    canvas.drawPath(path, glow);

    final line = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5 * strokeScale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, line);

    final start = project(points.first);
    final end = project(points.last);
    _drawEndpoint(canvas, start, isStart: true);
    _drawEndpoint(canvas, end, isStart: false);
  }

  void _drawBackground(Canvas canvas, Rect rect) {
    final bg = Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [
          AppColors.chipIdle,
          AppColors.card,
          Color.lerp(AppColors.card, AppColors.primary, 0.12) ??
              AppColors.card,
        ],
        const [0.0, 0.5, 1.0],
      );
    canvas.drawRect(rect, bg);

    final grid = Paint()
      ..color = AppColors.onDark.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    for (var i = 1; i < 5; i++) {
      final t = i / 5;
      final x = rect.left + rect.width * t;
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), grid);
      final y = rect.top + rect.height * t;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), grid);
    }
  }

  void _drawEndpoint(Canvas canvas, Offset c, {required bool isStart}) {
    final r = 5.0 * strokeScale;
    final fill = Paint()
      ..color = isStart
          ? AppColors.primary
          : AppColors.onDark;
    final ring = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawCircle(c, r, fill);
    canvas.drawCircle(c, r, ring);
    final inner = Paint()..color = Colors.white.withValues(alpha: 0.9);
    canvas.drawCircle(c, r * 0.45, inner);
  }

  @override
  bool shouldRepaint(covariant _RoutePolylinePainter oldDelegate) {
    return oldDelegate.encodedKey != encodedKey ||
        oldDelegate.strokeScale != strokeScale;
  }
}
