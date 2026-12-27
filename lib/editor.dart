part of 'main.dart';

class _Editor extends StatefulWidget {
  final Task task;
  final _HomeState host;
  final bool editing;
  const _Editor(this.task, this.host, this.editing);
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final data = Map<String, dynamic>.from(widget.task.v);
  Task get t => Task(data);
  late final titleCtrl = TextEditingController(text: t.name),
      descCtrl = TextEditingController(text: t.desc);
  bool saving = false;
  @override
  void dispose() {
    titleCtrl.dispose();
    descCtrl.dispose();
    super.dispose();
  }

  void change(String k, dynamic v) => setState(() => data[k] = v);
  void warn(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));
  Future<void> save() async {
    if (saving) return;
    if (titleCtrl.text.trim().isEmpty) {
      warn('Escribe un título.');
      return;
    }
    if (t.limit != null && t.limit!.isBefore(t.date)) {
      warn('La fecha límite es anterior a la actividad.');
      return;
    }
    if ((t.time ?? 0) + t.duration > 1440) {
      warn('Elige una duración que termine en el mismo día.');
      return;
    }
    setState(() => saving = true);
    try {
      if (t.reminder != null && !await permission()) {
        if (mounted) {
          warn('Autoriza las notificaciones o desactiva el recordatorio.');
        }
        return;
      }
      if (!mounted) return;
      data['name'] = titleCtrl.text.trim();
      data['desc'] = descCtrl.text.trim();
      if (widget.task.v['series'] != null) data.remove('series');
      final corrected =
          data['category'] != null &&
          data['category'] != auto &&
          data['category'] != widget.task.v['category'];
      await widget.host.store!.save(t, correct: corrected);
      if (mounted) Navigator.pop(context, t);
    } catch (_) {
      if (mounted) {
        warn('No se pudo guardar. Revisa los permisos e inténtalo de nuevo.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> pick(String k) async {
    final d = await showDatePicker(
      context: context,
      initialDate: k == 'date' ? t.date : t.limit ?? t.date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100, 12, 31),
    );
    if (d != null && mounted) change(k, keyDay(d));
  }

  Future<void> gps() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      if (p != LocationPermission.always &&
          p != LocationPermission.whileInUse) {
        throw Exception();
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
        widget.host.places[i][1],
        widget.host.places[i][2],
      );
      final best = List.generate(
        widget.host.places.length,
        (i) => i,
      ).reduce((a, b) => dist(a) < dist(b) ? a : b);
      if (dist(best) > 85000) throw Exception();
      if (mounted) change('city', best);
    } catch (_) {
      if (mounted) {
        warn('No hay un punto cercano disponible. Selecciona la comuna.');
      }
    }
  }

  Widget field(
    String label,
    String k,
    Map<dynamic, String> options,
    dynamic value,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: DropdownButtonFormField<dynamic>(
      key: ValueKey("$k:$value"),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final e in options.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => change(k, v),
    ),
  );
  Map<int, String> choices(List names) => {
    for (int i = 0; i < names.length; i++) i: names[i],
  };
  @override
  Widget build(BuildContext context) {
    final h = widget.host;
    final sub = t.parent != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.editing ? "Editar" : "Nueva"} ${sub ? "subtarea" : "tarea"}',
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : save,
            child: const Text('Guardar'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            if (sub)
              txt(
                'En ${h.store!.tasks.firstWhere((a) => a.id == t.parent).name}',
                14,
                mint,
              ),
            TextField(
              controller: titleCtrl,
              autofocus: !widget.editing,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(
                hintText: '¿Qué quieres hacer?',
                border: InputBorder.none,
              ),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: descCtrl,
              minLines: 1,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText: 'Descripción y detalles',
                border: InputBorder.none,
              ),
              onChanged: (_) => setState(() {}),
            ),
            gap(),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.calendar_today, size: 17),
                  label: Text(date(t.date)),
                  onPressed: () => pick('date'),
                ),
                InputChip(
                  avatar: const Icon(Icons.schedule, size: 17),
                  label: Text(t.time == null ? 'Sin hora' : hh(t.time!)),
                  onDeleted: t.time == null ? null : () => change('time', null),
                  onPressed: () async {
                    final v = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay.fromDateTime(t.start),
                    );
                    if (v != null && mounted) {
                      change('time', v.hour * 60 + v.minute);
                    }
                  },
                ),
                InputChip(
                  avatar: const Icon(Icons.flag_outlined, size: 17),
                  label: Text(
                    t.limit == null
                        ? 'Fecha límite'
                        : 'Límite · ${date(t.limit!)}',
                  ),
                  onPressed: () => pick('limit'),
                  onDeleted: t.limit == null
                      ? null
                      : () => change('limit', null),
                ),
              ],
            ),
            gap(),
            Row(
              children: [
                Expanded(
                  child: field('Duración', 'duration', {
                    for (final n in [15, 30, 45, 60, 90, 120, 180, 240, 480])
                      n: '$n min',
                  }, t.duration),
                ),
                gap(),
                Expanded(
                  child: field(
                    'Prioridad',
                    'priority',
                    choices(priorities),
                    t.priority,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: field(
                    'Comuna',
                    'city',
                    choices(h.places.map((e) => e[0]).toList()),
                    t.city,
                  ),
                ),
                IconButton(
                  tooltip: 'Usar ubicación actual',
                  onPressed: gps,
                  icon: const Icon(Icons.my_location, color: mint),
                ),
              ],
            ),
            field('Traslado de ida', 'mode', choices(modes), t.mode),
            if (t.mode > 0)
              field('Duración del viaje', 'trip', {
                for (final n in [5, 10, 15, 20, 30, 45, 60, 90, 120])
                  n: '$n min',
              }, t.trip),
            field(
              'Avisarme ${t.time == null ? "(referencia 09:00)" : ""}',
              'reminder',
              const {
                null: 'Sin recordatorio',
                0: 'Al comenzar',
                10: '10 minutos antes',
                30: '30 minutos antes',
                60: '1 hora antes',
                1440: '1 día antes',
              },
              t.reminder,
            ),
            if (!sub) field('Repetición', 'repeat', choices(repeats), t.repeat),
            if (t.repeat != 0)
              txt(
                'Se generan tareas independientes hasta la fecha límite o por tramos de 62 días. Las subtareas pertenecen a su fecha. Los cambios de texto se aplican a esta cita y a las futuras aún no creadas.',
                13,
                muted,
              ),
            gap(),
            field('Categoría', 'category', {
              for (final k in [
                auto,
                ...(h.store!.model['centers'] as Map).keys,
              ])
                k: k,
            }, data['category'] ?? auto),
            txt(
              'Lectura local · ${category(t.copy({"name": titleCtrl.text, "desc": descCtrl.text, "category": auto}), h.store!.tasks, h.store!.model)}',
              14,
              mint,
            ),
            gap(),
            txt(
              'Las correcciones se conservan solo en este teléfono para futuras mejoras. Puedes borrarlas en ajustes de Agenda.',
              13,
              muted,
            ),
            gap(24),
            FilledButton(
              onPressed: saving ? null : save,
              child: const Text('Guardar actividad'),
            ),
          ],
        ),
      ),
    );
  }
}
