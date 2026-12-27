import 'dart:io';
import 'dart:convert';

import 'package:climatia/main.dart';
import 'package:climatia/agenda_store.dart';
import 'package:climatia/tasks.dart';
import 'package:climatia/weather.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

class _Db extends Fake implements Database {}

class _Store extends AgendaStore {
  _Store(Map m) : super(_Db(), m);
  @override
  Future<void> save(Task task, {bool correct = false}) async {
    tasks.removeWhere((a) => a.id == task.id);
    tasks.add(task);
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final t = Task({
    'name': 'Trotar',
    'id': 'a',
    'date': '2026-12-27',
    'city': 0,
  });
  test('Mensual conserva el día de origen y distingue bisiestos', () {
    final a = t.copy({'repeat': 3, 'date': '2028-01-31'});
    expect(a.occurrence(1), DateTime(2028, 2, 29));
    expect(a.occurrence(2), DateTime(2028, 3, 31));
    expect(a.copy({'repeat': 2}).occurrence(1), DateTime(2028, 2, 7));
    expect(a.copy({'repeat': 1}).occurrence(1), DateTime(2028, 2, 1));
    expect(t.late(DateTime(2026, 12, 27, 23)), isFalse);
    expect(t.late(DateTime(2026, 12, 28)), isTrue);
  });
  test('Clasificación con subtareas y desambiguación', () async {
    final m = await asset('activity');
    expect(category(t, [], m), 'Deporte');
    expect(
      category(t.copy({'name': 'Correr un script en Python'}), [], m),
      'Interior',
    );
    expect(
      category(t.copy({'name': 'XYZ'}), [
        t.copy({'parent': 'a', 'id': 'h', 'name': 'tender ropa'}),
      ], m),
      'Secado',
    );
    expect(category(t.copy({'category': 'Paseo'}), [], m), 'Paseo');
  });
  test('Respeta viaje, tiempo ocupado, pronóstico y pesos a +3 h', () {
    final now = DateTime(2026, 12, 27, 8);
    final row = {
      'time': List.generate(
        96,
        (i) => DateTime(2026, 12, 26, i).toIso8601String(),
      ),
      for (final k in fields) k: List.filled(96, k == temp ? 20 : 0),
    };
    final w = Weather(row, 32);
    final bike = t.copy({'trip': 30, 'mode': 2});
    final busy = t.copy({'time': 540, 'id': 'b'});
    final weights = [40, 0, 0, 0, 0, 0, 0, 0, 0];
    Plan get(Task a) => plan(a, [busy], 'Deporte', w, weights, now, 9, 18);
    expect(get(bike).slot, greaterThanOrEqualTo(630));
    expect(get(bike.copy({'time': 660})).current!.ia, isTrue);
    expect(get(bike.copy({'time': 660})).current!.level, 3);
    expect(get(bike.copy({'date': '2027-02-01'})).slot, isNull);
    expect(plan(bike, [busy], 'Deporte', w, weights, now, 9, 10).slot, isNull);
  });
  test('Trayecto a clase y cambio de riesgo por viento', () {
    final now = DateTime(2026, 12, 27, 8);
    final row = {
      'time': List.generate(
        96,
        (i) => DateTime(2026, 12, 26, i).toIso8601String(),
      ),
      for (final k in fields) k: List.filled(96, k == temp ? 20 : 0),
    };
    (row[wind] as List)[33] = 30;
    final w = Weather(row, 32);
    final task = t.copy({'time': 600, 'mode': 2, 'trip': 30});
    final p = plan(
      task,
      [],
      'Interior',
      w,
      [20, 0, 0, 0, 0, 0, 0, 0, 0],
      now,
      8,
      18,
    );
    expect(p.current!.level, 2);
    expect(p.current!.reason, contains('Trayecto'));
    expect(p.slot, isNotNull);
    expect(task.time, 600);
    expect(
      plan(
        task.copy({'mode': 0}),
        [],
        'Interior',
        w,
        [20, 0, 0, 0, 0, 0, 0, 0, 0],
        now,
        8,
        18,
      ).slot,
      isNull,
    );
  });
  test('El clasificador exportado reproduce la prueba de Python', () {
    final corpus =
        jsonDecode(File('tool/agenda/corpus.json').readAsStringSync()) as Map;
    final m = jsonDecode(File('assets/activity.json').readAsStringSync());
    int hits = 0;
    for (final e in corpus.entries) {
      for (final s in (e.value[1] as String).split('|')) {
        if (classify(m, s).name == e.key) hits++;
      }
    }
    expect(hits, 38);
  });
  testWidgets('Alta sin hora y creación de subtarea desde la agenda', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1500);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final rows = jsonDecode(File('assets/demo.json').readAsStringSync());
    SharedPreferences.setMockInitialValues({
      'weather1': jsonEncode([rows, 37, DateTime.now().millisecondsSinceEpoch]),
    });
    final store = _Store(
      jsonDecode(File('assets/activity.json').readAsStringSync()),
    );
    await tester.pumpWidget(
      Climate([
        jsonDecode(File('assets/places.json').readAsStringSync()),
        rows,
        jsonDecode(File('assets/map.json').readAsStringSync()),
        jsonDecode(File('assets/model.json').readAsStringSync()),
        await SharedPreferences.getInstance(),
        store,
      ]),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f.first);
      await tester.pumpAndSettle();
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Agenda'));
    await tap(find.byTooltip('Nueva tarea'));
    await tester.enterText(find.byType(EditableText).first, 'Pintar fachada');
    await tester.pumpAndSettle();
    await tap(find.text('Guardar'));
    expect(store.tasks.single.time, isNull);
    await tap(find.text('Subtarea'));
    await tester.enterText(find.byType(EditableText).first, 'Comprar brochas');
    await tester.pumpAndSettle();
    await tap(find.text('Guardar'));
    expect(store.tasks.last.parent, store.tasks.first.id);
    await tap(find.text('Pendientes'));
    await tap(find.byTooltip('Completar').last);
    expect(find.textContaining('¿Completar también'), findsOneWidget);
    await tap(find.text('Cancelar'));
    expect(store.tasks.singleWhere((x) => x.parent == null).done, isFalse);
    expect(store.tasks.singleWhere((x) => x.parent != null).done, isTrue);
    await tap(find.text('Día'));
    await tap(find.byTooltip('Reabrir'));
    await tap(find.byTooltip('Completar').last);
    await tap(find.text('Completar'));
    expect(store.tasks.every((x) => x.done), isTrue);
    expect(tester.takeException(), isNull);
  });
}
