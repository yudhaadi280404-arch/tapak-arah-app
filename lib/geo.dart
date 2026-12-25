import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

/// A point in WGS84 degrees.
class LL {
  final double lon, lat;
  const LL(this.lon, this.lat);
}

const double _mPerDeg = 111320;

/// Distance in metres between two points (equirectangular, fine for a mountain).
double distM(LL a, LL b) {
  final k = math.cos((a.lat + b.lat) / 2 * math.pi / 180);
  return math.sqrt(math.pow((a.lon - b.lon) * k, 2) + math.pow(a.lat - b.lat, 2)) * _mPerDeg;
}

/// Bearing in degrees (0 = north) from a to b.
double bearing(LL a, LL b) {
  final k = math.cos(a.lat * math.pi / 180);
  final dx = (b.lon - a.lon) * k, dy = b.lat - a.lat;
  return (math.atan2(dx, dy) * 180 / math.pi + 360) % 360;
}

String arahMataAngin(double deg) {
  const n = ['utara', 'timur laut', 'timur', 'tenggara', 'selatan', 'barat daya', 'barat', 'barat laut'];
  return n[((deg + 22.5) % 360 ~/ 45)];
}

class Poi {
  final String type, name;
  final LL ll;
  Poi(this.type, this.name, this.ll);
}

class Segment {
  final String group, name;
  final bool official;
  final List<LL> line;
  Segment(this.group, this.name, this.official, this.line);
}

class RoutePoi {
  final String name;
  final double a; // metres along the route
  final String type;
  RoutePoi(this.name, this.a, [this.type = '']);
}

class AlongResult {
  final double d; // metres off the route
  final double a; // metres along the route
  final LL pt; // nearest point on the route
  AlongResult(this.d, this.a, this.pt);
}

class Route {
  final String name;
  final double lenM, gain, hours, startEle;
  final List<List<double>> prof; // [distance m, elevation m]
  final List<double> t; // hours at each profile point
  final List<LL> line;
  final List<double> cum = [];
  List<RoutePoi> pois = [];

  Route(this.name, this.lenM, this.gain, this.hours, this.startEle, this.prof, this.t, this.line) {
    cum.add(0);
    for (var i = 1; i < line.length; i++) {
      cum.add(cum[i - 1] + distM(line[i - 1], line[i]));
    }
  }

  AlongResult along(LL p) {
    var best = AlongResult(1e12, 0, line.first);
    for (var k = 1; k < line.length; k++) {
      final a = line[k - 1], b = line[k];
      final kx = math.cos(p.lat * math.pi / 180);
      final ax = a.lon * kx, ay = a.lat;
      final bx = b.lon * kx - ax, by = b.lat - ay;
      final px = p.lon * kx - ax, py = p.lat - ay;
      final l = bx * bx + by * by;
      var t = l > 0 ? (px * bx + py * by) / l : 0.0;
      t = t.clamp(0.0, 1.0);
      final d = math.sqrt(math.pow(px - t * bx, 2) + math.pow(py - t * by, 2)) * _mPerDeg;
      if (d < best.d) {
        best = AlongResult(d, cum[k - 1] + t * (cum[k] - cum[k - 1]),
            LL(a.lon + (b.lon - a.lon) * t, a.lat + (b.lat - a.lat) * t));
      }
    }
    return best;
  }

  double _interp(List<double> xs, List<double> ys, double x) {
    for (var i = 1; i < xs.length; i++) {
      if (xs[i] >= x) {
        final f = (x - xs[i - 1]) / ((xs[i] - xs[i - 1]) == 0 ? 1 : (xs[i] - xs[i - 1]));
        return ys[i - 1] + f * (ys[i] - ys[i - 1]);
      }
    }
    return ys.last;
  }

  double timeAt(double a) => _interp(prof.map((e) => e[0]).toList(), t, a);
  double elevAt(double a) => _interp(prof.map((e) => e[0]).toList(), prof.map((e) => e[1]).toList(), a);

  /// The point on the route at [a] metres along it.
  LL pointAt(double a) {
    for (var i = 1; i < line.length; i++) {
      if (cum[i] >= a) {
        final f = (a - cum[i - 1]) / ((cum[i] - cum[i - 1]) == 0 ? 1 : (cum[i] - cum[i - 1]));
        return LL(line[i - 1].lon + f * (line[i].lon - line[i - 1].lon),
            line[i - 1].lat + f * (line[i].lat - line[i - 1].lat));
      }
    }
    return line.last;
  }
}

class Mountain {
  final String id, name, summitName, booking, attribution, note;
  final double x0, y0, px;
  final int w, h, gw, gh, gf;
  /// The basemap image includes a printed frame (title, legend) around the map:
  /// [ox], [oy] is where the map area starts inside it, [fw] x [fh] its full size.
  final int ox, oy, fw, fh;
  final LL summit;
  final double summitEle;
  final List<String> routeNames;
  final Map<String, Route> routes;
  final List<Segment> segments;
  final List<Poi> pois;
  final Int16List dem;

  Mountain({
    required this.id,
    required this.name,
    required this.summitName,
    required this.booking,
    required this.attribution,
    required this.note,
    required this.x0,
    required this.y0,
    required this.px,
    required this.w,
    required this.h,
    required this.gw,
    required this.gh,
    required this.gf,
    required this.ox,
    required this.oy,
    required this.fw,
    required this.fh,
    required this.summit,
    required this.summitEle,
    required this.routeNames,
    required this.routes,
    required this.segments,
    required this.pois,
    required this.dem,
  });

  String get basemapAsset => 'assets/mountains/$id/base.jpg';

