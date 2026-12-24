import 'dart:convert';

import 'package:climatia/main.dart';
import 'package:climatia/weather.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List a;
  setUp(() async {
    final rows = await asset('demo');
    SharedPreferences.setMockInitialValues({
      'weather1': jsonEncode([rows, 37, DateTime.now().millisecondsSinceEpoch]),
    });
    a = [
      await asset('places'),
      rows,
      await asset('map'),
      await asset('model'),
      await SharedPreferences.getInstance(),
    ];
  });
  test('15 puntos y cuatro perfiles en todas las horas', () {
    expect(a[0].length, 15);
    for (final row in a[1]) {
      for (int i = 24; i < 48; i++) {
        final w = Weather(row, i);
        expect(w.predict(a[3]['weights']), inInclusiveRange(-20, 55));
        for (int p = 0; p < 4; p++) {
          final best = w.best(p);
          expect(best, inInclusiveRange(i + 1, i + 24));
          expect(w.at(best).hour, inInclusiveRange(8, 18));
        }
        for (int j = i; j < i + 24; j++) {
          expect(w.risk(j), inInclusiveRange(0, 3));
        }
      }
    }
  });
  test('modelo y fuente', () {
    final m = a[3];
    expect(m['mae'], lessThan(m['baseline']));
    expect(normalize(' Vicuña '), 'vicuña');
    final row = Weather(a[1][0], 37);
    expect(row.at(37), DateTime(2026, 12, 24, 13));
  });
  testWidgets('navegación en teléfono pequeño sin red', (t) async {
    t.view.physicalSize = const Size(720, 1440);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(Climate(a));
    await t.pumpAndSettle();
    expect(find.text('La Serena'), findsOneWidget);
    for (final label in [
      'Mapa',
      'UV',
      'Perfil',
      'Deporte',
      'Usar ejemplo guardado',
      'Avisos',
      'Inicio',
    ]) {
      if (label.startsWith("Usar")) {
        await t.drag(find.text("Tu actividad"), const Offset(0, -210));
        await t.pumpAndSettle();
      }
      await t.tap(find.text(label).first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    expect(a[4].getInt('profile'), 1);
    await t.tap(find.byTooltip('Buscar'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText), 'ovall');
    await t.pumpAndSettle();
    await t.tap(find.text('Ovalle'));
    await t.pumpAndSettle();
    expect(a[4].getInt('city'), 3);
    expect(find.textContaining('Demo guardada'), findsOneWidget);
  });
}
