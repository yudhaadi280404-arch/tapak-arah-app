import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

import 'geo.dart';

/// One recorded track point.
class TrackPt {
  final double lat, lon, ele;
  final DateTime time;
  TrackPt(this.lat, this.lon, this.ele, this.time);
  LL get ll => LL(lon, lat);
  Map<String, dynamic> toJson() => {'la': lat, 'lo': lon, 'e': ele, 't': time.millisecondsSinceEpoch};
  static TrackPt fromJson(Map<String, dynamic> j) => TrackPt((j['la'] as num).toDouble(), (j['lo'] as num).toDouble(),
      (j['e'] as num).toDouble(), DateTime.fromMillisecondsSinceEpoch(j['t'] as int));
}

class Waypoint {
  final String name;
  final TrackPt pt;
  Waypoint(this.name, this.pt);
}

/// A finished recording, as listed in the history.
class TripSummary {
  final String file, title;
  final DateTime start, end;
  final double distM, gain, loss;
  final int waypoints;
  final Duration moving;
  TripSummary(this.file, this.title, this.start, this.end, this.distM, this.gain, this.loss, this.waypoints, this.moving);
  Map<String, dynamic> toJson() => {
        'file': file,
        'title': title,
        'start': start.millisecondsSinceEpoch,
        'end': end.millisecondsSinceEpoch,
        'dist': distM,
        'gain': gain,
        'loss': loss,
        'wpt': waypoints,
        'moving': moving.inSeconds,
      };
  static TripSummary fromJson(Map<String, dynamic> j) => TripSummary(
        j['file'] as String,
        j['title'] as String,
        DateTime.fromMillisecondsSinceEpoch(j['start'] as int),
        DateTime.fromMillisecondsSinceEpoch(j['end'] as int),
        (j['dist'] as num).toDouble(),
        (j['gain'] as num).toDouble(),
        (j['loss'] as num).toDouble(),
        j['wpt'] as int,
        Duration(seconds: j['moving'] as int),
      );
}

enum RecState { idle, recording, paused }

class NavInfo {
  final bool onRoute;
  final double offM;
  final double alongM;
  final RoutePoi? next;
  final double nextDist, nextHours, nextGain;
  final double remainM, remainHours, remainGain;
  final double backBearing;
  NavInfo({
    required this.onRoute,
    required this.offM,
    required this.alongM,
    required this.next,
    required this.nextDist,
    required this.nextHours,
    required this.nextGain,
    required this.remainM,
    required this.remainHours,
    required this.remainGain,
    required this.backBearing,
  });
}

class AppState extends ChangeNotifier {
  Mountain? mountain;
  String routeName = 'Selo';

  // Position
  LL? pos;
  double? accuracy;
  double? ele; // from the DEM when on the map, otherwise GPS altitude
  DateTime? posTime;
  String gpsStatus = 'Belum ada posisi';
  bool gpsWeak = false;
  StreamSubscription<Position>? _gpsSub;
  bool _gpsBackground = false;

  // Simulation (to try the app at home)
  bool simulating = false;
  bool simLost = false;
  double simSpeed = 60;
  double _simA = 0;
  Timer? _simTimer;

  // Recording
  RecState rec = RecState.idle;
  final List<TrackPt> track = [];
  final List<Waypoint> waypoints = [];
  /// Indexes in [track] where a new piece starts (not joined to the point before).
  final List<int> gaps = [];
  DateTime? recStart;
  Duration _elapsedBefore = Duration.zero;
  DateTime? _segStart;
  double recDist = 0, recGain = 0, recLoss = 0;
  Duration recMoving = Duration.zero;
  double? _eleRef;
  IOSink? _sink;
  Timer? _tick;

  List<TripSummary> history = [];
  List<TrackPt>? shownTrip; // a past trip drawn on the map

  Route? get route => mountain?.routes[routeName];

  Future<void> init() async {
    mountain = await Mountain.load('merbabu');
    await _loadHistory();
    await _restoreUnfinished();
    notifyListeners();
  }

