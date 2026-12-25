import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/lainnya.dart';
import 'screens/peta.dart';
import 'screens/rekam.dart';
import 'state.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const TapakArah());
}

class TapakArah extends StatefulWidget {
  const TapakArah({super.key});
  @override
  State<TapakArah> createState() => _TapakArahState();
}

class _TapakArahState extends State<TapakArah> {
  final app = AppState();
  late final Future<void> _ready = app.init();
  int tab = 0;

  void _go(int i) => setState(() => tab = i);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tapak Arah',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      home: FutureBuilder(
        future: _ready,
        builder: (context, snap) {
          if (snap.hasError) {
            return Scaffold(body: Center(child: Text('Gagal memuat data: ${snap.error}', style: t(14))));
          }
          if (snap.connectionState != ConnectionState.done) {
            return Scaffold(
              body: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Tapak Arah', style: h(30, color: C.lime)),
                  const SizedBox(height: 16),
                  const CircularProgressIndicator(),
                ]),
              ),
            );
          }
          return Scaffold(
            body: SafeArea(
              top: tab != 0,
              bottom: false,
              child: IndexedStack(index: tab, children: [
                PetaScreen(app: app),
                RekamScreen(app: app, openMap: () => _go(0)),
                const SoonScreen(
                    title: 'Cuaca',
                    icon: Icons.cloud_outlined,
                    text: 'Prakiraan basecamp & puncak, peringatan hujan petir dan angin kencang.'),
                const SoonScreen(
                    title: 'Persiapan',
                    icon: Icons.checklist,
                    text: 'Daftar perlengkapan Tektok / 2H1M / 3H2M dan kirim rencana pendakian ke keluarga.'),
                LainnyaScreen(app: app, openMap: () => _go(0)),
              ]),
            ),
            bottomNavigationBar: AnimatedBuilder(
              animation: app,
              builder: (context, _) => NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: _go,
                height: 66,
                destinations: [
                  const NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Peta'),
                  NavigationDestination(
                    icon: Badge(
                        isLabelVisible: app.rec != RecState.idle,
                        backgroundColor: C.red,
                        smallSize: 9,
                        child: const Icon(Icons.radio_button_checked)),
                    label: 'Rekam',
                  ),
                  const NavigationDestination(icon: Icon(Icons.cloud_outlined), label: 'Cuaca'),
                  const NavigationDestination(icon: Icon(Icons.checklist), label: 'Persiapan'),
                  const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'Lainnya'),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
