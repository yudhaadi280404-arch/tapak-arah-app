import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'geo.dart';
import 'state.dart';
import 'theme.dart';

/// Offline map: the printed basemap with trails, stops, the recorded track and
/// the hiker's position drawn on top. One finger pans, two fingers zoom and
/// rotate (like a satellite map); the compass button turns north up again.
class MapView extends StatefulWidget {
  final AppState app;
  final ValueChanged<double>? onRotate;
  const MapView({super.key, required this.app, this.onRotate});
  @override
  State<MapView> createState() => MapViewState();
}

class MapViewState extends State<MapView> with SingleTickerProviderStateMixin {
  // The basemap point [center] sits in the middle of the screen, drawn at
  // [scale] screen px per basemap px and turned by [rot] radians.
  Offset center = Offset.zero;
  double scale = 0.5;
  double rot = 0;
  Size _viewport = Size.zero;
  bool _placed = false;
  bool follow = true;

  Offset _startFocalScene = Offset.zero;
  double _startScale = 1, _startRot = 0;
  bool _rotating = false;
  Offset _dtap = Offset.zero;

  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  double _animFrom = 0;

  Mountain get m => widget.app.mountain!;

  @override
  void initState() {
    super.initState();
    widget.app.addListener(_onApp);
    _anim.addListener(() {
      setState(() => rot = _animFrom * (1 - Curves.easeOut.transform(_anim.value)));
      widget.onRotate?.call(rot);
    });
  }

  @override
  void dispose() {
    widget.app.removeListener(_onApp);
    _anim.dispose();
    super.dispose();
  }

  void _onApp() {
    final p = widget.app.pos;
    if (follow && p != null && m.contains(p)) {
      setState(() => center = Offset(m.toX(p.lon), m.toY(p.lat)));
    }
  }

  Matrix4 get _matrix => Matrix4.identity()
    ..translate(_viewport.width / 2, _viewport.height / 2)
    ..rotateZ(rot)
    ..scale(scale)
    ..translate(-center.dx, -center.dy);

  /// Screen point to basemap point.
  Offset toScene(Offset s) {
    final d = s - Offset(_viewport.width / 2, _viewport.height / 2);
    final c = math.cos(-rot), sn = math.sin(-rot);
    final r = Offset(d.dx * c - d.dy * sn, d.dx * sn + d.dy * c);
    return center + r / scale;
  }

  void _placeInitial() {
    final r = widget.app.route;
    final target = r == null ? m.summit : r.pointAt(r.lenM * 0.45);
    setState(() {
      scale = math.max(_viewport.width / m.w, _viewport.height / m.h) * 1.6;
      center = Offset(m.toX(target.lon), m.toY(target.lat));
    });
  }

  void centerOn(LL p, {bool keepScale = false}) {
    if (_viewport == Size.zero) return;
    setState(() {
      center = Offset(m.toX(p.lon), m.toY(p.lat));
      if (!keepScale) scale = math.max(scale, 0.9);
    });
  }

  void zoom(double f) => setState(() => scale = (scale * f).clamp(0.12, 4.0));

  void northUp() {
    var r = rot % (2 * math.pi);
    if (r > math.pi) r -= 2 * math.pi;
    if (r.abs() < 0.001) return;
    _animFrom = r;
    _anim.forward(from: 0);
  }

  void showRoute() {
    final r = widget.app.route;
    if (r == null) return;
    follow = false;
    setState(() {
      scale = math.min(_viewport.width / m.w, _viewport.height / m.h) * 2.2;
      final mid = r.pointAt(r.lenM / 2);
      center = Offset(m.toX(mid.lon), m.toY(mid.lat));
    });
  }

  /// The whole printed sheet, frame and legend included, north up.
  void showWholeMap() {
    follow = false;
    setState(() {
      rot = 0;
      scale = math.min(_viewport.width / m.fw, _viewport.height / m.fh) * 0.98;
      center = Offset(m.fw / 2, m.fh / 2);
    });
    widget.onRotate?.call(0);
  }

  void _onStart(ScaleStartDetails d) {
    follow = false;
    _anim.stop();
    _startFocalScene = toScene(d.localFocalPoint);
    _startScale = scale;
    _startRot = rot;
    _rotating = false;
  }

