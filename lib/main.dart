import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'weather.dart';
import 'sky.dart';

import 'package:workmanager/workmanager.dart';

import 'agenda_store.dart';
import 'tasks.dart';
part 'agenda.dart';
part 'editor.dart';

const mint = Color(0xff75e3cb),
    muted = Color(0xffb1c8d0),
    panel = Color(0xff122c39),
    base = Color(0xff091e29);
const colors = [mint, Color(0xffffda81), Color(0xffffab75), Color(0xffff909e)];
const days = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];
String date(DateTime d) => '${d.day}/${d.month}/${d.year}';
Widget txt(
  String s, [
  double size = 15,
  Color color = Colors.white,
  FontWeight weight = FontWeight.w500,
]) => Text(
  s,
  style: TextStyle(
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: 1.3,
  ),
);
Widget gap([double h = 12]) => SizedBox(height: h, width: h);
Widget card(List<Widget> children) => Container(
  width: double.infinity,
  padding: const EdgeInsets.all(17),
  decoration: BoxDecoration(
    color: panel,
    borderRadius: BorderRadius.circular(22),
  ),
  child: Material(
    type: MaterialType.transparency,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  ),
);
Widget title(String s) => Padding(
  padding: const EdgeInsets.only(top: 21, bottom: 12),
  child: txt(s, 19, Colors.white, FontWeight.bold),
);
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final a = await Future.wait([
    asset('places'),
    asset('demo'),
    asset('map'),
    asset('model'),
    SharedPreferences.getInstance(),
    AgendaStore.open(),
  ]);
  final store = a[5] as AgendaStore;
  await store.expand(plus(DateTime.now(), 62));
  runApp(Climate(a));
  try {
    await initNotifications();
    await Workmanager().initialize(backgroundAgenda);
    await store.register();
    await store.schedule();
  } catch (_) {
    store.notificationError = true;
  }
}

class Climate extends StatelessWidget {
  final List a;
  const Climate(this.a, {super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ClimatIA',
    locale: const Locale('es'),
    supportedLocales: const [Locale('es')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: mint,
        brightness: Brightness.dark,
        primary: mint,
        surface: panel,
      ),
      scaffoldBackgroundColor: base,
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: base,
        indicatorColor: Color(0xff22574f),
        height: 68,
      ),
    ),
    home: Home(a),
  );
}

