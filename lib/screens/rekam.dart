import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../geo.dart';
import '../state.dart';
import '../theme.dart';

class RekamScreen extends StatelessWidget {
  final AppState app;
  final VoidCallback openMap;
  const RekamScreen({super.key, required this.app, required this.openMap});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) => app.rec == RecState.idle ? _idle(context) : _active(context),
    );
  }

  void _msg(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));

  Widget _idle(BuildContext context) {
    final r = app.route!;
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      ScreenTitle('Rekam jejak', sub: '${app.mountain!.name} via ${r.name}'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Rekam pendakian Anda', style: h(19)),
              const SizedBox(height: 8),
              Text('Jarak, naik-turun, waktu, dan titik yang Anda tandai tersimpan sebagai file GPX. '
                  'GPS tetap merekam walau layar mati atau HP di saku — ada notifikasi selama merekam.',
                  style: t(14, color: const Color(0xFFD1D5DB))),
            ]),
          ),
          const SizedBox(height: 12),
          BigButton('Mulai rekam', primary: true, icon: Icons.fiber_manual_record, onTap: () async {
            final err = await app.startRecording();
            if (err != null && context.mounted) _msg(context, err);
          }),
          const SizedBox(height: 10),
          Text(app.simulating ? 'Mode simulasi aktif — rekaman memakai posisi simulasi.' : 'Tips: mulai rekam di basecamp, sebelum berjalan.',
              textAlign: TextAlign.center, style: t(12.5, color: C.muted)),
          const SizedBox(height: 22),
          Row(children: [
            Text('Riwayat pendakian', style: h(19)),
            const Spacer(),
            Text('${app.history.length} rekaman', style: t(12.5, color: C.muted)),
          ]),
          const SizedBox(height: 10),
          if (app.history.isEmpty)
            Text('Belum ada rekaman. Rekaman yang selesai muncul di sini.', style: t(14, color: C.muted))
          else
            ...app.history.map((tr) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _tripTile(context, tr))),
        ]),
      ),
    ]);
  }

  Widget _tripTile(BuildContext context, TripSummary tr) {
    final dur = tr.end.difference(tr.start);
    return Material(
      color: C.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _tripSheet(context, tr),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: C.deep, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.timeline, color: C.lime),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr.title, style: t(15, w: FontWeight.w600)),
              Text(_date(tr.start), style: t(12.5, color: C.muted)),
              Text('${fmtKm(tr.distM)} · +${fmtInt(tr.gain)} m · ${fmtHours(dur.inSeconds / 3600)}',
                  style: t(12.5, color: const Color(0xFFD1D5DB))),
            ])),
            const Icon(Icons.chevron_right, color: C.dim),
          ]),
        ),
      ),
    );
  }

  static const _bulan = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
  String _date(DateTime d) =>
      '${d.day} ${_bulan[d.month - 1]} ${d.year} · ${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

  void _tripSheet(BuildContext context, TripSummary tr) {
    showModalBottomSheet(
      context: context,
      backgroundColor: C.deep,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr.title, style: h(20)),
          const SizedBox(height: 4),
          Text('${_date(tr.start)} · bergerak ${fmtHours(tr.moving.inSeconds / 3600)} · ${tr.waypoints} titik ditandai',
              style: t(13, color: C.muted)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Stat(fmtKm(tr.distM), 'jarak')),
            Expanded(child: Stat('+${fmtInt(tr.gain)}', 'm naik')),
            Expanded(child: Stat('−${fmtInt(tr.loss)}', 'm turun')),
          ]),
          const SizedBox(height: 16),
          BigButton('Ekspor GPX', primary: true, icon: Icons.download, onTap: () async {
            await Share.shareXFiles([XFile(tr.file, mimeType: 'application/gpx+xml')], subject: tr.title, text: tr.title);
          }),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: BigButton('Tampilkan di peta', onTap: () async {
              await app.showTrip(tr);
              if (c.mounted) Navigator.pop(c);
              openMap();
            })),
            const SizedBox(width: 10),
            Expanded(
                child: BigButton('Hapus', onTap: () async {
              final ok = await showDialog<bool>(
                context: c,
                builder: (d) => AlertDialog(
                  title: const Text('Hapus rekaman?'),
                  content: Text('${tr.title} akan dihapus permanen dari HP ini, termasuk file GPX-nya.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
                    TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Hapus')),
                  ],
                ),
              );
              if (ok == true) {
                await app.deleteTrip(tr);
                if (c.mounted) Navigator.pop(c);
              }
            })),
          ]),
        ]),
      ),
    );
  }

  Widget _active(BuildContext context) {
    final paused = app.rec == RecState.paused;
    final rate = app.climbRate;
    return Column(children: [
      Expanded(
        child: ListView(padding: EdgeInsets.zero, children: [
          ScreenTitle('Rekam jejak',
              sub: '${app.mountain!.name} via ${app.routeName} · mulai ${app.recStart!.hour.toString().padLeft(2, '0')}.${app.recStart!.minute.toString().padLeft(2, '0')}'),
          if (app.restoredRecording && paused)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Box(
                  color: const Color(0xFF3B3212),
                  child: Text('Rekaman sebelumnya dipulihkan. Tekan Lanjut untuk meneruskan.', style: t(13.5))),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Box(
              child: Row(children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(color: paused ? C.muted : C.red, shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Text(paused ? 'Dijeda' : 'Sedang merekam', style: t(15, w: FontWeight.w600)),
                const Spacer(),
                Flexible(
                    child: Text(app.gpsStatus,
                        style: t(12.5, color: app.gpsWeak ? C.redText : C.muted), overflow: TextOverflow.ellipsis)),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Center(child: Text(fmtClock(app.elapsed), style: h(56, color: paused ? C.muted : C.lime))),
          Center(child: Text('durasi (bergerak ${fmtClock(app.recMoving)})', style: t(12.5, color: C.muted))),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.35,
              children: [
                Box(child: Stat(fmtKm(app.recDist).replaceAll(' km', ''), app.recDist < 1000 ? 'm' : 'km')),
                Box(child: Stat('+${fmtInt(app.recGain)}', 'm naik')),
                Box(child: Stat(app.ele == null ? '—' : fmtInt(app.ele!), 'm ketinggian', size: 21)),
                Box(child: Stat('−${fmtInt(app.recLoss)}', 'm turun', size: 21)),
                Box(child: Stat(rate == null ? '—' : fmtInt(rate), 'm/jam naik', size: 21)),
                Box(child: Stat('${app.waypoints.length}', 'titik ditandai', size: 21)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Profil elevasi rekaman', style: t(12.5, color: C.muted)),
                const SizedBox(height: 8),
                SizedBox(height: 76, child: CustomPaint(size: Size.infinite, painter: _Profile(app))),
                const SizedBox(height: 4),
                Text('Garis abu-abu = sisa jalur ${app.routeName} ke puncak', style: t(12, color: C.muted)),
              ]),
            ),
          ),
          const SizedBox(height: 16),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Row(children: [
          Expanded(
              flex: 10,
              child: BigButton(paused ? 'Lanjut' : 'Jeda',
                  icon: paused ? Icons.play_arrow : Icons.pause, onTap: paused ? app.resumeRecording : app.pauseRecording)),
          const SizedBox(width: 10),
          Expanded(flex: 10, child: BigButton('Tandai', icon: Icons.flag, onTap: () => _mark(context))),
          const SizedBox(width: 10),
          Expanded(flex: 13, child: BigButton('Selesai & simpan', primary: true, onTap: () => _finish(context))),
        ]),
      ),
    ]);
  }

  Future<void> _mark(BuildContext context) async {
    final c = TextEditingController();
    final presets = ['Mata air', 'Tempat camp', 'Persimpangan', 'Bahaya', 'Pemandangan'];
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Tandai titik ini'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Wrap(
              spacing: 6,
              runSpacing: 6,
              children: presets.map((p) => ActionChip(label: Text(p), onPressed: () => Navigator.pop(d, p))).toList()),
          const SizedBox(height: 10),
          TextField(controller: c, decoration: const InputDecoration(hintText: 'Atau tulis nama sendiri')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Simpan')),
        ],
      ),
    );
    if (name != null) {
      app.addWaypoint(name);
      if (context.mounted) _msg(context, 'Titik "${name.isEmpty ? 'Titik ${app.waypoints.length}' : name}" ditandai');
    }
  }

  Future<void> _finish(BuildContext context) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Selesai merekam?'),
        content: Text('${fmtKm(app.recDist)} · +${fmtInt(app.recGain)} m · ${fmtClock(app.elapsed)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, 'discard'), child: const Text('Buang')),
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Lanjut merekam')),
          TextButton(onPressed: () => Navigator.pop(d, 'save'), child: const Text('Simpan')),
        ],
      ),
    );
    if (choice == 'discard') {
      if (!context.mounted) return;
      final sure = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Buang rekaman?'),
          content: const Text('Rekaman ini tidak disimpan dan tidak bisa dikembalikan.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Buang')),
          ],
        ),
      );
      if (sure == true) await app.discardRecording();
    } else if (choice == 'save') {
      final s = await app.finishRecording();
      if (!context.mounted) return;
      _msg(context, s == null ? 'Rekaman terlalu pendek, tidak disimpan' : 'Tersimpan: ${s.title} (${fmtKm(s.distM)})');
      if (s != null && File(s.file).existsSync()) _tripSheet(context, s);
    }
  }
}

