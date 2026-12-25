import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'geo.dart';
import 'state.dart';
import 'theme.dart';

/// Offline map: the baked basemap image with trails, stops, the recorded
/// track and the hiker's position drawn on top. Pinch to zoom, drag to pan.
class MapView extends StatefulWidget {
  final AppState app;
  const MapView({super.key, required this.app});
  @override
  State<MapView> createState() => MapViewState();
}

class MapViewState extends State<MapView> {
  final ctrl = TransformationController();
  Size _viewport = Size.zero;
  bool _placed = false;
  bool follow = true;

  Mountain get m => widget.app.mountain!;

  @override
  void initState() {
    super.initState();
    widget.app.addListener(_onApp);
  }

  @override
  void dispose() {
    widget.app.removeListener(_onApp);
    ctrl.dispose();
    super.dispose();
  }

  void _onApp() {
    if (follow && widget.app.pos != null && m.contains(widget.app.pos!)) centerOn(widget.app.pos!, keepScale: true);
  }

  double get scale => ctrl.value.getMaxScaleOnAxis();

  void _placeInitial() {
    final r = widget.app.route;
    final s = math.max(_viewport.width / m.w, _viewport.height / m.h) * 1.6;
    final target = r == null ? m.summit : r.pointAt(r.lenM * 0.45);
    _setView(m.toX(target.lon), m.toY(target.lat), s);
  }

  void _setView(double x, double y, double s) {
    final tx = _viewport.width / 2 - x * s, ty = _viewport.height / 2 - y * s;
    ctrl.value = Matrix4.identity()
      ..translate(tx, ty)
      ..scale(s);
  }

  void centerOn(LL p, {bool keepScale = false}) {
    if (_viewport == Size.zero) return;
    final s = keepScale ? scale : math.max(scale, 0.9);
    _setView(m.toX(p.lon), m.toY(p.lat), s);
  }

  void zoom(double f) {
    final c = ctrl.toScene(Offset(_viewport.width / 2, _viewport.height / 2));
    final s = (scale * f).clamp(0.15, 4.0);
    _setView(c.dx, c.dy, s);
  }

