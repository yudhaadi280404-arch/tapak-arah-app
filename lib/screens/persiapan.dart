import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../geo.dart';
import '../state.dart';
import '../theme.dart';

const _presets = ['Tektok', '2H1M', '3H2M'];

/// Default gear lists. Items marked with a preset only appear for it.
const Map<String, List<String>> _base = {
  'Wajib': [
    'Bukti booking / SIMAKSI',
    'KTP asli (dan fotokopi bila diminta)',
    'Surat keterangan sehat (bila diminta basecamp)',
    'Jaket hangat & windbreaker',
    'Jas hujan / ponco',
    'Headlamp + baterai cadangan',
    'P3K & obat pribadi',
    'Sepatu gunung / trail yang nyaman',
    'Powerbank & kabel',
    'Peluit',
    'Kantong sampah (bawa turun lagi)',
  ],
  'Pakaian': [
    'Baju ganti cepat kering',
    'Kaos kaki cadangan',
    'Sarung tangan & kupluk',
    'Celana panjang (bukan jeans)',
  ],
  'Opsional': ['Trekking pole', 'Gaiter', 'Buff / masker', 'Kamera'],
};

const Map<String, Map<String, List<String>>> _byPreset = {
  'Tektok': {
    'Air & makanan': ['Air minum min. 2 L', 'Bekal makan 1×', 'Camilan energi (cokelat, kurma, roti)'],
  },
  '2H1M': {
    'Camp': ['Tenda', 'Matras', 'Sleeping bag (suhu ≤ 5°C)', 'Kompor + gas', 'Nesting / alat masak', 'Korek api'],
    'Air & makanan': ['Air minum min. 3 L (cek sumber air di jalur)', 'Makan 3× + cadangan 1×', 'Camilan energi', 'Minuman hangat (kopi/teh/jahe)'],
  },
  '3H2M': {
    'Camp': ['Tenda', 'Matras', 'Sleeping bag (suhu ≤ 5°C)', 'Kompor + gas cadangan', 'Nesting / alat masak', 'Korek api'],
    'Air & makanan': ['Air minum min. 3 L (cek sumber air di jalur)', 'Makan 5× + cadangan 1×', 'Camilan energi', 'Minuman hangat (kopi/teh/jahe)'],
  },
};

class PersiapanScreen extends StatefulWidget {
  final AppState app;
  const PersiapanScreen({super.key, required this.app});
  @override
  State<PersiapanScreen> createState() => _PersiapanScreenState();
}

class _PersiapanScreenState extends State<PersiapanScreen> {
  SharedPreferences? _prefs;
  String preset = '2H1M';
  Set<String> checked = {};
  List<String> custom = [];
  DateTime date = DateTime.now().add(const Duration(days: 1));
  TimeOfDay start = const TimeOfDay(hour: 5, minute: 0);
  String contactName = '', contactPhone = '';