  void selectRoute(String n) {
    routeName = n;
    if (simulating) _simA = 0;
    notifyListeners();
  }

  // ---------------- GPS ----------------

  Future<String?> startGps() async {
    if (simulating) {
      stopSimulation();
      _resetPosition();
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Lokasi (GPS) di HP masih mati. Nyalakan dulu di pengaturan cepat.';
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return 'Izin lokasi ditolak. Buka Pengaturan → Aplikasi → Tapak Arah → Izin → Lokasi.';
    }
    _listen(background: rec == RecState.recording);
    gpsStatus = 'Mencari sinyal GPS…';
    notifyListeners();
    return null;
  }

  void _listen({required bool background}) {
    _gpsSub?.cancel();
    _gpsBackground = background;
    final settings = AndroidSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 2,
      intervalDuration: const Duration(seconds: 2),
      foregroundNotificationConfig: background
          ? const ForegroundNotificationConfig(
              notificationTitle: 'Tapak Arah sedang merekam jejak',
              notificationText: 'GPS tetap jalan walau layar mati. Buka aplikasi untuk berhenti.',
              enableWakeLock: true,
              setOngoing: true,
            )
          : null,
    );
    _gpsSub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (p) => _onFix(LL(p.longitude, p.latitude), p.accuracy, p.altitude, p.timestamp, false),
      onError: (Object e) {
        gpsWeak = true;
        gpsStatus = pos == null ? 'GPS belum dapat posisi' : 'Sinyal GPS lemah';
        notifyListeners();
      },
    );
  }

  bool get gpsActive => _gpsSub != null;

  /// Forget the last fix, e.g. when switching between simulation and real GPS,
  /// so the recording does not draw a jump between the two.
  void _resetPosition() {
    pos = null;
    accuracy = null;
    ele = null;
    _breakNext = true;
  }

  bool _breakNext = false;

  bool get outsideMap => pos != null && mountain != null && !mountain!.contains(pos!);

  /// Straight-line distance to the start of the selected route.
  double? get distToStart => (pos == null || route == null) ? null : distM(pos!, route!.line.first);

  void stopGps() {
    _gpsSub?.cancel();
    _gpsSub = null;
  }

  void _onFix(LL p, double acc, double alt, DateTime t, bool simulated) {
    final m = mountain;
    pos = p;
    accuracy = acc;
    posTime = t;
    ele = (m != null && m.contains(p)) ? (m.elevation(p) ?? alt) : alt;
    gpsWeak = acc > 30;
    final where = (m != null && !m.contains(p)) ? 'Di luar area peta ${m.name}' : null;
    gpsStatus = where ?? (simulated ? 'Simulasi' : 'GPS ±${acc.round()} m');
    if (rec == RecState.recording && acc <= 35) _addPoint(TrackPt(p.lat, p.lon, ele ?? alt, t));
    notifyListeners();
  }

  NavInfo? get nav {
    final r = route, p = pos;
    if (r == null || p == null || outsideMap) return null;
    final al = r.along(p);
    final a = al.a;
    RoutePoi? next;
    for (final q in r.pois) {
      if (q.a > a + 20) {
        next = q;
        break;
      }
    }
    final nd = next == null ? 0.0 : next.a - a;
    final nh = next == null ? 0.0 : (r.timeAt(next.a) - r.timeAt(a)).clamp(0, 99).toDouble();
    final ng = next == null ? 0.0 : (r.elevAt(next.a) - r.elevAt(a)).clamp(0, 9999).toDouble();
    return NavInfo(
      onRoute: al.d <= 40,
      offM: al.d,
      alongM: a,
      next: next,
      nextDist: nd,
      nextHours: nh,
      nextGain: ng,
      remainM: (r.lenM - a).clamp(0, 1e9).toDouble(),
      remainHours: (r.timeAt(r.lenM) - r.timeAt(a)).clamp(0, 99).toDouble(),
      remainGain: (r.elevAt(r.lenM) - r.elevAt(a)).clamp(0, 9999).toDouble(),
      backBearing: bearing(p, al.pt),
    );
  }

  // ---------------- Simulation ----------------

  void startSimulation() {
    if (gpsActive) {
      stopGps();
      _resetPosition();
    }
    simulating = true;
    simLost = false;
    _simA = 0;
    _simTimer?.cancel();
    _simTimer = Timer.periodic(const Duration(seconds: 1), (_) => _simStep());
    _simStep();
  }

  void stopSimulation() {
    _simTimer?.cancel();
    _simTimer = null;
    simulating = false;
    simLost = false;
    gpsStatus = 'Simulasi selesai';
    notifyListeners();
  }

  void toggleSimLost() {
    simLost = !simLost;
    notifyListeners();
  }

  void setSimSpeed(double s) {
    simSpeed = s;
    notifyListeners();
  }

  double _simOff = 0;
  void _simStep() {
    final r = route;
    if (r == null) return;
    // Walking speed follows the route's time estimate.
    final hoursTotal = r.timeAt(r.lenM);
    final mps = hoursTotal > 0 ? r.lenM / (hoursTotal * 3600) : 0.5;
    _simA = (_simA + mps * simSpeed).clamp(0, r.lenM).toDouble();
    _simOff = simLost ? (_simOff + 8).clamp(0, 90).toDouble() : (_simOff - 15).clamp(0, 90).toDouble();
    var p = r.pointAt(_simA);
    if (_simOff > 0) {
      final q = r.pointAt((_simA + 10).clamp(0, r.lenM).toDouble());
      final dx = q.lon - p.lon, dy = q.lat - p.lat;
      final len = (dx * dx + dy * dy) == 0 ? 1.0 : (dx * dx + dy * dy);
      final k = _simOff / 111320 / math.sqrt(len);
      p = LL(p.lon - dy * k, p.lat + dx * k);
    }
    _onFix(p, 6, 0, DateTime.now(), true);
    if (_simA >= r.lenM) {
      _simTimer?.cancel();
      gpsStatus = 'Simulasi tiba di puncak';
      notifyListeners();
    }
  }

  // ---------------- Recording ----------------

  Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/tracks');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Duration get elapsed {
    if (recStart == null) return Duration.zero;
    if (rec == RecState.recording && _segStart != null) return _elapsedBefore + DateTime.now().difference(_segStart!);
    return _elapsedBefore;
  }

  double? get climbRate {
    // metres climbed per hour of moving time
    if (recMoving.inMinutes < 2) return null;
    return recGain / (recMoving.inSeconds / 3600);
  }

  Future<String?> startRecording() async {
    if (!simulating) {
      final err = await startGps();
      if (err != null) return err;
    }
    track.clear();
    waypoints.clear();
    gaps.clear();
    _breakNext = false;
    recDist = recGain = recLoss = 0;
    recMoving = Duration.zero;
    _eleRef = null;
    _elapsedBefore = Duration.zero;
    recStart = DateTime.now();
    _segStart = recStart;
    rec = RecState.recording;
    final d = await _dir();
    _sink = File('${d.path}/current.jsonl').openWrite(mode: FileMode.write);
    _sink!.writeln(jsonEncode({'start': recStart!.millisecondsSinceEpoch, 'route': routeName}));
    if (!simulating) _listen(background: true);
    _startTick();
    if (pos != null && (accuracy ?? 99) <= 35 && posTime != null && DateTime.now().difference(posTime!).inSeconds < 20) {
      _addPoint(TrackPt(pos!.lat, pos!.lon, ele ?? 0, DateTime.now()));
    }
    notifyListeners();
    return null;
  }

  void _startTick() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => notifyListeners());
  }

  void pauseRecording() {
    if (rec != RecState.recording) return;
    _elapsedBefore = elapsed;
    _segStart = null;
    rec = RecState.paused;
    _sink?.writeln(jsonEncode({'pause': DateTime.now().millisecondsSinceEpoch}));
    if (gpsActive && _gpsBackground) _listen(background: false);
    notifyListeners();
  }

  void resumeRecording() {
    if (rec != RecState.paused) return;
    _segStart = DateTime.now();
    rec = RecState.recording;
    if (gpsActive) _listen(background: true);
    _startTick();
    notifyListeners();
  }

  void _addPoint(TrackPt p) {
    if (track.isNotEmpty) {
      final last = track.last;
      final dm = distM(last.ll, p.ll);
      if (dm < 3) return; // ignore GPS jitter while standing still
      final dt = p.time.difference(last.time);
      final secs = dt.inMilliseconds / 1000;
      // A jump no hiker can make (source switched, or a wild GPS fix):
      // start a new piece of track instead of counting it.
      final jump = _breakNext || dm > 2000 || (secs > 0 && dm / secs > 15 && dm > 150);
      _breakNext = false;
      if (jump) {
        track.add(p);
        gaps.add(track.length - 1);
        _eleRef = p.ele;
        _sink?.writeln(jsonEncode({'gap': 1, ...p.toJson()}));
        return;
      }
      recDist += dm;
      if (secs > 0 && dm / secs > 0.25 && secs < 120) recMoving += dt;
    }
    // Climb with a 4 m dead band so noise does not inflate the total.
    _eleRef ??= p.ele;
    final diff = p.ele - _eleRef!;
    if (diff >= 4) {
      recGain += diff;
      _eleRef = p.ele;
    } else if (diff <= -4) {
      recLoss += -diff;
      _eleRef = p.ele;
    }
    track.add(p);
    _sink?.writeln(jsonEncode(p.toJson()));
  }

  void addWaypoint(String name) {
    final p = track.isNotEmpty ? track.last : (pos == null ? null : TrackPt(pos!.lat, pos!.lon, ele ?? 0, DateTime.now()));
    if (p == null) return;
    final w = Waypoint(name.isEmpty ? 'Titik ${waypoints.length + 1}' : name, p);
    waypoints.add(w);
    _sink?.writeln(jsonEncode({'wpt': w.name, ...p.toJson()}));
    notifyListeners();
  }

  Future<TripSummary?> finishRecording() async {
    if (rec == RecState.idle) return null;
    final end = DateTime.now();
    _tick?.cancel();
    await _sink?.flush();
    await _sink?.close();
    _sink = null;
    if (gpsActive) _listen(background: false);
    final d = await _dir();
    TripSummary? sum;
    if (track.length >= 2) {
      final stamp = recStart!.toIso8601String().replaceAll(':', '-').split('.').first;
      final file = '${d.path}/tapakarah_$stamp.gpx';
      final title = '${mountain?.name ?? 'Pendakian'} via $routeName';
      await File(file).writeAsString(toGpx(title, track, waypoints, gaps));
      sum = TripSummary(file, title, recStart!, end, recDist, recGain, recLoss, waypoints.length, recMoving);
      history.insert(0, sum);
      await _saveHistory();
    }
    final cur = File('${d.path}/current.jsonl');
    if (await cur.exists()) await cur.delete();
    rec = RecState.idle;
    recStart = null;
    notifyListeners();
    return sum;
  }

  Future<void> discardRecording() async {
    _tick?.cancel();
    await _sink?.close();
    _sink = null;
    final d = await _dir();
    final cur = File('${d.path}/current.jsonl');
    if (await cur.exists()) await cur.delete();
    track.clear();
    waypoints.clear();
    gaps.clear();
    rec = RecState.idle;
    recStart = null;
    if (gpsActive) _listen(background: false);
    notifyListeners();
  }

  /// If the app was closed while recording, bring the points back (paused).
  Future<void> _restoreUnfinished() async {
    try {
      final d = await _dir();
      final cur = File('${d.path}/current.jsonl');
      if (!await cur.exists()) return;
      final lines = await cur.readAsLines();
      if (lines.isEmpty) return;
      final head = jsonDecode(lines.first) as Map<String, dynamic>;
      recStart = DateTime.fromMillisecondsSinceEpoch(head['start'] as int);
      routeName = (head['route'] as String?) ?? routeName;
      final pts = <TrackPt>[];
      for (final l in lines.skip(1)) {
        final j = jsonDecode(l) as Map<String, dynamic>;
        if (j.containsKey('pause')) continue;
        if (j.containsKey('gap')) _breakNext = true;
        final p = TrackPt.fromJson(j);
        if (j.containsKey('wpt')) {
          waypoints.add(Waypoint(j['wpt'] as String, p));
        } else {
          pts.add(p);
        }
      }
      track.clear();
      gaps.clear();
      final sink = _sink;
      _sink = null; // do not write the restored points twice
      for (final p in pts) {
        _addPoint(p);
      }
      _sink = sink;
      _elapsedBefore = pts.isEmpty ? Duration.zero : pts.last.time.difference(recStart!);
      rec = RecState.paused;
      _sink = cur.openWrite(mode: FileMode.append);
      restoredRecording = true;
    } catch (_) {}
  }

  bool restoredRecording = false;

  // ---------------- History ----------------

  Future<void> _loadHistory() async {
    try {
      final f = File('${(await _dir()).path}/index.json');
      if (!await f.exists()) return;
      history = (jsonDecode(await f.readAsString()) as List)
          .map((e) => TripSummary.fromJson(e as Map<String, dynamic>))
          .where((t) => File(t.file).existsSync())
          .toList();
    } catch (_) {}
  }

  Future<void> _saveHistory() async {
    final f = File('${(await _dir()).path}/index.json');
    await f.writeAsString(jsonEncode(history.map((e) => e.toJson()).toList()));
  }

  Future<void> deleteTrip(TripSummary t) async {
    history.remove(t);
    final f = File(t.file);
    if (await f.exists()) await f.delete();
    await _saveHistory();
    notifyListeners();
  }

  Future<void> showTrip(TripSummary? t) async {
    if (t == null) {
      shownTrip = null;
    } else {
      shownTrip = parseGpx(await File(t.file).readAsString());
    }
    notifyListeners();
  }
}

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

