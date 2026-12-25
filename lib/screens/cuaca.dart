import 'package:flutter/material.dart';

import '../geo.dart';
import '../state.dart';
import '../theme.dart';
import '../weather.dart';

class CuacaScreen extends StatefulWidget {
  final AppState app;
  const CuacaScreen({super.key, required this.app});
  @override
  State<CuacaScreen> createState() => _CuacaScreenState();
}

class _CuacaScreenState extends State<CuacaScreen> {
  bool summit = true;
  final Map<String, Forecast?> _data = {};
  bool _loading = false;
  String? _error;

  AppState get app => widget.app;
  String get _key => summit ? 'puncak' : 'basecamp_${app.routeName}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    final key = _key;
    if (!_data.containsKey(key)) _data[key] = await WeatherService.cached(key);
    final f = _data[key];
    final stale = f == null || DateTime.now().difference(f.fetched).inMinutes > 60;
    if (mounted) setState(() {});
    if (!refresh && !stale) return;
    final m = app.mountain!, r = app.route!;
    final ll = summit ? m.summit : r.line.first;
    final ele = summit ? m.summitEle : r.startEle;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _data[key] = await WeatherService.fetch(key, ll.lat, ll.lon, ele);
    } catch (e) {
      _error = 'Tidak bisa memperbarui (tidak ada sinyal internet).';
    }
    if (mounted) setState(() => _loading = false);
  }

  static const _hari = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 2) return 'baru saja';
    if (d.inMinutes < 60) return '${d.inMinutes} menit lalu';
    if (d.inHours < 24) return '${d.inHours} jam lalu';
    return '${d.inDays} hari lalu';
  }

  @override
  Widget build(BuildContext context) {
    final f = _data[_key];
    final r = app.route!;
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        ScreenTitle('Cuaca',
            sub: f == null
                ? (_loading ? 'Mengambil prakiraan…' : 'Belum ada data')
                : 'Diperbarui ${_ago(f.fetched)} · tersimpan untuk offline'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: C.deep, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                _seg('Basecamp ${r.name} ${fmtInt(r.startEle)} m', !summit, () {
                  setState(() => summit = false);
                  _load();
                }),
                _seg('Puncak ${fmtInt(app.mountain!.summitEle)} m', summit, () {
                  setState(() => summit = true);
                  _load();
                }),
              ]),
            ),
            if (_loading) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator(minHeight: 3)),
            if (_error != null)
              Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: t(13, color: C.redText))),
            const SizedBox(height: 12),
            if (f == null && !_loading)
              Box(
                child: Column(children: [
                  const Icon(Icons.cloud_off, color: C.muted, size: 40),
                  const SizedBox(height: 8),
                  Text('Buka tab ini sekali saat ada sinyal (misalnya di basecamp). Prakiraan akan tersimpan dan bisa dibaca di jalur.',
                      textAlign: TextAlign.center, style: t(14, color: C.muted)),
                  const SizedBox(height: 10),
                  BigButton('Coba lagi', onTap: () => _load(refresh: true)),
                ]),
              ),
            if (f != null) ..._body(f),
          ]),
        ),
      ]),
    );
  }

  Widget _seg(String text, bool sel, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(color: sel ? C.lime : Colors.transparent, borderRadius: BorderRadius.circular(9)),
            child: Text(text,
                textAlign: TextAlign.center,
                style: t(13, color: sel ? C.charcoal : C.muted, w: sel ? FontWeight.w600 : FontWeight.w400)),
          ),
        ),
      );

  List<Widget> _body(Forecast f) {
    final i = f.nowIndex;
    final (desc, icon) = describe(f.hCode[i]);
    final alerts = alertsFor(f, summit: summit);
    final hours = <int>[for (var k = i; k < (i + 24).clamp(0, f.hTime.length); k += 2) k];
    return [
      for (final a in alerts)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Box(
            color: a.severe ? C.redBg : const Color(0xFF3B3212),
            border: a.severe ? C.red : const Color(0xFFB45309),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('⚠ ${a.title}', style: t(15, color: a.severe ? C.redText : const Color(0xFFFCD34D), w: FontWeight.w600)),
              const SizedBox(height: 3),
              Text(a.text, style: t(13, color: a.severe ? const Color(0xFFFECACA) : const Color(0xFFFDE68A))),
            ]),
          ),
        ),
      Box(
        child: Row(children: [
          Icon(icon, size: 46, color: f.hCode[i] >= 95 ? C.redText : C.lime),
          const SizedBox(width: 14),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${f.hTemp[i].round()}°C', style: h(40)),
            Text('$desc · terasa ${f.hFeels[i].round()}°C', style: t(13.5, color: const Color(0xFFD1D5DB))),
            Text('Angin ${f.hWind[i].round()} km/j dari ${arahMataAngin(f.hWindDir[i].toDouble())} · hembusan ${f.hGust[i].round()}',
                style: t(12.5, color: C.muted)),
          ])),
        ]),
      ),
      const SizedBox(height: 12),
      Box(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final k in hours)
              Container(
                width: 54,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                    color: f.hProb[k] >= 70 ? const Color(0xFF3A2A2A) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  Text(k == i ? 'Kini' : '${f.hTime[k].hour.toString().padLeft(2, '0')}.00', style: t(12, color: C.muted)),
                  const SizedBox(height: 4),
                  Icon(describe(f.hCode[k]).$2, size: 22, color: f.hCode[k] >= 95 ? C.redText : C.soft),
                  const SizedBox(height: 4),
                  Text('${f.hTemp[k].round()}°', style: t(14, w: FontWeight.w600)),
                  Text('${f.hProb[k]}%', style: t(11.5, color: f.hProb[k] >= 50 ? C.redText : C.muted)),
                ]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Box(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Column(children: [
          for (var d = 0; d < f.dDate.length; d++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: d == 0 ? null : const Border(top: BorderSide(color: C.line))),
              child: Row(children: [
                SizedBox(
                    width: 66,
                    child: Text(d == 0 ? 'Hari ini' : '${_hari[f.dDate[d].weekday - 1]} ${f.dDate[d].day}',
                        style: t(14, w: FontWeight.w600))),
                Icon(describe(f.dCode[d]).$2, size: 20, color: f.dCode[d] >= 95 ? C.redText : C.soft),
                const SizedBox(width: 8),
                Expanded(child: Text(describe(f.dCode[d]).$1, style: t(13, color: const Color(0xFFD1D5DB)))),
                Text('${f.dMin[d].round()}° / ${f.dMax[d].round()}°', style: t(13.5)),
                SizedBox(
                    width: 48,
                    child: Text('${f.dProb[d]}%',
                        textAlign: TextAlign.right, style: t(12.5, color: f.dProb[d] >= 60 ? C.redText : C.muted))),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      Box(
        child: Row(children: [
          const Icon(Icons.wb_twilight, color: C.lime),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
                'Matahari terbit ${_clock(f.dSunrise[0])} · terbenam ${_clock(f.dSunset[0])}. '
                'Hujan dan petir di gunung tropis paling sering siang–sore: usahakan sampai puncak pagi hari.',
                style: t(13, color: const Color(0xFFD1D5DB))),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      Text('Prakiraan model Open-Meteo untuk ketinggian ${fmtInt(f.elevation)} m, bukan peringatan resmi BMKG. '
          'Selalu ikuti informasi petugas basecamp.', style: t(11.5, color: C.dim)),
    ];
  }

  String _clock(DateTime t) => '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';
}
