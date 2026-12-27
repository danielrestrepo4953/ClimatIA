import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:sqflite/sqflite.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

import 'tasks.dart';
import 'weather.dart';

final notifications = FlutterLocalNotificationsPlugin();
const details = NotificationDetails(
  android: AndroidNotificationDetails(
    'agenda2',
    'Agenda y clima',
    importance: Importance.high,
    priority: Priority.high,
    visibility: NotificationVisibility.private,
  ),
);
Future<void> initNotifications() async {
  zones.initializeTimeZones();
  await notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_agenda'),
    ),
  );
}

Future<bool> permission() async =>
    await notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission() ??
    false;

class AgendaStore extends ChangeNotifier {
  final Database db;
  final Map model;
  List<Task> tasks = [];
  int first = 8, last = 20;
  bool watch = false;
  bool notificationError = false;
  AgendaStore(this.db, this.model);
  static Future<AgendaStore> open() async {
    final db = await openDatabase(
      '${await getDatabasesPath()}/agenda.db',
      version: 1,
      onCreate: (d, v) async {
        await d.execute('CREATE TABLE tasks(id TEXT PRIMARY KEY, data TEXT)');
        await d.execute('CREATE TABLE meta(id TEXT PRIMARY KEY, data TEXT)');
        await d.execute(
          'CREATE TABLE corrections(id INTEGER PRIMARY KEY, data TEXT)',
        );
      },
    );
    final store = AgendaStore(db, await asset('activity'));
    await store.read();
    return store;
  }

  Future<void> read() async {
    tasks = (await db.query('tasks'))
        .map((row) => Task(jsonDecode(row['data'] as String)))
        .toList();
    final meta = await db.query('meta', where: 'id=?', whereArgs: ['settings']);
    if (meta.isNotEmpty) {
      final v = jsonDecode(meta.single['data'] as String);
      first = v[0];
      last = v[1];
      watch = v[2];
    }
    sort();
  }

