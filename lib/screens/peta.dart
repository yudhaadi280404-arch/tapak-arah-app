import 'package:flutter/material.dart';

import '../geo.dart';
import '../map_view.dart';
import '../state.dart';
import '../theme.dart';
import 'sos.dart';

class PetaScreen extends StatefulWidget {
  final AppState app;
  const PetaScreen({super.key, required this.app});
  @override
  State<PetaScreen> createState() => _PetaScreenState();
}

class _PetaScreenState extends State<PetaScreen> {
  final mapKey = GlobalKey<MapViewState>();
  double _rot = 0;
  AppState get app => widget.app;

  Future<void> _gps() async {
    final err = await app.startGps();
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    } else {
      mapKey.currentState?.follow = true;
      if (app.pos != null) mapKey.currentState?.centerOn(app.pos!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(child: MapView(key: mapKey, app: app, onRotate: (r) => setState(() => _rot = r))),
      SafeArea(
        child: AnimatedBuilder(
          animation: app,
          builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), child: _topCard()),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Wrap(spacing: 8, runSpacing: 6, children: [
                _chip(app.gpsStatus, dark: true, warn: app.gpsWeak),
                if (app.rec != RecState.idle)
                  _chip('${app.rec == RecState.paused ? '❚❚ JEDA' : '● REKAM'} ${fmtClock(app.elapsed)} · ${fmtKm(app.recDist)}',
                      red: true),
                if (app.simulating) _chip('Simulasi ${app.simSpeed.round()}×', dark: true),
              ]),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                _sos(),
                const Spacer(),
                Column(children: [
                  CompassButton(rotation: _rot, onTap: () => mapKey.currentState?.northUp()),
                  _tool(Icons.my_location, 'Lokasi saya', _gps, active: app.gpsActive),
                  _tool(Icons.route, 'Lihat seluruh jalur', () => mapKey.currentState?.showRoute()),
                  _tool(Icons.fit_screen, 'Lihat seluruh peta & keterangan', () => mapKey.currentState?.showWholeMap()),
                  _tool(Icons.add, 'Perbesar', () => mapKey.currentState?.zoom(1.5)),
                  _tool(Icons.remove, 'Perkecil', () => mapKey.currentState?.zoom(1 / 1.5)),
                ]),
              ]),
            ),
            _routeChips(),
          ]),
        ),
      ),
    ]);
  }

  Widget _topCard() {
    final n = app.nav;
    final r = app.route!;
    if (app.outsideMap) {
      final d = app.distToStart;
      return Box(
        color: C.charcoal,
        child: Row(children: [
          const Icon(Icons.travel_explore, color: C.lime, size: 30),
          const SizedBox(width: 12),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Di luar area peta', style: t(12, color: C.muted)),
            Text('${app.mountain!.name.replaceFirst('Gunung ', '')} via ${r.name}', style: h(22)),
            Text(d == null ? 'Navigasi aktif saat Anda tiba di area gunung'
                : '±${fmtKm(d)} ke basecamp ${r.name} (garis lurus)', style: t(13.5, color: const Color(0xFFD1D5DB))),
          ])),
        ]),
      );
    }
    if (n == null) {
      return Box(
        color: C.charcoal,
        child: Row(children: [
          const Icon(Icons.flag, color: C.lime, size: 30),
          const SizedBox(width: 12),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Jalur terpilih', style: t(12, color: C.muted)),
            Text('${app.mountain!.name.replaceFirst('Gunung ', '')} via ${r.name}', style: h(22)),
            Text('${fmtKm(r.lenM)} · naik ${fmtInt(r.gain)} m · ±${fmtHours(r.hours)}', style: t(13.5, color: const Color(0xFFD1D5DB))),
          ])),
        ]),
      );
    }
    if (!n.onRoute) {
      return Box(
        color: C.redBg,
        border: C.red,
        child: Row(children: [
          Transform.rotate(
              angle: n.backBearing * 3.14159265 / 180, child: const Icon(Icons.arrow_upward, color: C.redText, size: 34)),
          const SizedBox(width: 12),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Keluar jalur', style: t(12, color: C.redText)),
            Text('±${fmtKm(n.offM)} dari jalur', style: h(22, color: Colors.white)),
            Text('Kembali ke jalur ${r.name} ke arah ${arahMataAngin(n.backBearing)}', style: t(13.5, color: C.redText)),
          ])),
        ]),
      );
    }
    final next = n.next;
    return Box(
      color: C.charcoal,
      child: Row(children: [
        const Icon(Icons.arrow_upward, color: C.lime, size: 32),
        const SizedBox(width: 12),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(next == null ? 'Tujuan' : 'Berikutnya', style: t(12, color: C.muted)),
          Text(next?.name ?? 'Anda di puncak', style: h(22), maxLines: 1, overflow: TextOverflow.ellipsis),
          if (next != null)
            Text('${fmtKm(n.nextDist)} · ±${fmtHours(n.nextHours)} · naik ${fmtInt(n.nextGain)} m',
                style: t(13.5, color: const Color(0xFFD1D5DB))),
        ])),
      ]),
    );
  }

  Widget _chip(String text, {bool dark = false, bool red = false, bool warn = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: red ? C.red : (warn ? const Color(0xFF92400E) : (dark ? C.charcoal : C.soft)),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(text, style: t(12.5, color: red || dark || warn ? Colors.white : C.charcoal, w: FontWeight.w600)),
      );

  Widget _tool(IconData icon, String tip, VoidCallback onTap, {bool active = false}) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Material(
          color: active ? C.lime : Colors.white,
          borderRadius: BorderRadius.circular(14),
          elevation: 2,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Tooltip(message: tip, child: SizedBox(width: 50, height: 50, child: Icon(icon, color: C.charcoal))),
          ),
        ),
      );

  Widget _sos() => Material(
        color: C.red,
        shape: const CircleBorder(),
        elevation: 4,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => showSos(context, app),
          child: SizedBox(width: 66, height: 66, child: Center(child: Text('SOS', style: h(18, color: Colors.white)))),
        ),
      );

  Widget _routeChips() => Container(
        color: const Color(0xE61F2937),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: app.mountain!.routeNames.map((n) {
              final sel = n == app.routeName;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(n),
                  selected: sel,
                  showCheckmark: false,
                  labelStyle: t(14, color: sel ? C.charcoal : C.soft, w: FontWeight.w600),
                  selectedColor: C.lime,
                  backgroundColor: C.card,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onSelected: (_) {
                    app.selectRoute(n);
                    mapKey.currentState?.showRoute();
                  },
                ),
              );
            }).toList(),
          ),
        ),
      );
}