String toGpx(String title, List<TrackPt> pts, List<Waypoint> wpts, [List<int> gaps = const []]) {
  final b = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<gpx version="1.1" creator="Tapak Arah" xmlns="http://www.topografix.com/GPX/1/1">')
    ..writeln('  <metadata><name>${_esc(title)}</name><time>${pts.first.time.toUtc().toIso8601String()}</time></metadata>');
  for (final w in wpts) {
    b.writeln('  <wpt lat="${w.pt.lat.toStringAsFixed(6)}" lon="${w.pt.lon.toStringAsFixed(6)}"><ele>${w.pt.ele.toStringAsFixed(1)}</ele>'
        '<time>${w.pt.time.toUtc().toIso8601String()}</time><name>${_esc(w.name)}</name></wpt>');
  }
  b.writeln('  <trk><name>${_esc(title)}</name><trkseg>');
  for (var i = 0; i < pts.length; i++) {
    final p = pts[i];
    if (gaps.contains(i)) b.writeln('  </trkseg><trkseg>');
    b.writeln('    <trkpt lat="${p.lat.toStringAsFixed(6)}" lon="${p.lon.toStringAsFixed(6)}"><ele>${p.ele.toStringAsFixed(1)}</ele>'
        '<time>${p.time.toUtc().toIso8601String()}</time></trkpt>');
  }
  b
    ..writeln('  </trkseg></trk>')
    ..writeln('</gpx>');
  return b.toString();
}

List<TrackPt> parseGpx(String s) {
  final re = RegExp(r'<trkpt lat="([-\d.]+)" lon="([-\d.]+)"><ele>([-\d.]+)</ele><time>([^<]+)</time>');
  return re
      .allMatches(s)
      .map((m) => TrackPt(double.parse(m[1]!), double.parse(m[2]!), double.parse(m[3]!), DateTime.parse(m[4]!).toLocal()))
      .toList();
}