class _Profile extends CustomPainter {
  final AppState app;
  _Profile(this.app);
  @override
  void paint(Canvas canvas, Size size) {
    final r = app.route!;
    final pts = app.track;
    final nav = app.nav;
    final doneM = nav?.alongM ?? 0;
    final totalM = (app.recDist + (nav?.remainM ?? r.lenM)).clamp(1.0, 1e9);
    var lo = r.prof.first[1], hi = r.prof.last[1];
    for (final p in r.prof) {
      if (p[1] < lo) lo = p[1];
      if (p[1] > hi) hi = p[1];
    }
    for (final p in pts) {
      if (p.ele < lo) lo = p.ele;
      if (p.ele > hi) hi = p.ele;
    }
    final span = (hi - lo).clamp(50, 1e9);
    double y(double e) => size.height - 4 - (e - lo) / span * (size.height - 8);
    double x(double d) => d / totalM * size.width;

    // Remaining route, from where the hiker is now.
    final rest = Path();
    var first = true;
    for (final p in r.prof) {
      if (p[0] < doneM) continue;
      final px = x(app.recDist + p[0] - doneM), py = y(p[1]);
      if (first) {
        rest.moveTo(px, py);
        first = false;
      } else {
        rest.lineTo(px, py);
      }
    }
    final dash = Paint()
      ..color = C.dim
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in rest.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 4), dash);
      }
    }
    if (pts.length < 2) return;
    final line = Path();
    var acc = 0.0;
    line.moveTo(0, y(pts.first.ele));
    for (var i = 1; i < pts.length; i++) {
      if (app.gaps.contains(i)) {
        line.moveTo(x(acc), y(pts[i].ele));
        continue;
      }
      acc += distM(pts[i - 1].ll, pts[i].ll);
      line.lineTo(x(acc), y(pts[i].ele));
    }
    final area = Path.from(line)
      ..lineTo(x(acc), size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = const Color(0x2EA3E635));
    canvas.drawPath(
        line,
        Paint()
          ..color = C.lime
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
    canvas.drawCircle(Offset(x(acc), y(pts.last.ele)), 4.5, Paint()..color = C.soft);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
