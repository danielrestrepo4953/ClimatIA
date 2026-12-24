import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

const temp = 'temperature_2m',
    wind = 'wind_speed_10m',
    hum = 'relative_humidity_2m',
    uv = 'uv_index',
    rain = 'precipitation_probability',
    code = 'weather_code';
const fields = [temp, wind, hum, uv, rain, code];
const profiles = ['Cotidiana', 'Deporte', 'Trabajo exterior', 'Turismo'];
const levels = ['Bajo', 'Moderado', 'Alto', 'Muy alto'];
String normalize(String s) {
  var a = s.toLowerCase().trim();
  for (int i = 0; i < 5; i++) {
    a = a.replaceAll('áéíóú'[i], 'aeiou'[i]);
  }
  return a;
}

Future<dynamic> asset(String name) async =>
    jsonDecode(await rootBundle.loadString('assets/$name.json'));

class Weather {
  final Map data;
  final int now;
  Weather(this.data, this.now);
  DateTime at(int i) => DateTime.parse(data['time'][i]);
  String clock(int i) => data['time'][i].substring(11);
  double val(String k, int i) => (data[k][i] as num).toDouble();
  int risk(int i, {double? heat}) {
    final t = heat ?? val(temp, i),
        u = val(uv, i),
        w = val(wind, i),
        r = val(rain, i);
    if (u >= 11 || t >= 36 || w >= 65) return 3;
    if (u >= 6 || t >= 31 || w >= 40 || t <= 0) return 2;
    if (u >= 3 || t >= 27 || w >= 25 || r >= 50 || t <= 5) return 1;
    return 0;
  }

  String factor(int i, {double? heat}) {
    final t = heat ?? val(temp, i), u = val(uv, i), w = val(wind, i);
    if (t >= 36) return 'Calor';
    if (w >= 65) return 'Viento';
    if (u >= 6) return 'Radiación UV';
    if (t >= 31) return 'Calor';
    if (t <= 5) return 'Frío';
    if (w >= 25) return 'Viento';
    if (u >= 3) return 'Radiación UV';
    if (t >= 27) return 'Calor';
    return val(rain, i) >= 50 ? 'Lluvia posible' : 'Condiciones estables';
  }

  double predict(List weights) {
    final h = at(now).hour * pi / 12, t = val(temp, now);
    final x = [
      1,
      t,
      t - val(temp, now - 3),
      val(hum, now),
      val(wind, now),
      sin(h),
      cos(h),
      sin(2 * h),
      cos(2 * h),
    ];
    double y = 0;
    for (int j = 0; j < x.length; j++) {
      y += weights[j] * x[j];
    }
    return y;
  }

  int best(int profile) {
    final candidates = [
      for (int i = now + 1; i <= now + 24; i++)
        if (at(i).hour >= 8 && at(i).hour <= 18) i,
    ];
    double cost(int i) =>
        risk(i) * 100 +
        (val(temp, i) - (profile == 1 ? 16 : 21)).abs() +
        val(uv, i) * (profile == 2 ? 4 : 2) +
        val(wind, i) / 4 +
        val(rain, i) / 5;
    return candidates.reduce(
      (a, b) => cost(a) + cost(a + 1) <= cost(b) + cost(b + 1) ? a : b,
    );
  }
}

abstract interface class Source {
  Future<List> load(List places);
}

class OpenMeteo implements Source {
  @override
  Future<List> load(List places) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': places.map((p) => p[1]).join(','),
      'longitude': places.map((p) => p[2]).join(','),
      'hourly': fields.join(','),
      'timezone': 'America/Santiago',
      'past_days': '1',
      'forecast_days': '8',
      'current': temp,
    });
    final response = await http.get(uri).timeout(const Duration(seconds: 18));
    if (response.statusCode != 200) {
      throw FormatException('HTTP ${response.statusCode}');
    }
    final a = jsonDecode(response.body) as List;
    if (a.length != places.length) throw const FormatException();
    final rows = [for (final row in a) row['hourly']];
    for (final h in rows) {
      if (h['time'].length < 216 ||
          fields.any((k) => h[k].length < 216 || h[k].any((v) => v is! num))) {
        throw const FormatException();
      }
    }
    return [
      rows,
      DateTime.parse(a.first['current']['time']).hour + 24,
      DateTime.now().millisecondsSinceEpoch,
    ];
  }
}