  void showRoute() {
    final r = widget.app.route;
    if (r == null) return;
    follow = false;
    final s = math.min(_viewport.width / m.w, _viewport.height / m.h) * 2.2;
    final mid = r.pointAt(r.lenM / 2);
    _setView(m.toX(mid.lon), m.toY(mid.lat), s);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      _viewport = Size(box.maxWidth, box.maxHeight);
      if (!_placed) {
        _placed = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _placeInitial());
      }
      return Listener(
        onPointerDown: (_) => follow = false,
        child: InteractiveViewer(
          transformationController: ctrl,
          constrained: false,
          minScale: 0.15,
          maxScale: 4,
          boundaryMargin: const EdgeInsets.all(600),
          child: SizedBox(
            width: m.w.toDouble(),
            height: m.h.toDouble(),
            child: Stack(children: [
              Positioned.fill(child: Image.asset(m.basemapAsset, fit: BoxFit.fill, filterQuality: FilterQuality.medium)),
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: Listenable.merge([widget.app, ctrl]),
                  builder: (context, _) => CustomPaint(painter: _Overlay(widget.app, scale)),
                ),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

class _Overlay extends CustomPainter {
  final AppState app;
  final double scale;
  _Overlay(this.app, this.scale);

  @override
  void paint(Canvas canvas, Size size) {
    final m = app.mountain!;
    final k = 1 / scale.clamp(0.15, 4.0); // keep strokes the same size on screen
    final z = (scale / 0.8).clamp(0.45, 1.0); // markers shrink when zoomed far out
    final km = k * z;
    Offset o(LL p) => Offset(m.toX(p.lon), m.toY(p.lat));
    Path path(List<LL> l) {
      final p = Path()..moveTo(o(l.first).dx, o(l.first).dy);
      for (final q in l.skip(1)) {
        final v = o(q);
        p.lineTo(v.dx, v.dy);
      }
      return p;
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Other trails
    for (final s in m.segments) {
      if (s.group == app.routeName) continue;
      final p = path(s.line);
      if (s.official) {
        canvas.drawPath(p, stroke..color = const Color(0xCC4B5563)..strokeWidth = 2.6 * k);
      } else {
        _dashed(canvas, p, stroke..color = const Color(0xCCDC2626)..strokeWidth = 2.2 * k, 7 * k, 6 * k);
      }
    }
    // Selected route
    final r = app.route;
    if (r != null) {
      final p = path(r.line);
      canvas.drawPath(p, stroke..color = C.charcoal..strokeWidth = 9 * k);
      canvas.drawPath(p, stroke..color = C.lime..strokeWidth = 5 * k);
    }
    // A past trip shown from the history
    final shown = app.shownTrip;
    if (shown != null && shown.length > 1) {
      canvas.drawPath(path(shown.map((e) => e.ll).toList()), stroke..color = const Color(0xFF7C3AED)..strokeWidth = 3.5 * k);
    }
    // Current recording, broken where the track has gaps
    if (app.track.length > 1) {
      final tp = Path();
      for (var i = 0; i < app.track.length; i++) {
        final v = o(app.track[i].ll);
        if (i == 0 || app.gaps.contains(i)) {
          tp.moveTo(v.dx, v.dy);
        } else {
          tp.lineTo(v.dx, v.dy);
        }
      }
      canvas.drawPath(tp, stroke..color = C.blue..strokeWidth = 3.5 * k);
    }

    // Stops
    final fill = Paint()..style = PaintingStyle.fill;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..color = C.charcoal
      ..strokeWidth = 2 * k;
    for (final q in m.pois) {
      final c = o(q.ll);
      if (scale < 0.35 && q.type != 'camp_site') continue;
      switch (q.type) {
        case 'camp_site':
          _hut(canvas, c, 10 * km, C.lime);
        case 'drinking_water':
          canvas.drawCircle(c, 5 * km, fill..color = const Color(0xFF38BDF8));
          canvas.drawCircle(c, 5 * km, ring..strokeWidth = 1.6 * km);
        case 'alpine_hut':
        case 'shelter':
        case 'information':
          _hut(canvas, c, 10 * km, C.charcoal);
        default:
          break;
      }
    }
    for (final q in r?.pois ?? <RoutePoi>[]) {
      if (scale < 0.55) break;
      final c = o(r!.pointAt(q.a));
      _label(canvas, c + Offset(9 * k, -9 * k), q.name, k);
    }
    // Summit
    final sc = o(m.summit);
    final tri = Path()
      ..moveTo(sc.dx, sc.dy - 9 * k)
      ..lineTo(sc.dx + 8 * k, sc.dy + 6 * k)
      ..lineTo(sc.dx - 8 * k, sc.dy + 6 * k)
      ..close();
    canvas.drawPath(tri, fill..color = C.charcoal);
    canvas.drawPath(tri, Paint()..style = PaintingStyle.stroke..color = Colors.white..strokeWidth = 1.6 * k);
    _label(canvas, sc + Offset(11 * k, -8 * k), '${m.summitName} ${fmtInt(m.summitEle)} m', k);

    // Me
    final p = app.pos;
    if (p != null && m.contains(p)) {
      final c = o(p);
      final acc = (app.accuracy ?? 10) / (m.px * 111320); // metres to map pixels
      canvas.drawCircle(c, math.max(acc, 14 * k), fill..color = const Color(0x262563EB));
      canvas.drawCircle(c, 9 * k, fill..color = C.charcoal);
      canvas.drawCircle(c, 9 * k, Paint()..style = PaintingStyle.stroke..color = C.lime..strokeWidth = 3.5 * k);
    }
  }

  /// A simple shelter (pos): a roof on two posts, with a white halo.
  void _hut(Canvas canvas, Offset c, double s, Color roofColor) {
    final roof = Path()
      ..moveTo(c.dx - 1.05 * s, c.dy - 0.1 * s)
      ..lineTo(c.dx, c.dy - 1.0 * s)
      ..lineTo(c.dx + 1.05 * s, c.dy - 0.1 * s)
      ..close();
    final body = Path()
      ..addRect(Rect.fromLTWH(c.dx - 0.72 * s, c.dy - 0.1 * s, 0.26 * s, 0.95 * s))
      ..addRect(Rect.fromLTWH(c.dx + 0.46 * s, c.dy - 0.1 * s, 0.26 * s, 0.95 * s))
      ..addRect(Rect.fromLTWH(c.dx - 0.95 * s, c.dy + 0.78 * s, 1.9 * s, 0.2 * s));
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white
      ..strokeWidth = 0.45 * s;
    canvas.drawPath(roof, halo);
    canvas.drawPath(body, halo);
    canvas.drawPath(body, Paint()..color = C.charcoal);
    canvas.drawPath(roof, Paint()..color = roofColor);
    canvas.drawPath(
        roof,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..color = C.charcoal
          ..strokeWidth = 0.16 * s);
  }

  void _label(Canvas canvas, Offset at, String text, double k) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: t(12 * k, color: C.charcoal, w: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(at.dx - 4 * k, at.dy - 2 * k, tp.width + 8 * k, tp.height + 4 * k), Radius.circular(5 * k));
    canvas.drawRRect(r, Paint()..color = const Color(0xEEF3F4F6));
    tp.paint(canvas, at);
  }

  void _dashed(Canvas canvas, Path p, Paint paint, double on, double off) {
    for (final metric in p.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, math.min(d + on, metric.length)), paint);
        d += on + off;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Overlay old) => true;
}
