import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Forecast for one spot, from Open-Meteo (free, no key). The last answer is
/// kept on the phone so it can still be read without signal.
class Forecast {
  final DateTime fetched;
  final double elevation;
  final List<DateTime> hTime;
  final List<double> hTemp, hFeels, hWind, hGust;
  final List<int> hProb, hCode, hWindDir;
  final List<DateTime> dDate, dSunrise, dSunset;
  final List<double> dMax, dMin, dWind;
  final List<int> dProb, dCode;

  Forecast._(this.fetched, this.elevation, this.hTime, this.hTemp, this.hFeels, this.hWind, this.hGust, this.hProb, this.hCode,
      this.hWindDir, this.dDate, this.dSunrise, this.dSunset, this.dMax, this.dMin, this.dWind, this.dProb, this.dCode);

  static Forecast fromJson(Map<String, dynamic> j) {
    List<double> d(Map m, String k) => (m[k] as List).map((e) => e == null ? 0.0 : (e as num).toDouble()).toList();
    List<int> i(Map m, String k) => (m[k] as List).map((e) => e == null ? 0 : (e as num).round()).toList();
    List<DateTime> t(Map m, String k) => (m[k] as List).map((e) => DateTime.parse(e as String)).toList();
    final h = j['hourly'] as Map, dl = j['daily'] as Map;
    return Forecast._(
      DateTime.fromMillisecondsSinceEpoch((j['_fetched'] ?? DateTime.now().millisecondsSinceEpoch) as int),
      ((j['elevation'] ?? 0) as num).toDouble(),
      t(h, 'time'),
      d(h, 'temperature_2m'),
      d(h, 'apparent_temperature'),
      d(h, 'wind_speed_10m'),
      d(h, 'wind_gusts_10m'),
      i(h, 'precipitation_probability'),
      i(h, 'weather_code'),
      i(h, 'wind_direction_10m'),
      t(dl, 'time'),
      t(dl, 'sunrise'),
      t(dl, 'sunset'),
      d(dl, 'temperature_2m_max'),
      d(dl, 'temperature_2m_min'),
      d(dl, 'wind_speed_10m_max'),
      i(dl, 'precipitation_probability_max'),
      i(dl, 'weather_code'),
    );
  }

  /// Index of the current hour.
  int get nowIndex {
    final now = DateTime.now();
    for (var k = 0; k < hTime.length; k++) {
      if (hTime[k].isAfter(now)) return k == 0 ? 0 : k - 1;
    }
    return hTime.length - 1;
  }
}

class WeatherService {
  static Future<File> _file(String key) async =>
      File('${(await getApplicationDocumentsDirectory()).path}/weather_$key.json');

  static Future<Forecast?> cached(String key) async {
    try {
      final f = await _file(key);
      if (!await f.exists()) return null;
      return Forecast.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Fetches a fresh forecast; throws when there is no connection.
  static Future<Forecast> fetch(String key, double lat, double lon, double elevation) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lat.toStringAsFixed(4),
      'longitude': lon.toStringAsFixed(4),
      'elevation': elevation.round().toString(),
      'hourly': 'temperature_2m,apparent_temperature,precipitation_probability,weather_code,wind_speed_10m,wind_gusts_10m,wind_direction_10m',
      'daily': 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max,sunrise,sunset',
      'timezone': 'Asia/Jakarta',
      'forecast_days': '4',
      'wind_speed_unit': 'kmh',
    });
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.getUrl(uri);
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) throw HttpException('Server cuaca menjawab ${res.statusCode}');
      final body = await res.transform(utf8.decoder).join();
      final j = jsonDecode(body) as Map<String, dynamic>;
      j['_fetched'] = DateTime.now().millisecondsSinceEpoch;
      await (await _file(key)).writeAsString(jsonEncode(j));
      return Forecast.fromJson(j);
    } finally {
      client.close();
    }
  }
}

/// WMO weather code to a short Indonesian description and an icon.
(String, IconData) describe(int code) {
  if (code == 0) return ('Cerah', Icons.wb_sunny);
  if (code <= 2) return ('Cerah berawan', Icons.wb_cloudy);
  if (code == 3) return ('Berawan', Icons.cloud);
  if (code == 45 || code == 48) return ('Kabut', Icons.foggy);
  if (code >= 51 && code <= 57) return ('Gerimis', Icons.grain);
  if (code >= 61 && code <= 67) return ('Hujan', Icons.water_drop);
  if (code >= 71 && code <= 77) return ('Salju/es', Icons.ac_unit);
  if (code >= 80 && code <= 82) return ('Hujan lokal', Icons.water_drop);
  if (code >= 95) return ('Hujan petir', Icons.thunderstorm);
  return ('Berawan', Icons.cloud);
}

class WeatherAlert {
  final String title, text;
  final bool severe;
  WeatherAlert(this.title, this.text, this.severe);
}

String _hh(DateTime t) => '${t.hour.toString().padLeft(2, '0')}.00';

/// Warnings for the next 18 hours, most serious first.
List<WeatherAlert> alertsFor(Forecast f, {required bool summit}) {
  final out = <WeatherAlert>[];
  final s = f.nowIndex, e = (s + 18).clamp(0, f.hTime.length);
  int? stormFrom, stormTo, rainFrom;
  var windMax = 0.0, feelsMin = 99.0;
  for (var k = s; k < e; k++) {
    if (f.hCode[k] >= 95 || (f.hProb[k] >= 70 && f.hCode[k] >= 80)) {
      stormFrom ??= k;
      stormTo = k;
    }
    if (f.hProb[k] >= 60) rainFrom ??= k;
    if (f.hGust[k] > windMax) windMax = f.hGust[k];
    if (f.hFeels[k] < feelsMin) feelsMin = f.hFeels[k];
  }
  if (stormFrom != null) {
    out.add(WeatherAlert('Potensi hujan petir ${_hh(f.hTime[stormFrom])}–${_hh(f.hTime[stormTo!].add(const Duration(hours: 1)))}',
        summit ? 'Usahakan sudah turun dari punggungan dan puncak terbuka sebelum jam itu. Jauhi pohon tunggal dan tiang.' : 'Pertimbangkan menunda pendakian atau naik lebih pagi.', true));
  } else if (rainFrom != null) {
    out.add(WeatherAlert('Peluang hujan mulai ${_hh(f.hTime[rainFrom])}', 'Siapkan jas hujan dan bungkus barang dengan plastik.', false));
  }
  if (windMax >= 45) {
    out.add(WeatherAlert('Angin kencang, hembusan hingga ${windMax.round()} km/j',
        'Hati-hati di punggungan terbuka; dirikan tenda di tempat terlindung.', windMax >= 60));
  }
  if (summit && feelsMin <= 3) {
    out.add(WeatherAlert('Dingin di puncak, terasa ${feelsMin.round()}°C',
        'Risiko hipotermia. Bawa jaket hangat, sarung tangan, dan kupluk; jaga pakaian tetap kering.', feelsMin <= 0));
  }
  return out;
}
