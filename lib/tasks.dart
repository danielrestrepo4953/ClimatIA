import 'dart:math';

import 'weather.dart';

DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
String keyDay(DateTime d) => d.toIso8601String().split('T').first;
String hh(int m) =>
    '${(m ~/ 60).toString().padLeft(2, "0")}:${(m % 60).toString().padLeft(2, "0")}';
const repeats = ['Nunca', 'Diaria', 'Semanal', 'Mensual'];
const modes = ['Sin traslado', 'Caminando', 'Bicicleta', 'Auto / bus'];
const priorities = ['Baja', 'Media', 'Alta'];
const unknown = 'Sin clasificar';
const auto = 'Automática';

class Task {
  final Map<String, dynamic> v;
  Task(this.v);
  Task copy(Map<String, dynamic> changes) => Task({...v, ...changes});
  String get id => v['id'];
  String? get parent => v['parent'];
  String get name => v['name'];
  String get desc => v['desc'] ?? '';
  String get text => '$name $desc';
  int get city => v['city'];
  int get priority => v['priority'] ?? 1;
  bool get done => v['done'] == true;
  DateTime get date => DateTime.parse(v['date']);
  DateTime? get limit => DateTime.tryParse(v['limit'] ?? '');
  int? get time => v['time'];
  int get duration => v['duration'] ?? 60;
  int get mode => v['mode'] ?? 0;
  int get trip => mode == 0 ? 0 : v['trip'] ?? 20;
  int get repeat => v['repeat'] ?? 0;
  int? get reminder => v['reminder'];
  DateTime at(int m) =>
      DateTime(date.year, date.month, date.day, m ~/ 60, m % 60);
  DateTime get start => at(time ?? 540);
  DateTime get end => time == null ? plus(date, 1) : at(time! + duration);
  bool late(DateTime now) => !done && !end.isAfter(now);
  DateTime occurrence(int k) {
    if (repeat != 3) return plus(date, k * (repeat == 2 ? 7 : 1));
    final m = DateTime(date.year, date.month + k + 1, 0);
    return DateTime(m.year, m.month, min(date.day, m.day));
  }
}

class Category {
  final String name;
  final double score;
  Category(this.name, this.score);
}

Category classify(Map model, String text) {
  final grams = <String>{};
  for (final match in RegExp('[a-zñ0-9]+').allMatches(normalize(text))) {
    final w = match[0]!;
    if (w.length < 3 ||
        const [
          'por',
          'del',
          'los',
          'las',
          'con',
          'para',
          'una',
          'salir',
          'hacer',
        ].contains(w)) {
      continue;
    }
    grams.add(w);
    for (int i = 0; i <= w.length - 3; i++) {
      grams.add('#${w.substring(i, i + 3)}');
    }
  }
  final idf = model['idf'] as Map;
  double norm = 0;
  for (final g in grams) {
    norm += pow(idf[g] ?? 0, 2);
  }
  if (norm == 0) return Category(unknown, 0);
  var top = Category(unknown, 0);
  (model['centers'] as Map).forEach((cat, c) {
    double score = 0;
    for (final g in grams) {
      score += (c[g] ?? 0) * (idf[g] ?? 0);
    }
    score /= sqrt(norm);
    if (score > top.score) top = Category(cat, score);
  });
  return top.score < .07 ? Category(unknown, 0) : top;
}

String category(Task t, List<Task> tasks, Map model) {
  final manual = t.v['category'] ?? auto;
  if (manual != auto) return manual;
  final s = normalize(t.text);
  if (RegExp(
    r'\b(script|python|gimnasio|videollamada|ordenador|computadora|cinta)\b',
  ).hasMatch(s)) {
    return 'Interior';
  }
  final children = tasks.where((a) => a.parent == t.id && !a.done);
  final own = classify(model, t.text);
  if (children.isEmpty) return own.name;
  final all = classify(
    model,
    '${t.text} ${children.map((e) => e.text).join(" ")}',
  );
  return own.score > .22 && own.name != 'Interior' ? own.name : all.name;
}

String effort(String cat) => switch (cat) {
  'Deporte' || 'Bicicleta' || 'Trabajo exterior' => 'alto',
  'Agricultura' || 'Paseo' => 'medio',
  unknown => 'incierto',
  _ => 'bajo',
};

