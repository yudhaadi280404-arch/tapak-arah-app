import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../geo.dart';
import '../state.dart';
import '../theme.dart';

Future<void> showSos(BuildContext context, AppState app) {
  return Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => SosScreen(app: app)));
}

class SosScreen extends StatelessWidget {
  final AppState app;
  const SosScreen({super.key, required this.app});

  String _message() {
    final p = app.pos;
    if (p == null) return 'DARURAT pendakian ${app.mountain?.name ?? ''}. Posisi belum diketahui, jalur ${app.routeName}.';
    final e = app.ele == null ? '' : ', ketinggian ±${fmtInt(app.ele!)} m';
    return 'DARURAT pendakian ${app.mountain?.name ?? ''} jalur ${app.routeName}. '
        'Posisi saya ${dms(p.lat, true)} ${dms(p.lon, false)}$e. '
        'Peta: https://maps.google.com/?q=${p.lat.toStringAsFixed(6)},${p.lon.toStringAsFixed(6)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = app.pos;
    return Scaffold(
      backgroundColor: const Color(0xFF2A1215),
      appBar: AppBar(backgroundColor: Colors.transparent, title: Text('Mode darurat', style: h(20))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Tetap tenang. Berhenti di tempat aman, jangan berpencar dari rombongan.', style: t(15, color: C.redText)),
        const SizedBox(height: 18),
        Box(
          color: const Color(0xFF3A1A1E),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Koordinat Anda', style: t(12.5, color: C.muted)),
            const SizedBox(height: 6),
            Text(p == null ? 'Posisi belum diketahui — nyalakan GPS' : '${dms(p.lat, true)}\n${dms(p.lon, false)}', style: h(24)),
            if (p != null) ...[
              const SizedBox(height: 6),
              Text('${p.lat.toStringAsFixed(6)}, ${p.lon.toStringAsFixed(6)}'
                  '${app.ele == null ? '' : ' · ±${fmtInt(app.ele!)} m'}'
                  '${app.accuracy == null ? '' : ' · akurasi ±${app.accuracy!.round()} m'}',
                  style: t(13, color: C.muted)),
            ],
          ]),
        ),
        const SizedBox(height: 16),
        BigButton('Telepon 112', icon: Icons.call, color: C.red, onTap: () => launchUrl(Uri.parse('tel:112'))),
        const SizedBox(height: 10),
        BigButton('Kirim SMS lokasi', icon: Icons.sms, onTap: () => launchUrl(Uri.parse('sms:?body=${Uri.encodeComponent(_message())}'))),
        const SizedBox(height: 10),
        BigButton('Salin pesan lokasi', icon: Icons.copy, onTap: () {
          Clipboard.setData(ClipboardData(text: _message()));
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pesan lokasi disalin')));
        }),
        const SizedBox(height: 20),
        Text('SMS sering tetap terkirim saat sinyal data tidak ada. Bila tidak ada sinyal sama sekali, '
            'naik ke tempat terbuka atau punggungan dan coba lagi.', style: t(13, color: C.muted)),
      ]),
    );
  }
}