  AppState get app => widget.app;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      _prefs = p;
      setState(() {
        preset = p.getString('prep_preset') ?? preset;
        checked = (p.getStringList('prep_checked_$preset') ?? []).toSet();
        custom = p.getStringList('prep_custom') ?? [];
        final d = p.getInt('prep_date');
        if (d != null) date = DateTime.fromMillisecondsSinceEpoch(d);
        final s = p.getInt('prep_start');
        if (s != null) start = TimeOfDay(hour: s ~/ 60, minute: s % 60);
        contactName = p.getString('prep_contact_name') ?? '';
        contactPhone = p.getString('prep_contact_phone') ?? '';
      });
    });
  }

  Map<String, List<String>> get groups {
    final g = <String, List<String>>{'Wajib': [..._base['Wajib']!]};
    _byPreset[preset]!.forEach((k, v) => g[k] = [...v]);
    g['Pakaian'] = [..._base['Pakaian']!];
    g['Opsional'] = [..._base['Opsional']!];
    if (custom.isNotEmpty) g['Tambahan saya'] = [...custom];
    return g;
  }

  int get total => groups.values.fold(0, (a, b) => a + b.length);
  int get done => groups.values.expand((e) => e).where(checked.contains).length;

  void _save() {
    final p = _prefs;
    if (p == null) return;
    p.setString('prep_preset', preset);
    p.setStringList('prep_checked_$preset', checked.toList());
    p.setStringList('prep_custom', custom);
    p.setInt('prep_date', date.millisecondsSinceEpoch);
    p.setInt('prep_start', start.hour * 60 + start.minute);
    p.setString('prep_contact_name', contactName);
    p.setString('prep_contact_phone', contactPhone);
  }

  void _setPreset(String p) {
    _save();
    setState(() {
      preset = p;
      checked = (_prefs?.getStringList('prep_checked_$p') ?? []).toSet();
    });
    _save();
  }

  // Rough plan: climb time from the route plus 25% for rests; descent about 60% of the climb.
  DateTime get _startAt => DateTime(date.year, date.month, date.day, start.hour, start.minute);
  DateTime get _summitAt => _startAt.add(Duration(minutes: (app.route!.hours * 60 * 1.25).round()));
  DateTime get _backAt {
    final down = Duration(minutes: (app.route!.hours * 60 * 0.6 * 1.2).round());
    if (preset == 'Tektok') return _summitAt.add(const Duration(minutes: 30)).add(down);
    final days = preset == '2H1M' ? 1 : 2;
    final d = DateTime(date.year, date.month, date.day + days, 9, 0);
    return d.add(down);
  }

  static const _bulan = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
  static const _hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
  String _d(DateTime d) => '${_hari[d.weekday - 1]} ${d.day} ${_bulan[d.month - 1]}';
  String _tm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

  String _planText() {
    final m = app.mountain!, r = app.route!;
    final b = StringBuffer()
      ..writeln('Rencana pendakian (dari aplikasi Tapak Arah)')
      ..writeln('${m.name} via ${r.name} · $preset')
      ..writeln('Berangkat dari basecamp: ${_d(_startAt)} ${_tm(_startAt)}')
      ..writeln('Perkiraan di puncak: ${_d(_summitAt)} ±${_tm(_summitAt)}')
      ..writeln('Perkiraan kembali di basecamp: ${_d(_backAt)} ±${_tm(_backAt)}')
      ..writeln('Jalur ${fmtKm(r.lenM)}, naik ${fmtInt(r.gain)} m.')
      ..writeln()
      ..writeln('Bila belum ada kabar 3 jam setelah perkiraan kembali, hubungi basecamp ${r.name} atau 112, '
          'sebutkan jalur dan jam berangkat ini.');
    return b.toString();
  }

  Future<void> _share() async {
    _save();
    final text = _planText();
    if (contactPhone.trim().isNotEmpty) {
      final phone = contactPhone.replaceAll(RegExp(r'[^0-9+]'), '');
      final ok = await launchUrl(Uri.parse('sms:$phone?body=${Uri.encodeComponent(text)}'));
      if (ok) return;
    }
    await Share.share(text, subject: 'Rencana pendakian');
  }

  Future<void> _addItem() async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Tambah barang'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'mis. Obat asma')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Tambah')),
        ],
      ),
    );
    if (v != null && v.isNotEmpty && !custom.contains(v)) {
      setState(() => custom.add(v));
      _save();
    }
  }

  Future<void> _editContact() async {
    final n = TextEditingController(text: contactName), p = TextEditingController(text: contactPhone);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Kontak yang dikabari'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: n, decoration: const InputDecoration(labelText: 'Nama (mis. Ibu)')),
          TextField(controller: p, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Nomor HP')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Simpan')),
        ],
      ),
    );
    if (ok == true) {
      setState(() {
        contactName = n.text.trim();
        contactPhone = p.text.trim();
      });
      _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = app.route!;
    final g = groups;
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      ScreenTitle('Persiapan', sub: '${app.mountain!.name} via ${r.name}'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, children: [
            for (final p in _presets)
              ChoiceChip(
                label: Text(p),
                selected: preset == p,
                showCheckmark: false,
                labelStyle: t(14, color: preset == p ? C.charcoal : C.soft, w: FontWeight.w600),
                selectedColor: C.lime,
                backgroundColor: C.card,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                onSelected: (_) => _setPreset(p),
              ),
          ]),
          const SizedBox(height: 12),
          // Plan
          Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Rencana', style: h(18)),
              const SizedBox(height: 8),
              _row(Icons.event, 'Tanggal naik', _d(_startAt), () async {
                final first = DateTime.now().subtract(const Duration(days: 1));
                final d = await showDatePicker(
                    context: context,
                    initialDate: date.isBefore(first) ? DateTime.now() : date,
                    firstDate: first,
                    lastDate: DateTime.now().add(const Duration(days: 365)));
                if (d != null) {
                  setState(() => date = d);
                  _save();
                }
              }),
              _row(Icons.schedule, 'Berangkat dari basecamp', _tm(_startAt), () async {
                final tm = await showTimePicker(context: context, initialTime: start);
                if (tm != null) {
                  setState(() => start = tm);
                  _save();
                }
              }),
              _row(Icons.flag, 'Perkiraan di puncak', '±${_tm(_summitAt)}', null),
              _row(Icons.home, 'Perkiraan kembali', '${_d(_backAt)} ±${_tm(_backAt)}', null),
              _row(Icons.person, 'Kontak yang dikabari', contactName.isEmpty ? 'Atur…' : '$contactName · $contactPhone', _editContact),
              const SizedBox(height: 6),
              Text('Perkiraan memakai waktu jalur + istirahat, belum termasuk antre di basecamp.', style: t(11.5, color: C.dim)),
            ]),
          ),
          const SizedBox(height: 12),
          Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('$done dari $total siap', style: t(14, w: FontWeight.w600)),
                const Spacer(),
                Text(done == total ? 'Lengkap!' : '${total - done} lagi', style: t(13, color: done == total ? C.lime : C.muted)),
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                    value: total == 0 ? 0 : done / total, minHeight: 8, backgroundColor: C.deep, color: C.lime),
              ),
            ]),
          ),
          for (final entry in g.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
              child: Text(entry.key.toUpperCase(), style: t(12.5, color: C.muted, w: FontWeight.w600)),
            ),
            for (final item in entry.value)
              InkWell(
                onTap: () {
                  setState(() => checked.contains(item) ? checked.remove(item) : checked.add(item));
                  _save();
                },
                onLongPress: entry.key == 'Tambahan saya'
                    ? () {
                        setState(() {
                          custom.remove(item);
                          checked.remove(item);
                        });
                        _save();
                      }
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Row(children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: checked.contains(item) ? C.lime : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: checked.contains(item) ? C.lime : C.dim, width: 2),
                      ),
                      child: checked.contains(item) ? const Icon(Icons.check, size: 17, color: C.charcoal) : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(item,
                          style: t(14.5, color: checked.contains(item) ? C.muted : C.soft).copyWith(
                              decoration: checked.contains(item) ? TextDecoration.lineThrough : null)),
                    ),
                  ]),
                ),
              ),
          ],
          const SizedBox(height: 6),
          Text('Tahan lama barang tambahan untuk menghapusnya.', style: t(11.5, color: C.dim)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(flex: 10, child: BigButton('+ Barang', onTap: _addItem)),
            const SizedBox(width: 10),
            Expanded(flex: 16, child: BigButton('Kirim rencana ke keluarga', primary: true, onTap: _share)),
          ]),
          const SizedBox(height: 10),
          BigButton('Booking pendakian (situs resmi)',
              icon: Icons.open_in_new,
              onTap: () => launchUrl(Uri.parse(app.mountain!.booking), mode: LaunchMode.externalApplication)),
        ]),
      ),
    ]);
  }

  Widget _row(IconData icon, String label, String value, VoidCallback? onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Icon(icon, size: 19, color: C.lime),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: t(13.5, color: C.muted))),
            Flexible(
                child: Text(value,
                    textAlign: TextAlign.right,
                    style: t(14, w: FontWeight.w600, color: onTap == null ? C.soft : C.lime),
                    overflow: TextOverflow.ellipsis)),
          ]),
        ),
      );
}