  /// Position of a coordinate on the basemap image (frame included).
  double toX(double lon) => (lon - x0) / px + ox;
  double toY(double lat) => (y0 - lat) / px + oy;
  double _mx(double lon) => (lon - x0) / px;
  double _my(double lat) => (y0 - lat) / px;

  bool contains(LL p) {
    final x = _mx(p.lon), y = _my(p.lat);
    return x >= 0 && y >= 0 && x < w && y < h;
  }

  /// Ground elevation from the DEM (bilinear), or null outside the map.
  double? elevation(LL p) {
    final gx = _mx(p.lon) / gf, gy = _my(p.lat) / gf;
    if (gx < 0 || gy < 0 || gx >= gw - 1 || gy >= gh - 1) return null;
    final x = gx.floor(), y = gy.floor();
    final fx = gx - x, fy = gy - y;
    double v(int xx, int yy) => dem[yy * gw + xx].toDouble();
    final top = v(x, y) * (1 - fx) + v(x + 1, y) * fx;
    final bot = v(x, y + 1) * (1 - fx) + v(x + 1, y + 1) * fx;
    return top * (1 - fy) + bot * fy;
  }

  static Future<Mountain> load(String id) async {
    final base = 'assets/mountains/$id';
    final meta = jsonDecode(await rootBundle.loadString('$base/meta.json')) as Map<String, dynamic>;
    final routesJ = jsonDecode(await rootBundle.loadString('$base/routes.json')) as Map<String, dynamic>;
    final segJ = jsonDecode(await rootBundle.loadString('$base/segments.json')) as List<dynamic>;
    final poiJ = jsonDecode(await rootBundle.loadString('$base/pois.json')) as List<dynamic>;
    final demBytes = await rootBundle.load('$base/dem.bin');
    final dem = Int16List(demBytes.lengthInBytes ~/ 2);
    for (var i = 0; i < dem.length; i++) {
      dem[i] = demBytes.getInt16(i * 2, Endian.little);
    }

    double d(dynamic v) => (v as num).toDouble();
    List<LL> line(dynamic l) => (l as List).map((p) => LL(d(p[0]), d(p[1]))).toList();

    final pois = poiJ
        .map((p) => Poi(p['type'] as String, (p['name'] ?? '') as String, LL(d(p['lon']), d(p['lat']))))
        .toList();
    final names = (meta['routes'] as List).cast<String>();
    final summitName = meta['summitName'] as String;
    final routes = <String, Route>{};
    for (final n in names) {
      final r = routesJ[n] as Map<String, dynamic>;
      final route = Route(
        n,
        d(r['len_m']),
        d(r['gain']),
        d(r['hours']),
        d(r['start_ele']),
        (r['prof'] as List).map((e) => [d(e[0]), d(e[1])]).toList(),
        (r['t'] as List).map(d).toList(),
        line(r['line']),
      );
      // Named stops along the route, in walking order.
      final list = <RoutePoi>[];
      final numRe = RegExp(r'\s*\(?\d{3,4}\s*mdpl\)?', caseSensitive: false);
      for (final p in pois) {
        if (p.name.isEmpty || RegExp(r'^camp$', caseSensitive: false).hasMatch(p.name)) continue;
        if (p.type == 'viewpoint') continue;
        if (p.type == 'peak' && !RegExp(r'Kenteng|Syarief|Triangulasi').hasMatch(p.name)) continue;
        final al = route.along(p.ll);
        if (al.d < 80) list.add(RoutePoi(p.name.replaceAll(numRe, '').trim(), al.a, p.type));
      }
      list.sort((x, y) => x.a.compareTo(y.a));
      if (list.isEmpty || route.lenM - list.last.a > 60) list.add(RoutePoi(summitName, route.lenM, 'peak'));
      route.pois = list;
      routes[n] = route;
    }
    final s = meta['summit'] as List;
    return Mountain(
      id: id,
      name: meta['name'] as String,
      summitName: summitName,
      booking: meta['booking'] as String,
      attribution: meta['attribution'] as String,
      note: meta['note'] as String,
      x0: d(meta['x0']),
      y0: d(meta['y0']),
      px: d(meta['px']),
      w: meta['W'] as int,
      h: meta['H'] as int,
      gw: meta['gw'] as int,
      gh: meta['gh'] as int,
      gf: meta['gf'] as int,
      ox: (meta['ox'] ?? 0) as int,
      oy: (meta['oy'] ?? 0) as int,
      fw: (meta['fw'] ?? meta['W']) as int,
      fh: (meta['fh'] ?? meta['H']) as int,
      summit: LL(d(s[0]), d(s[1])),
      summitEle: d(s[2]),
      routeNames: names,
      routes: routes,
      segments: segJ
          .map((e) => Segment(e['group'] as String, e['name'] as String, e['official'] as bool, line(e['line'])))
          .toList(),
      pois: pois,
      dem: dem,
    );
  }
}

// ---------- formatting ----------

String fmtKm(double m) {
  if (m < 1000) return '${m.round()} m';
  return '${(m / 1000).toStringAsFixed(m < 10000 ? 2 : 1).replaceAll('.', ',')} km';
}

String fmtInt(num v) {
  final s = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return (v < 0 ? '−' : '') + b.toString();
}

String fmtHours(double h) {
  final mins = (h * 60).round();
  if (mins < 60) return '$mins mnt';
  return '${mins ~/ 60} j ${mins % 60} mnt';
}

String fmtClock(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

String dms(double v, bool isLat) {
  final h = isLat ? (v < 0 ? 'S' : 'U') : (v < 0 ? 'B' : 'T');
  final a = v.abs();
  final deg = a.floor();
  final minF = (a - deg) * 60;
  final min = minF.floor();
  final sec = ((minF - min) * 60).toStringAsFixed(1).replaceAll('.', ',');
  return '$deg°$min\'$sec" $h';
}