  void _onUpdate(ScaleUpdateDetails d) {
    setState(() {
      if (d.pointerCount >= 2) {
        scale = (_startScale * d.scale).clamp(0.12, 4.0);
        // Turn the map only once the twist is clear, so a pinch alone does not rotate it.
        if (!_rotating && d.rotation.abs() > 0.12) _rotating = true;
        if (_rotating) rot = _startRot + d.rotation;
      }
      // Keep the point under the fingers where it was when the gesture began.
      center += _startFocalScene - toScene(d.localFocalPoint);
    });
    if (_rotating) widget.onRotate?.call(rot);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      _viewport = Size(box.maxWidth, box.maxHeight);
      if (!_placed) {
        _placed = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _placeInitial());
      }
      final mx = _matrix;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onScaleStart: _onStart,
        onScaleUpdate: _onUpdate,
        onDoubleTapDown: (d) => _dtap = d.localPosition,
        onDoubleTap: () {
          final p = toScene(_dtap);
          setState(() {
            scale = (scale * 1.8).clamp(0.12, 4.0);
            center = p;
          });
        },
        child: ClipRect(
          child: Container(
            color: const Color(0xFF2B3442),
            child: Stack(children: [
              Positioned(
                left: 0,
                top: 0,
                child: Transform(
                  transform: mx,
                  child: SizedBox(
                    width: m.fw.toDouble(),
                    height: m.fh.toDouble(),
                    child: Image.asset(m.basemapAsset, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
                  ),
                ),
              ),
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: widget.app,
                  builder: (context, _) => CustomPaint(painter: _Overlay(widget.app, mx, scale)),
                ),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

/// Draws in screen space, so text and icons stay upright and sharp when the
/// map is turned; positions come from the map matrix.
class _Overlay extends CustomPainter {
  final AppState app;
  final Matrix4 mx;
  final double scale;
  _Overlay(this.app, this.mx, this.scale);

  @override
  void paint(Canvas canvas, Size size) {
    final m = app.mountain!;
    final st = mx.storage;
    Offset o(LL p) {
      final x = m.toX(p.lon), y = m.toY(p.lat);
      return Offset(st[0] * x + st[4] * y + st[12], st[1] * x + st[5] * y + st[13]);
    }

    final view = Offset.zero & size;
    final z = (scale / 0.8).clamp(0.5, 1.0); // icons shrink when zoomed far out
    Path path(List<LL> l) {
      final p = Path();
      for (var i = 0; i < l.length; i++) {
        final v = o(l[i]);
        if (i == 0) {
          p.moveTo(v.dx, v.dy);
        } else {
          p.lineTo(v.dx, v.dy);
        }
      }
      return p;
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final s in m.segments) {
      if (s.group == app.routeName) continue;
      final p = path(s.line);
      if (s.official) {
        canvas.drawPath(p, stroke..color = const Color(0xCC4B5563)..strokeWidth = 2.6);
      } else {
        _dashed(canvas, p, stroke..color = const Color(0xDDDC2626)..strokeWidth = 2.2, 7, 6);
      }
    }
    final r = app.route;
    if (r != null) {
      final p = path(r.line);
      canvas.drawPath(p, stroke..color = C.charcoal..strokeWidth = 9);
      canvas.drawPath(p, stroke..color = C.lime..strokeWidth = 5);
    }
    final shown = app.shownTrip;
    if (shown != null && shown.length > 1) {
      canvas.drawPath(path(shown.map((e) => e.ll).toList()), stroke..color = const Color(0xFF7C3AED)..strokeWidth = 3.5);
    }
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
      canvas.drawPath(tp, stroke..color = C.blue..strokeWidth = 3.5);
    }

    // Walking time between stops on the selected route.
    if (r != null && scale > 0.32) {
      final stops = [RoutePoi('start', 0), ...r.pois];
      for (var i = 1; i < stops.length; i++) {
        final a0 = stops[i - 1].a, a1 = stops[i].a;
        if (a1 - a0 < 150) continue;
        final mins = ((r.timeAt(a1) - r.timeAt(a0)) * 60).round();
        final c = o(r.pointAt((a0 + a1) / 2));
        if (!view.inflate(40).contains(c)) continue;
        _pill(canvas, c, '±${fmtHours(mins / 60)}');
      }
    }

    // Stops
    final fill = Paint()..style = PaintingStyle.fill;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..color = C.charcoal
      ..strokeWidth = 1.6;
    for (final q in m.pois) {
      final c = o(q.ll);
      if (!view.inflate(30).contains(c)) continue;
      if (scale < 0.3 && q.type != 'camp_site') continue;
      switch (q.type) {
        case 'camp_site':
          _hut(canvas, c, 10 * z, C.lime);
        case 'drinking_water':
          canvas.drawCircle(c, 5 * z, fill..color = const Color(0xFF38BDF8));
          canvas.drawCircle(c, 5 * z, ring);
        case 'alpine_hut':
        case 'shelter':
        case 'information':
          _hut(canvas, c, 10 * z, C.charcoal);
        case 'viewpoint':
          if (scale >= 0.5) _eye(canvas, c, 7 * z);
        case 'peak':
          if (q.name.isNotEmpty && !q.name.contains('Kenteng')) _peak(canvas, c, 6.5 * z);
        default:
          break;
      }
    }

    // Names stay upright; the most important go first and overlapping ones are skipped.
    final taken = <Rect>[];
    final sc = o(m.summit);
    _peak(canvas, sc, 9);
    _label(canvas, sc + const Offset(12, -10), '${m.summitName} ${fmtInt(m.summitEle)} m', taken);
    if (r != null && scale >= 0.45) {
      for (final q in r.pois) {
        if (q.type == 'peak' && q.name.contains('Kenteng')) continue;
        final ll = r.pointAt(q.a);
        final c = o(ll);
        if (!view.contains(c)) continue;
        final e = m.elevation(ll);
        _label(canvas, c + Offset(12 * z, -8), e == null ? q.name : '${q.name} · ${fmtInt(e)} m', taken);
      }
    }
    if (scale >= 0.6) {
      for (final q in m.pois) {
        if (q.name.isEmpty || q.name.contains('Kenteng')) continue;
        if (q.type != 'peak' && q.type != 'viewpoint') continue;
        final c = o(q.ll);
        if (!view.contains(c)) continue;
        final e = m.elevation(q.ll);
        final name = q.name.replaceAll(RegExp(r'\s*\d{3,4}\s*mdpl', caseSensitive: false), '');
        _label(canvas, c + const Offset(10, -6), q.type == 'peak' && e != null ? '$name ${fmtInt(e)} m' : name, taken,
            small: true);
      }
    }

    // Me
    final p = app.pos;
    if (p != null && m.contains(p)) {
      final c = o(p);
      final acc = (app.accuracy ?? 10) / (m.px * 111320) * scale;
      canvas.drawCircle(c, math.max(acc, 14), fill..color = const Color(0x262563EB));
      canvas.drawCircle(c, 9, fill..color = C.charcoal);
      canvas.drawCircle(c, 9, Paint()..style = PaintingStyle.stroke..color = C.lime..strokeWidth = 3.5);
    }
  }

  void _pill(Canvas canvas, Offset c, String text) {
    final tp = TextPainter(
        text: TextSpan(text: text, style: t(11.5, color: Colors.white, w: FontWeight.w600)), textDirection: TextDirection.ltr)
      ..layout();
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: tp.width + 12, height: tp.height + 5), const Radius.circular(99));
    canvas.drawRRect(r, Paint()..color = const Color(0xE11F2937));
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  void _label(Canvas canvas, Offset at, String text, List<Rect> taken, {bool small = false}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: t(small ? 11 : 12, color: C.charcoal, w: small ? FontWeight.w400 : FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    final rect = Rect.fromLTWH(at.dx - 4, at.dy - 2, tp.width + 8, tp.height + 4);
    for (final r in taken) {
      if (r.overlaps(rect)) return;
    }
    taken.add(rect);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(5)), Paint()..color = const Color(0xEEF3F4F6));
    tp.paint(canvas, at);
  }

  void _peak(Canvas canvas, Offset c, double s) {
    final tri = Path()
      ..moveTo(c.dx, c.dy - s)
      ..lineTo(c.dx + s * 0.9, c.dy + s * 0.7)
      ..lineTo(c.dx - s * 0.9, c.dy + s * 0.7)
      ..close();
    canvas.drawPath(tri, Paint()..color = C.charcoal);
    canvas.drawPath(
        tri,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.white
          ..strokeWidth = 1.6);
  }

  void _eye(Canvas canvas, Offset c, double s) {
    canvas.drawCircle(c, s, Paint()..color = Colors.white);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = C.charcoal
      ..strokeWidth = 1.3;
    canvas.drawCircle(c, s, line);
    final eye = Path()
      ..moveTo(c.dx - s * 0.7, c.dy)
      ..quadraticBezierTo(c.dx, c.dy - s * 0.75, c.dx + s * 0.7, c.dy)
      ..quadraticBezierTo(c.dx, c.dy + s * 0.75, c.dx - s * 0.7, c.dy);
    canvas.drawPath(eye, line);
    canvas.drawCircle(c, s * 0.22, Paint()..color = C.charcoal);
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

/// Compass button: the needle shows where north is; tap to turn north up.
class CompassButton extends StatelessWidget {
  final double rotation;
  final VoidCallback onTap;
  const CompassButton({super.key, required this.rotation, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        elevation: 2,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Tooltip(
            message: 'Arahkan utara ke atas',
            child: SizedBox(
              width: 50,
              height: 50,
              child: Transform.rotate(angle: rotation, child: CustomPaint(painter: _Needle())),
            ),
          ),
        ),
      );
}

class _Needle extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final n = Path()
      ..moveTo(c.dx, c.dy - 16)
      ..lineTo(c.dx + 6, c.dy)
      ..lineTo(c.dx - 6, c.dy)
      ..close();
    final s = Path()
      ..moveTo(c.dx, c.dy + 16)
      ..lineTo(c.dx + 6, c.dy)
      ..lineTo(c.dx - 6, c.dy)
      ..close();
    canvas.drawPath(n, Paint()..color = C.red);
    canvas.drawPath(s, Paint()..color = C.charcoal);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