class Home extends StatefulWidget {
  final List a;
  const Home(this.a, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late final List places = widget.a[0],
      sample = widget.a[1],
      paths = widget.a[2];
  late final Map model = widget.a[3];
  late final SharedPreferences prefs = widget.a[4];
  late int city = prefs.getInt('city') ?? 0,
      profile = prefs.getInt('profile') ?? 0;
  int tab = 0, layer = 0;
  bool busy = false, demo = false, failed = false;
  List? live;
  AgendaStore? get store => widget.a.length > 5 ? widget.a[5] : null;
  DateTime selected = day(DateTime.now());
  int filter = 0;
  void changed() {
    if (mounted) setState(() {});
  }

  late final lifecycle = AppLifecycleListener(
    onResume: () {
      if (!busy && old) refresh();
      changed();
    },
  );
  final voice = FlutterTts();
  final source = OpenMeteo();
  bool get frozen => demo || live == null;
  int get n => frozen ? 37 : live![1];
  Weather weather(int i) => Weather((frozen ? sample : live![0])[i], n);
  Weather get w => weather(city);
  String get name => places[city][0];
  double get prediction => w.predict(model['weights']);
  bool get old =>
      !frozen &&
      (failed ||
          DateTime.now().millisecondsSinceEpoch - (live![2] as int) > 3600000);
  String get status => frozen
      ? 'Demo guardada'
      : old
      ? 'Última consulta'
      : 'Pronóstico';
  @override
  void initState() {
    super.initState();
    store?.addListener(changed);
    lifecycle;
    final cache = prefs.getString('weather1');
    if (cache != null) live = jsonDecode(cache);
    if (live == null || old) refresh();
  }

  @override
  void dispose() {
    store?.removeListener(changed);
    lifecycle.dispose();
    voice.stop();
    super.dispose();
  }

  void message(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<void> refresh() async {
    if (busy) return;
    setState(() {
      busy = true;
      demo = false;
    });
    try {
      final data = await source.load(places);
      await prefs.setString('weather1', jsonEncode(data));
      if (!mounted) return;
      live = data;
      failed = false;
    } catch (_) {
      failed = true;
      message('Sin actualización. Se conservan los datos guardados.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void select(int i) {
    prefs.setInt('city', i);
    setState(() {
      city = i;
      tab = 0;
    });
  }

  Future<void> locate() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      if (p != LocationPermission.whileInUse &&
          p != LocationPermission.always) {
        message(
          'Elige una comuna con la lupa o activa el permiso de ubicación.',
        );
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 15),
        ),
      );
      double dist(int i) => Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        places[i][1],
        places[i][2],
      );
      final nearest = List.generate(
        places.length,
        (i) => i,
      ).reduce((a, b) => dist(a) < dist(b) ? a : b);
      if (!mounted) return;
      if (dist(nearest) > 85000) {
        message('Fuera de cobertura. Elige una comuna de Coquimbo.');
        return;
      }
      select(nearest);
      message(
        'Punto más cercano: $name a ${(dist(nearest) / 1000).round()} km.',
      );
    } catch (_) {
      message('No se obtuvo la ubicación. Activa el GPS o usa la lupa.');
    }
  }

  Future<void> search() async {
    String q = '';
    final i = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Buscar comuna',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => update(() => q = normalize(v)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (int j = 0; j < places.length; j++)
                      if (normalize(places[j][0]).contains(q))
                        ListTile(
                          leading: const Icon(Icons.place_outlined),
                          title: Text(places[j][0]),
                          onTap: () => Navigator.pop(ctx, j),
                        ),
                    if (!places.any((p) => normalize(p[0]).contains(q)))
                      const ListTile(
                        title: Text('No hay coincidencias en Coquimbo.'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (i != null && mounted) select(i);
  }

  Future<void> speak() async {
    try {
      await voice.stop();
      await voice.setLanguage('es-CL');
      if (await voice.speak(
            '$status. $name, ${w.val(temp, n).round()} grados. $summary. $advice',
          ) !=
          1) {
        throw Exception();
      }
    } catch (_) {
      message('Revisa la voz en español del dispositivo.');
    }
  }

  double? heat(int i) => i == n + 3 ? prediction : null;
  int risk(int i) => w.risk(i, heat: heat(i));
  int get peak => List.generate(
    7,
    (i) => n + i,
  ).reduce((a, b) => risk(a) >= risk(b) ? a : b);
  String get cause => w.factor(peak, heat: heat(peak));
  String get summary => '$cause · ${w.clock(peak)}';
  String get advice {
    final action = [
      'tus salidas',
      'tu entrenamiento',
      'las tareas exteriores',
      'tu recorrido',
    ][profile];
    final tip = switch (cause) {
      'Radiación UV' => 'Busca sombra y usa protección solar.',
      'Calor' => 'Evita las horas más cálidas y ten agua disponible.',
      'Viento' => 'Evita zonas expuestas a ráfagas.',
      'Frío' => 'Lleva abrigo y revisa las condiciones del trayecto.',
      'Lluvia posible' => 'Lleva protección contra la lluvia.',
      _ => 'Revisa el pronóstico antes de salir.',
    };
    return 'Para $action, considera el tramo de ${window()}. $tip';
  }

  String window() {
    final i = w.best(profile);
    return '${w.clock(i)} a ${w.clock(i + 2)} del ${w.at(i).day}/${w.at(i).month}';
  }

  Widget stamp() => Row(
    children: [
      Expanded(
        child: txt(
          '$status · ${date(w.at(n))} · ${w.clock(n)}',
          13,
          frozen || old ? colors[1] : mint,
        ),
      ),
      IconButton(
        tooltip: 'Actualizar pronóstico',
        onPressed: busy ? null : refresh,
        icon: busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.refresh, size: 21),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: tab == 2 && store != null
          ? _Agenda(host: this, store: store!)
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: search,
                          icon: const Icon(Icons.location_on_outlined),
                          label: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const Icon(Icons.expand_more),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Buscar',
                        onPressed: search,
                        icon: const Icon(Icons.search),
                      ),
                      IconButton(
                        tooltip: 'Mi ubicación',
                        onPressed: locate,
                        icon: const Icon(Icons.my_location),
                      ),
                    ],
                  ),
                  stamp(),
                  Expanded(
                    child: tab == 1
                        ? map()
                        : ListView(
                            key: ValueKey('$tab-$city'),
                            padding: const EdgeInsets.only(bottom: 24),
                            children: [
                              ...switch (tab) {
                                0 => home(),
                                3 => alerts(),
                                _ => settings(),
                              },
                              gap(20),
                              txt(
                                'ClimatIA   /   Coquimbo, Chile   ·   v0.2.1\nDatos de Open-Meteo · CC BY 4.0 · Hora de Chile',
                                12,
                                muted,
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (i) => setState(() => tab = i),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.wb_sunny_outlined),
          label: 'Inicio',
        ),
        NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Mapa'),
        NavigationDestination(
          icon: Icon(Icons.calendar_month_outlined),
          label: 'Agenda',
        ),
        NavigationDestination(
          icon: Icon(Icons.notifications_none),
          label: 'Avisos',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          label: 'Perfil',
        ),
      ],
    ),
  );
  String sky(int i) {
    final c = w.val(code, i);
    return c == 0
        ? 'Despejado'
        : c <= 2
        ? 'Sol y nubes'
        : c == 3
        ? 'Nublado'
        : c <= 48
        ? 'Niebla'
        : c >= 95
        ? 'Tormenta'
        : c >= 71 && c <= 77
        ? 'Nieve'
        : 'Precipitación';
  }

  IconData icon(int i) => w.val(code, i) >= 50
      ? Icons.grain
      : w.val(code, i) >= 3
      ? Icons.cloud_outlined
      : w.at(i).hour < 7 || w.at(i).hour >= 20
      ? Icons.nights_stay_outlined
      : Icons.wb_sunny_outlined;
  List<Widget> home() => [
    ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: CustomPaint(
        painter: Sky(
          w.at(n).hour < 7 || w.at(n).hour >= 20,
          w.val(code, n) >= 3,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(21, 20, 18, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              txt(
                'CLIMATIA    /    IV REGIÓN',
                11,
                Colors.white,
                FontWeight.w800,
              ),
              txt(
                '${w.val(temp, n).round()}°',
                72,
                Colors.white,
                FontWeight.w300,
              ),
              txt(sky(n), 18, Colors.white, FontWeight.bold),
            ],
          ),
        ),
      ),
    ),
    gap(),
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        for (final item in [
          (hum, 'Humedad', '%'),
          (wind, 'Viento', ' km/h'),
          (uv, 'UV', ''),
          (rain, 'Lluvia', '%'),
        ])
          Column(
            children: [
              txt(item.$2, 12, muted),
              txt('${w.val(item.$1, n).round()}${item.$3}', 16),
            ],
          ),
      ],
    ),
    gap(16),
    if (store != null) ...[agendaSummary(), gap()],
    notice(),
    title('Próximas horas'),
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = n; i < n + 24; i++)
            Padding(
              padding: const EdgeInsets.only(right: 7),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 13,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: i == n ? const Color(0xff205465) : panel,
                ),
                child: Column(
                  children: [
                    txt(w.clock(i), 13, muted),
                    gap(9),
                    Icon(icon(i), color: colors[1]),
                    gap(8),
                    txt('${w.val(temp, i).round()}°', 17),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
    title('Predicción local'),
    modelCard(),
    title('Siete días'),
    card([for (int d = 0; d < 7; d++) daily(d)]),
  ];
  Widget daily(int d) {
    final i = 24 + 24 * d,
        values = List.generate(24, (j) => w.val(temp, i + j));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(child: txt(days[w.at(i).weekday - 1])),
          Icon(icon(i + 14), color: mint, size: 21),
          gap(14),
          txt('${values.reduce(min).round()}°', 15, muted),
          gap(10),
          txt('${values.reduce(max).round()}°', 16),
        ],
      ),
    );
  }

  Widget notice() => card([
    Row(
      children: [
        Icon(Icons.shield_outlined, color: colors[risk(peak)]),
        gap(6),
        Expanded(
          child: txt(
            'Riesgo ${levels[risk(peak)].toLowerCase()} · 6 h',
            16,
            colors[risk(peak)],
            FontWeight.w700,
          ),
        ),
        IconButton(
          onPressed: speak,
          tooltip: 'Escuchar',
          icon: const Icon(Icons.volume_up_outlined),
        ),
      ],
    ),
    txt(summary, 19),
    gap(6),
    txt(advice, 15, muted),
    if (tab == 0)
      TextButton(
        onPressed: () => setState(() => tab = 3),
        child: const Text('Ver análisis y avisos  →'),
      ),
  ]);
  Widget modelCard() => card([
    txt('IA EN EL DISPOSITIVO   /   +3 H', 12, mint, FontWeight.bold),
    gap(),
    txt('${prediction.toStringAsFixed(1)} °C a las ${w.clock(n + 3)}', 23),
    txt(
      'Open-Meteo para esa hora: ${w.val(temp, n + 3).toStringAsFixed(1)} °C',
      14,
      muted,
    ),
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 10),
      title: txt('¿Cómo se calculó?', 15, mint),
      children: [
        txt(
          'Regresión lineal con temperatura, cambio en 3 h, humedad, viento y hora. Se ejecuta en tu teléfono.\n\nEntrenamiento 2024: ${model["train"]} ejemplos. Prueba 2025: ${model["test"]} casos. Error absoluto medio: ${model["mae"]} °C frente a ${model["baseline"]} °C al mantener la temperatura inicial.\n\nArchivo de Open-Meteo en La Serena, Coquimbo, Vicuña y Ovalle. Estimación experimental, sin validación en estaciones ni comparación de precisión con el pronóstico del proveedor.',
          14,
          muted,
        ),
      ],
    ),
  ]);
  Widget agendaSummary() {
    final tasks = store!.tasks.where((t) => !t.done).toList();
    final today = tasks.where((t) => t.date == day(DateTime.now())).toList();
    final lateCount = tasks.where((t) => t.late(DateTime.now())).length;
    return card([
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.calendar_month, color: mint),
        title: txt('Tu día · ${today.length} pendientes', 16),
        subtitle: txt(
          lateCount > 0
              ? '$lateCount atrasadas'
              : today.firstOrNull?.name ?? 'Organiza tus actividades',
          13,
          muted,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => setState(() {
          selected = day(DateTime.now());
          filter = lateCount > 0 ? 2 : 0;
          tab = 2;
        }),
      ),
    ]);
  }

  List<Widget> alerts() => [
    if (store != null) agendaSummary(),
    title('Avisos preventivos'),
    notice(),
    gap(),
    card([
      txt('Planifica tu actividad', 18),
      gap(),
      txt(profiles[profile], 14, mint),
      txt(window(), 18),
      gap(),
      txt(
        'Franja de dos horas con menor exposición estimada entre las 08 y las 20 h, durante las próximas 24 h. Puede haber riesgos incluso en esa franja.',
        14,
        muted,
      ),
    ]),
    title('Evolución del riesgo'),
    card([
      for (int i = n; i <= n + 6; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              txt(w.clock(i), 14, muted),
              gap(),
              Expanded(
                child: txt(
                  '${w.factor(i, heat: heat(i))}${i == n + 3 ? " · IA" : ""}',
                  14,
                ),
              ),
              txt(levels[risk(i)], 14, colors[risk(i)]),
            ],
          ),
        ),
      gap(),
      txt(
        'A +3 h se usa la temperatura del modelo local. El resto proviene del pronóstico. Niveles experimentales según UV, temperatura, viento y probabilidad de lluvia.',
        13,
        muted,
      ),
    ]),
    gap(),
    modelCard(),
    gap(),
    OutlinedButton.icon(
      onPressed: notify,
      icon: const Icon(Icons.notifications_active_outlined),
      label: const Text('Probar notificación local'),
    ),
    gap(),
    txt(
      'Demostración sin vigilancia en segundo plano. Consulta siempre los avisos oficiales de la DMC y SENAPRED.',
      14,
      muted,
    ),
  ];
  Future<void> notify() async {
    try {
      await const MethodChannel('climatia/demo')
          .invokeMethod('notify', 'Prueba · $name · $summary');
    } catch (_) {
      message('Habilita las notificaciones de ClimatIA y vuelve a probar.');
    }
  }

  List<Widget> settings() => [
    title('Tu actividad'),
    card([
      txt('¿Qué quieres planificar?', 18),
      gap(),
      Wrap(
        spacing: 8,
        children: [
          for (int i = 0; i < profiles.length; i++)
            ChoiceChip(
              label: Text(profiles[i]),
              selected: i == profile,
              onSelected: (_) {
                prefs.setInt('profile', i);
                setState(() => profile = i);
              },
            ),
        ],
      ),
      gap(),
      txt(
        'La actividad ajusta el peso del calor, la radiación y la temperatura de confort en el planificador.',
        14,
        muted,
      ),
    ]),
    title('Modo de demostración'),
    card([
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: txt('Usar ejemplo guardado'),
        subtitle: txt('24 de diciembre de 2026 · 13:00', 13, muted),
        value: frozen,
        onChanged: (v) {
          if (v) {
            setState(() => demo = true);
          } else if (live != null) {
            setState(() => demo = false);
          } else {
            refresh();
          }
        },
      ),
      txt(
        'Pronósticos archivados para las 15 comunas. Funciona sin internet. La actualización manual vuelve a consultar Open-Meteo.',
        14,
        muted,
      ),
    ]),
    title('Privacidad y fuentes'),
    card([
      txt(
        'Tu posición aproximada se usa en el teléfono para seleccionar el punto más cercano. La consulta meteorológica envía siempre los mismos 15 puntos públicos. Tus preferencias se guardan en este dispositivo.\n\nVoz mediante el motor de Android. La disponibilidad sin conexión depende de las voces instaladas.\n\nCartografía simplificada de Caracena/chile-geojson. Los valores representan puntos de referencia, no toda la comuna.',
        14,
        muted,
      ),
    ]),
  ];
  Widget map() {
    final key = [temp, uv, wind, rain, temp][layer];
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (int i = 0; i < 5; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: Text(['°C', 'UV', 'km/h', 'Lluvia %', 'Riesgo'][i]),
                    selected: layer == i,
                    onSelected: (_) => setState(() => layer = i),
                  ),
                ),
            ],
          ),
        ),
        gap(6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: FlutterMap(
              options: MapOptions(
                backgroundColor: const Color(0xff0d3447),
                initialCenter: const LatLng(-30.58, -71.0),
                initialZoom: 7.25,
                minZoom: 6,
                maxZoom: 12,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                PolygonLayer(
                  polygons: [
                    for (final List path in paths)
                      Polygon(
                        points: [for (final p in path) LatLng(p[0], p[1])],
                        color: const Color(0xff225450),
                        borderColor: const Color(0xff64928a),
                        borderStrokeWidth: 1,
                      ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    for (final j in [
                      ...List.generate(15, (i) => i).where((i) => i != city),
                      city,
                    ])
                      Marker(
                        point: LatLng(places[j][1], places[j][2]),
                        width: 46,
                        height: 34,
                        child: Semantics(
                          label: places[j][0],
                          button: true,
                          child: GestureDetector(
                            onTap: () => select(j),
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: j == city ? Colors.white : base,
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                  color: colors[weather(j).risk(n)],
                                ),
                                child: txt(
                                  layer == 4
                                      ? ['B', 'M', 'A', 'MA'][weather(j)
                                            .risk(n)]
                                      : '${weather(j).val(key, n).round()}${layer == 0 ? "°" : ""}',
                                  13,
                                  base,
                                  FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        gap(9),
        Wrap(
          spacing: 10,
          children: [
            for (int i = 0; i < 4; i++) txt('● ${levels[i]}', 12, colors[i]),
          ],
        ),
        gap(6),
        txt(
          'Color por riesgo · Amplía y toca un punto para abrirlo',
          12,
          muted,
        ),
        gap(8),
      ],
    );
  }
}
