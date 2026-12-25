import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../geo.dart';
import '../state.dart';
import '../theme.dart';
import 'sos.dart';

class LainnyaScreen extends StatelessWidget {
  final AppState app;
  final VoidCallback openMap;
  const LainnyaScreen({super.key, required this.app, required this.openMap});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) => ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const ScreenTitle('Lainnya'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: [
            _group([
              _item(Icons.terrain, 'Info gunung', '${app.mountain!.name} · jalur resmi & booking', () => _info(context)),
              _item(Icons.download_done, 'Peta offline', '${app.mountain!.name} tersimpan di aplikasi', () => _soon(context)),
              _item(Icons.contact_phone, 'Kontak darurat', 'Basecamp, Balai TN, SAR, keluarga', () => _soon(context)),
              _item(Icons.health_and_safety, 'Panduan keselamatan', 'Hipotermia, tersesat, badai, P3K', () => _soon(context)),
              _item(Icons.info_outline, 'Tentang & sumber data', 'OpenStreetMap, DEMNAS BIG, Open-Meteo', () => _about(context)),
            ]),
            const SizedBox(height: 14),
            _simulation(context),
            const SizedBox(height: 14),
            Material(
              color: C.redBg,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => showSos(context, app),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: C.red)),
                  child: Row(children: [
                    Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(color: C.red, shape: BoxShape.circle),
                        child: Center(child: Text('SOS', style: h(11, color: Colors.white)))),
                    const SizedBox(width: 12),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Mode darurat', style: t(15, color: C.redText, w: FontWeight.w600)),
                      Text('Koordinat, SMS lokasi, telepon 112', style: t(12.5, color: const Color(0xFFFECACA))),
                    ]),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _group(List<Widget> items) => Container(
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: C.line),
            items[i],
          ]
        ]),
      );

  Widget _item(IconData icon, String title, String sub, VoidCallback onTap) => ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: C.deep, borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, color: C.lime, size: 21),
        ),
        title: Text(title, style: t(15, w: FontWeight.w600)),
        subtitle: Text(sub, style: t(12.5, color: C.muted)),
        trailing: const Icon(Icons.chevron_right, color: C.dim),
      );

  Widget _simulation(BuildContext context) {
    return Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.science_outlined, color: C.lime),
          const SizedBox(width: 10),
          Expanded(child: Text('Simulasi pendakian', style: t(15, w: FontWeight.w600))),
          Switch(
            value: app.simulating,
            onChanged: (v) {
              if (v) {
                app.startSimulation();
                openMap();
              } else {
                app.stopSimulation();
              }
            },
          ),
        ]),
        Text('Mencoba navigasi dan rekam jejak di rumah. Posisi berjalan sendiri di jalur ${app.routeName}.',
            style: t(12.5, color: C.muted)),
        if (app.simulating) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in [30.0, 60.0, 120.0, 300.0])
              ChoiceChip(
                label: Text('${s.round()}×'),
                selected: app.simSpeed == s,
                showCheckmark: false,
                onSelected: (_) => app.setSimSpeed(s),
              ),
            FilterChip(
              label: const Text('Simulasi tersesat'),
              selected: app.simLost,
              onSelected: (_) => app.toggleSimLost(),
            ),
          ]),
        ],
      ]),
    );
  }

  void _soon(BuildContext context) => ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Menu ini hadir di versi berikutnya')));

  void _info(BuildContext context) {
    final m = app.mountain!;
    showModalBottomSheet(
      context: context,
      backgroundColor: C.deep,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.name, style: h(22)),
          Text('${m.summitName} · ${fmtInt(m.summitEle)} mdpl', style: t(13.5, color: C.muted)),
          const SizedBox(height: 14),
          for (final r in m.routeNames.map((n) => m.routes[n]!))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                SizedBox(width: 90, child: Text(r.name, style: t(14.5, w: FontWeight.w600))),
                Expanded(
                    child: Text('${fmtKm(r.lenM)} · naik ${fmtInt(r.gain)} m · ±${fmtHours(r.hours)}',
                        style: t(13.5, color: const Color(0xFFD1D5DB)))),
              ]),
            ),
          const SizedBox(height: 8),
          Text(m.note, style: t(12.5, color: C.muted)),
          const SizedBox(height: 14),
          BigButton('Booking pendakian (situs resmi)', primary: true, onTap: () => launchUrl(Uri.parse(m.booking), mode: LaunchMode.externalApplication)),
        ]),
      ),
    );
  }

  void _about(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: 'Tapak Arah',
      applicationVersion: '0.3.0',
      children: [
        Text(app.mountain!.attribution),
        const SizedBox(height: 8),
        const Text('Selalu bawa peta, kompas, dan ikuti arahan petugas basecamp. Aplikasi ini alat bantu, bukan pengganti pemandu.'),
      ],
    );
  }
}

class SoonScreen extends StatelessWidget {
  final String title, text;
  final IconData icon;
  const SoonScreen({super.key, required this.title, required this.text, required this.icon});
  @override
  Widget build(BuildContext context) => ListView(children: [
        ScreenTitle(title),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Box(
            child: Column(children: [
              const SizedBox(height: 10),
              Icon(icon, size: 48, color: C.lime),
              const SizedBox(height: 12),
              Text('Segera hadir', style: h(20)),
              const SizedBox(height: 6),
              Text(text, textAlign: TextAlign.center, style: t(14, color: C.muted)),
              const SizedBox(height: 10),
            ]),
          ),
        ),
      ]);
}