class Reading {
  final int level;
  final String reason;
  final double score;
  final bool ia;
  const Reading(this.level, this.reason, this.score, [this.ia = false]);
}

class Plan {
  final Reading? current, alternative;
  final int? slot;
  final String note;
  const Plan(this.note, {this.current, this.alternative, this.slot});
}

Plan plan(
  Task t,
  List<Task> tasks,
  String cat,
  Weather w,
  List weights,
  DateTime now,
  int first,
  int last,
) {
  if (t.done) return const Plan('Completada');
  if (t.late(now)) return const Plan('Atrasada · elige una nueva fecha');
  if (cat == 'Interior' && t.mode == 0) {
    return const Plan('Interior · sin exposición prevista');
  }
  if (cat == unknown && t.mode == 0) {
    return const Plan('Indica la categoría para evaluar la exposición');
  }
  final offset = w.at(w.now);
  final base = DateTime.utc(offset.year, offset.month, offset.day, offset.hour);
  final startDay = DateTime.utc(t.date.year, t.date.month, t.date.day);
  final idx = w.now + startDay.difference(base).inHours;
  final predicted = w.predict(weights);
  Reading? evaluate(int m) {
    int peak = 0;
    String cause = 'Condiciones favorables';
    double cost = 0;
    bool ai = false;
    for (int j = ((m - t.trip) / 60).floor(); j * 60 < m + t.duration; j++) {
      final i = idx + j;
      if (i < w.now || i >= w.data['time'].length) return null;
      final transit = j * 60 < m && t.trip > 0;
      final active = (j + 1) * 60 > m && cat != 'Interior' && cat != unknown;
      if (!active && !transit) continue;
      final usesModel = i == w.now + 3;
      ai |= usesModel;
      final heat = usesModel ? predicted : w.val(temp, i);
      final rainP = w.val(rain, i), sun = w.val(uv, i), air = w.val(wind, i);
      int level = w.risk(i, heat: heat);
      String why = w.factor(i, heat: heat);
      if (rainP >= 50 && level < 2) {
        level = 2;
        why = 'Lluvia ${rainP.round()} %';
      }
      if ((cat == 'Bicicleta' ||
              (transit && t.mode == 2) ||
              cat == 'Trabajo exterior') &&
          air >= 25 &&
          level < 2) {
        level = 2;
        why = 'Viento ${air.round()} km/h';
      }
      if (effort(cat) == 'alto' && heat >= 28 && level < 2) {
        level = 2;
        why = 'Calor ${heat.round()} °C';
      }
      if (cat == 'Secado' && w.val(hum, i) >= 80 && level < 2) {
        level = 2;
        why = 'Humedad elevada';
      }
      if (level > peak) {
        peak = level;
        cause = '${transit ? "Trayecto · " : ""}$why a las ${w.clock(i)}';
      }
      cost += rainP / 10 + sun + air / 5 + (heat - 20).abs() + level * 20;
    }
    return Reading(peak, cause, peak * 1000 + cost, ai);
  }

  final current = t.time == null ? null : evaluate(t.time!);
  int? slot;
  Reading? best;
  for (int m = first * 60 + t.trip; m + t.duration <= last * 60; m += 15) {
    final from = t.at(m - t.trip), to = t.at(m + t.duration);
    if (!from.isAfter(now) ||
        tasks.any(
          (b) =>
              !b.done &&
              b.id != t.id &&
              b.time != null &&
              b.end.isAfter(from) &&
              b.at(b.time! - b.trip).isBefore(to),
        )) {
      continue;
    }
    final r = evaluate(m);
    if (r != null && r.level < 2 && (best == null || r.score < best.score)) {
      best = r;
      slot = m;
    }
  }
  if (current != null &&
      (current.level == 0 || best == null || best.level >= current.level)) {
    slot = null;
  }
  final note =
      current?.reason ??
      (idx >= w.data['time'].length || idx + 24 <= w.now
          ? 'Fuera del pronóstico disponible'
          : t.time == null
          ? 'Sin hora asignada'
          : 'Horario fuera de cobertura');
  return Plan(
    note,
    current: current,
    slot: slot,
    alternative: slot == null ? null : best,
  );
}