  void sort() => tasks.sort((a, b) {
    final c = a.date.compareTo(b.date);
    if (c != 0) return c;
    final h = (a.time ?? 1440).compareTo(b.time ?? 1440);
    return h != 0 ? h : b.priority.compareTo(a.priority);
  });
  Future<void> settings(int a, int b, bool enabled) async {
    await db.insert('meta', {
      'id': 'settings',
      'data': jsonEncode([a, b, enabled]),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    first = a;
    last = b;
    watch = enabled;
    notifyListeners();
    await register();
  }

  Future<void> register() async {
    const key = 'climatia-agenda';
    if (watch || tasks.any((t) => t.reminder != null && !t.done)) {
      await Workmanager().registerPeriodicTask(
        key,
        key,
        frequency: const Duration(hours: 2),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } else {
      await Workmanager().cancelByUniqueName(key);
    }
  }

  Future<void> save(Task task, {bool correct = false}) async {
    final old = tasks.where((a) => a.id == task.id).firstOrNull;
    final changed =
        old != null &&
        (old.date != task.date ||
            old.repeat != task.repeat ||
            old.limit != task.limit);
    await db.transaction((tx) async {
      if (changed && old.repeat != 0) {
        await removeFuture(tx, old);
        task = task.copy({'cursor': 0});
      }
      await put(tx, task);
      if (correct) {
        await tx.insert('corrections', {
          'data': jsonEncode({
            'text': task.text,
            'category': task.v['category'],
          }),
        });
      }
      if (!task.done && task.parent != null) {
        final p = tasks.where((e) => e.id == task.parent).firstOrNull;
        if (p != null && p.done) await put(tx, p.copy({'done': false}));
      }
    });
    await reload();
  }

  Future<void> removeFuture(Transaction tx, Task t) async {
    for (final a in tasks.where(
      (x) =>
          x.v['series'] == t.id &&
          !x.done &&
          !x.date.isBefore(day(DateTime.now())) &&
          !tasks.any((c) => c.parent == x.id),
    )) {
      await tx.delete('tasks', where: 'id=?', whereArgs: [a.id]);
    }
  }

  Future<void> delete(Task t) async {
    await db.transaction((tx) async {
      if (t.repeat != 0) await removeFuture(tx, t);
      for (final a in tasks.where((a) => a.id == t.id || a.parent == t.id)) {
        await tx.delete('tasks', where: 'id=?', whereArgs: [a.id]);
      }
    });
    await reload();
  }

  Future<void> put(Transaction tx, Task t, {bool preserve = false}) async {
    await tx.insert(
      'tasks',
      {'id': t.id, 'data': jsonEncode(t.v)},
      conflictAlgorithm: preserve
          ? ConflictAlgorithm.ignore
          : ConflictAlgorithm.replace,
    );
  }

  Future<void> expand(DateTime until) async {
    await db.transaction((tx) async {
      for (final row in await tx.query('tasks')) {
        final t = Task(jsonDecode(row['data'] as String));
        if (t.repeat == 0) continue;
        int cursor = t.v['cursor'] ?? 0;
        final begin = cursor;
        while (true) {
          final d = t.occurrence(cursor + 1);
          if (d.isAfter(until) || (t.limit != null && d.isAfter(t.limit!))) {
            break;
          }
          cursor++;
          await put(
            tx,
            t.copy({
              'id': '${t.id}:${keyDay(d)}',
              'series': t.id,
              'date': keyDay(d),
              'repeat': 0,
              'cursor': 0,
              'done': false,
            }),
            preserve: true,
          );
        }
        if (begin != cursor) await put(tx, t.copy({'cursor': cursor}));
      }
    });
    await read();
    notifyListeners();
  }

  Future<void> reload() async {
    await expand(plus(DateTime.now(), 62));
    try {
      await schedule();
      await register();
      notificationError = false;
    } catch (e) {
      notificationError = true;
    }
    notifyListeners();
  }

  Future<void> schedule() async {
    final loc = tz.getLocation('America/Santiago');
    final events = <({Task task, tz.TZDateTime date})>[];
    for (final t in tasks.where((t) => !t.done && t.reminder != null)) {
      final d = t.start;
      final at = tz.TZDateTime(
        loc,
        d.year,
        d.month,
        d.day,
        d.hour,
        d.minute,
      ).subtract(Duration(minutes: t.reminder!));
      if (at.isAfter(DateTime.now())) events.add((task: t, date: at));
    }
    events.sort((a, b) => a.date.compareTo(b.date));
    final pending = await notifications.pendingNotificationRequests();
    final next = events.take(48).toList();
    for (final req in pending.where((p) => p.id >= 100 && p.id < 148)) {
      if (req.id - 100 >= next.length) await notifications.cancel(id: req.id);
    }
    for (int i = 0; i < next.length; i++) {
      final e = next[i];
      final payload =
          '${e.task.id}:${e.date.millisecondsSinceEpoch}:${e.task.name}';
      if (pending.any((r) => r.id == 100 + i && r.payload == payload)) continue;
      await notifications.zonedSchedule(
        id: 100 + i,
        scheduledDate: e.date,
        title: 'ClimatIA · Agenda',
        body: e.task.name,
        payload: payload,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  Future<void> checkWeather() async {
    final now = DateTime.now();
    final due = tasks
        .where(
          (t) =>
              !t.done &&
              t.time != null &&
              t.start.isAfter(now) &&
              t.start.difference(now).inHours < 24,
        )
        .toList();
    if (!watch || due.isEmpty) return;
    final places = await asset('places');
    final live = await OpenMeteo().load(places);
    final weights = (await asset('model'))['weights'];
    for (final t in due) {
      final forecast = Weather(live[0][t.city], live[1]);
      final p = plan(
        t,
        tasks,
        category(t, tasks, model),
        forecast,
        weights,
        now,
        first,
        last,
      );
      final r = p.current;
      if (r == null) continue;
      final id = 'risk:${t.id}',
          value = '${r.level}:${r.reason.split(" a las").first}';
      final prior = await db.query('meta', where: 'id=?', whereArgs: [id]);
      if (prior.isNotEmpty && prior.first['data'] == value) continue;
      if (r.level >= 2) {
        await notifications.show(
          id: 1000 + t.id.hashCode % 100000,
          title: 'ClimatIA · ${t.name}',
          body: '${r.reason} · revisa tu agenda',
          notificationDetails: details,
        );
      }
      await db.insert('meta', {
        'id': id,
        'data': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }
}

@pragma('vm:entry-point')
void backgroundAgenda() {
  Workmanager().executeTask((task, input) async {
    try {
      await initNotifications();
      final store = await AgendaStore.open();
      await store.expand(plus(DateTime.now(), 62));
      await store.schedule();
      await store.checkWeather();
      return true;
    } catch (_) {
      return false;
    }
  });
}
