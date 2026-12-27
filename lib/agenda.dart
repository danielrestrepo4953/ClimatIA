part of 'main.dart';

const months = [
  'Enero',
  'Febrero',
  'Marzo',
  'Abril',
  'Mayo',
  'Junio',
  'Julio',
  'Agosto',
  'Septiembre',
  'Octubre',
  'Noviembre',
  'Diciembre',
];

class _Agenda extends StatefulWidget {
  final _HomeState host;
  final AgendaStore store;
  const _Agenda({required this.host, required this.store});
  @override
  State<_Agenda> createState() => _AgendaState();
}

class _AgendaState extends State<_Agenda> {
  _HomeState get h => widget.host;
  AgendaStore get s => widget.store;
  DateTime get selected => h.selected;
  int get filter => h.filter;
  String? expanded;
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void choose(DateTime d) {
    setState(() {
      h.selected = day(d);
      h.filter = 0;
      expanded = null;
    });
    if (d.isAfter(plus(DateTime.now(), 30))) {
      s.expand(DateTime(d.year, d.month + 1, 0));
    }
  }

  Future<bool> confirm(String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> edit({Task? task, Task? parent}) async {
    final t =
        task ??
        Task({
          'id': DateTime.now().microsecondsSinceEpoch.toString(),
          'name': '',
          'date': keyDay(parent?.date ?? selected),
          'parent': parent?.id,
          'city': parent?.city ?? h.prefs.getInt('agendaCity') ?? h.city,
        });
    final result = await Navigator.push<Task>(
      context,
      MaterialPageRoute(builder: (_) => _Editor(t, h, task != null)),
    );
    if (!mounted || result == null) return;
    choose(result.date);
    setState(() => expanded = result.id);
    if (scroll.hasClients) scroll.jumpTo(0);
    if (s.notificationError) {
      h.message('Tarea guardada. Revisa los permisos de avisos.');
    }
  }

  Future<void> toggle(Task t) async {
    final children = s.tasks.where((x) => x.parent == t.id);
    if (!t.done && children.any((x) => !x.done)) {
      h.message('Completa primero las subtareas pendientes.');
      return;
    }
    await s.save(t.copy({'done': !t.done}));
    if (!mounted || t.parent == null || t.done) return;
    final p = s.tasks.firstWhere((x) => x.id == t.parent);
    if (!p.done &&
        s.tasks.where((x) => x.parent == p.id).every((x) => x.done) &&
        await confirm('¿Completar también «${p.name}»?', 'Completar')) {
      await s.save(p.copy({'done': true}));
    }
  }

  Future<void> settings() async {
    int first = s.first,
        last = s.last,
        city = h.prefs.getInt('agendaCity') ?? h.city;
    bool watch = s.watch;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                txt('Preferencias de agenda', 20),
                gap(18),
                DropdownButtonFormField<int>(
                  initialValue: city,
                  decoration: const InputDecoration(
                    labelText: 'Comuna predeterminada',
                  ),
                  items: [
                    for (int i = 0; i < h.places.length; i++)
                      DropdownMenuItem(value: i, child: Text(h.places[i][0])),
                  ],
                  onChanged: (v) => update(() => city = v!),
                ),
                gap(18),
                txt('Ventana para sugerencias y traslados', 14, muted),
                txt('${hh(first * 60)} — ${hh(last * 60)}', 20, mint),
                RangeSlider(
                  min: 0,
                  max: 24,
                  divisions: 24,
                  values: RangeValues(first.toDouble(), last.toDouble()),
                  onChanged: (v) {
                    if (v.end > v.start) {
                      update(() {
                        first = v.start.round();
                        last = v.end.round();
                      });
                    }
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cambios meteorológicos'),
                  subtitle: const Text(
                    'Revisar próximas 24 h cada 2 h aprox. Android puede retrasar avisos. Requiere internet y usa datos reales.',
                  ),
                  value: watch,
                  onChanged: (v) => update(() => watch = v),
                ),
                TextButton(
                  onPressed: () async {
                    if (await confirm(
                      '¿Borrar el historial local de correcciones?',
                      'Borrar',
                    )) {
                      await s.db.delete('corrections');
                      h.message('Correcciones borradas');
                    }
                  },
                  child: const Text('Borrar correcciones guardadas'),
                ),
                FilledButton(
                  onPressed: () async {
                    if (watch && !await permission()) {
                      update(() => watch = false);
                      h.message('Activa las notificaciones en Android.');
                      return;
                    }
                    await h.prefs.setInt('agendaCity', city);
                    await s.settings(first, last, watch);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Guardar preferencias'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget calendar() {
    final start = DateTime(selected.year, selected.month),
        count = DateTime(selected.year, selected.month + 1, 0).day;
    final pad = start.weekday - 1;
    final today = day(DateTime.now());
    final dots = <String, int>{};
    for (final t in s.tasks.where((t) => !t.done)) {
      final k = keyDay(t.date);
      dots[k] = max(dots[k] ?? 0, t.late(DateTime.now()) ? 3 : t.priority);
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 0, 7, 8),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Mes anterior',
                onPressed: () => choose(DateTime(start.year, start.month - 1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Center(
                  child: txt(
                    '${months[start.month - 1]} ${start.year}',
                    17,
                    Colors.white,
                    FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Mes siguiente',
                onPressed: () => choose(DateTime(start.year, start.month + 1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              for (final l in ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
                Expanded(child: Center(child: txt(l, 12, muted))),
            ],
          ),
          gap(4),
          for (int week = 0; week < (count + pad + 6) ~/ 7; week++)
            Row(
              children: [
                for (int col = 0; col < 7; col++)
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final d = plus(start, week * 7 + col - pad);
                        final active = d == selected, mark = dots[keyDay(d)];
                        return SizedBox(
                          height: 40,
                          child: d.month != start.month
                              ? null
                              : Semantics(
                                  button: true,
                                  selected: active,
                                  label: date(d),
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => choose(d),
                                    child: Center(
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 150,
                                        ),
                                        width: 37,
                                        height: 37,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: active ? mint : null,
                                          border: d == today
                                              ? Border.all(color: mint)
                                              : null,
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            txt(
                                              '${d.day}',
                                              14,
                                              active ? base : Colors.white,
                                              active
                                                  ? FontWeight.bold
                                                  : FontWeight.normal,
                                            ),
                                            if (mark != null)
                                              Container(
                                                width: 5,
                                                height: 5,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: active
                                                      ? base
                                                      : colors[mark],
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                        );
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget taskRow(Task t) {
    final open = expanded == t.id,
        late = t.late(DateTime.now()),
        children = s.tasks.where((a) => a.parent == t.id).toList();
    final parent = s.tasks.where((a) => a.id == t.parent).firstOrNull;
    final cat = category(t, s.tasks, s.model);
    final p = h.old && !late && !t.done
        ? const Plan("Sin pronóstico vigente")
        : plan(
            t,
            s.tasks,
            cat,
            h.weather(t.city),
            h.model['weights'],
            DateTime.now(),
            s.first,
            s.last,
          );
    final r = p.current;
    final reason = cat == unknown
        ? 'Categoría incierta · indica el tipo de actividad'
        : p.note;
    final color = t.done
        ? muted
        : late
        ? colors[3]
        : r == null
        ? muted
        : colors[r.level];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: panel,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: const EdgeInsets.only(left: 3, right: 9),
              horizontalTitleGap: 4,
              leading: IconButton(
                tooltip: t.done ? 'Reabrir' : 'Completar',
                onPressed: () => toggle(t),
                icon: Icon(
                  t.done ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: t.done ? mint : colors[t.priority],
                ),
              ),
              onTap: () => setState(() => expanded = open ? null : t.id),
              trailing: Icon(open ? Icons.expand_less : Icons.expand_more),
              title: Text(
                t.name,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  decoration: t.done ? TextDecoration.lineThrough : null,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (parent != null) txt('↳ ${parent.name}', 12, mint),
                  txt(
                    '${filter == 0 ? "" : "${date(t.date)} · "}${t.time == null ? "Sin hora" : hh(t.time!)} · ${h.places[t.city][0]}${children.isEmpty ? "" : " · ${children.where((a) => a.done).length}/${children.length}"}',
                    13,
                    muted,
                  ),
                  if (!t.done)
                    txt(
                      late
                          ? 'Atrasada'
                          : p.slot != null
                          ? 'Sugerencia · ${hh(p.slot!)}'
                          : reason,
                      13,
                      color,
                    ),
                ],
              ),
            ),
            if (open)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(),
                    if (t.desc.isNotEmpty) txt(t.desc),
                    gap(5),
                    txt(
                      '${priorities[t.priority]} · ${t.duration} min${t.limit == null ? "" : " · Límite ${date(t.limit!)}"}${t.repeat == 0 ? "" : " · ${repeats[t.repeat]}"}',
                      13,
                      muted,
                    ),
                    if (t.trip > 0)
                      txt('${modes[t.mode]} · ${t.trip} min de ida', 13, muted),
                    if (t.reminder != null &&
                        !t.done &&
                        !t.start
                            .subtract(Duration(minutes: t.reminder!))
                            .isAfter(DateTime.now()))
                      txt('La hora del aviso ya pasó.', 13, colors[1]),
                    if (t.reminder != null)
                      txt('Recordatorio · ${t.reminder} min antes', 13, muted),
                    gap(),
                    txt('Análisis de actividad', 14, mint, FontWeight.bold),
                    gap(4),
                    txt(
                      '$cat · esfuerzo ${effort(cat)}${cat == unknown
                          ? ""
                          : cat == "Interior"
                          ? " · interior"
                          : " · exterior"}',
                      14,
                    ),
                    gap(5),
                    txt(
                      '${r == null ? "" : "Riesgo ${levels[r.level].toLowerCase()} · "}${p.note}',
                      14,
                      color,
                    ),
                    if (r != null && r.level > 0)
                      txt(
                        t.mode == 2
                            ? 'Revisa el viento y la lluvia antes de pedalear.'
                            : cat == 'Secado'
                            ? 'Valora un lugar cubierto y ventilado.'
                            : cat == 'Trabajo exterior'
                            ? 'Revisa la exposición antes de iniciar el trabajo.'
                            : 'Revisa las condiciones antes de salir.',
                        14,
                        muted,
                      ),
                    if (r != null || p.slot != null)
                      txt(
                        '${h.status} · ${date(h.weather(t.city).at(h.n))} ${h.weather(t.city).clock(h.n)}${r?.ia == true || p.alternative?.ia == true ? " · IA térmica +3 h" : ""}',
                        12,
                        muted,
                      ),
                    if (p.slot != null)
                      txt(
                        'Franja disponible · riesgo ${levels[p.alternative!.level].toLowerCase()} · ${p.alternative!.reason}',
                        13,
                        mint,
                      ),
                    if (p.slot != null && !h.old)
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.schedule),
                        label: Text(
                          'Proponer ${hh(p.slot!)} – ${hh(p.slot! + t.duration)}',
                        ),
                        onPressed: () async {
                          if (await confirm(
                            '¿Programar «${t.name}» a las ${hh(p.slot!)} el ${date(t.date)}?',
                            'Aceptar',
                          )) {
                            await s.save(
                              t.copy({
                                'time': p.slot,
                                if (t.v['series'] != null) 'series': null,
                              }),
                            );
                          }
                        },
                      ),
                    if (h.old && !h.frozen)
                      txt(
                        'Actualiza el pronóstico para reprogramar.',
                        13,
                        colors[1],
                      ),
                    if (children.isNotEmpty)
                      for (final c in children)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: IconButton(
                            onPressed: () => toggle(c),
                            icon: Icon(
                              c.done
                                  ? Icons.check_circle
                                  : Icons.circle_outlined,
                            ),
                          ),
                          title: Text(c.name),
                          subtitle: Text(date(c.date)),
                          onTap: () {
                            choose(c.date);
                            setState(() => expanded = c.id);
                          },
                        ),
                    Wrap(
                      children: [
                        if (parent == null)
                          TextButton.icon(
                            onPressed: () => edit(parent: t),
                            label: const Text('Subtarea'),
                            icon: const Icon(Icons.add),
                          ),
                        IconButton(
                          tooltip: 'Editar',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => edit(task: t),
                        ),
                        IconButton(
                          tooltip: 'Eliminar',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            if (await confirm(
                              '¿Eliminar «${t.name}» y sus subtareas?${t.repeat == 0 ? "" : " También se cancelarán las próximas repeticiones sin cambios."}',
                              'Eliminar',
                            )) {
                              await s.delete(t);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final rows = s.tasks
        .where(
          (t) => switch (filter) {
            0 => t.date == selected,
            1 => !t.done,
            2 => t.late(now),
            _ => t.done,
          },
        )
        .toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => edit(),
        tooltip: 'Nueva tarea',
        backgroundColor: mint,
        foregroundColor: base,
        child: const Icon(Icons.add, size: 32),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: txt('Agenda', 25, Colors.white, FontWeight.bold),
                ),
                TextButton(
                  onPressed: () => choose(day(now)),
                  child: const Text('Hoy'),
                ),
                IconButton(
                  tooltip: 'Preferencias',
                  onPressed: settings,
                  icon: const Icon(Icons.tune),
                ),
              ],
            ),
            Expanded(
              child: ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.only(bottom: 95),
                itemCount: rows.length + 1,
                itemBuilder: (_, i) {
                  if (i > 0) return taskRow(rows[i - 1]);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      calendar(),
                      gap(6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (int j = 0; j < 4; j++)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  showCheckmark: false,
                                  selected: filter == j,
                                  label: Text(
                                    [
                                      'Día',
                                      'Pendientes',
                                      'Atrasadas',
                                      'Hechas',
                                    ][j],
                                  ),
                                  onSelected: (_) =>
                                      setState(() => h.filter = j),
                                ),
                              ),
                          ],
                        ),
                      ),
                      gap(10),
                      txt(
                        '${filter == 0 ? "${days[selected.weekday - 1]} ${selected.day}" : ['', 'Pendientes', 'Atrasadas', 'Completadas'][filter]}  ·  ${rows.length}',
                        17,
                        Colors.white,
                        FontWeight.bold,
                      ),
                      gap(),
                      if (rows.isEmpty)
                        card([
                          txt(
                            filter == 0
                                ? 'Un día libre'
                                : 'Sin actividades en esta lista',
                            16,
                            mint,
                          ),
                          if (filter == 0)
                            TextButton.icon(
                              onPressed: () => edit(),
                              icon: const Icon(Icons.add),
                              label: const Text('Crear una tarea'),
                            ),
                        ]),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
