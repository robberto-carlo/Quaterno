part of '../album.dart';

/// Weekly timetable: moving, deleting and looking up classes.
mixin _SchedulePage on _ClassForm, _ScheduleImport {
  Future<void> addSchedule() async {
    if (importingSchedule) return;
    final choice = await sheet<String>(
      (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: title('Agregar al horario', 26)),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          scheduleOption(
            Icons.edit_calendar_outlined,
            'Crear clase manual',
            note('Elige materia, día y hora'),
            () => Navigator.pop(context, 'manual'),
          ),
          const SizedBox(height: 10),
          scheduleOption(
            Icons.file_upload_outlined,
            'Importar horario del Tec',
            note('PDF de IRIS · Descargar horario'),
            () => Navigator.pop(context, 'import'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'manual') await schedule();
    if (choice == 'import') await importTecSchedule();
  }

  Widget scheduleOption(
    IconData icon,
    String name,
    Widget subtitle,
    VoidCallback onTap, {
    List<Color>? colors,
    IconData trailing = Icons.chevron_right_rounded,
    bool danger = false,
  }) => Material(
    color: danger ? palette.dangerTint : palette.background,
    borderRadius: BorderRadius.circular(16),
    child: ListTile(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: danger ? palette.danger.withValues(alpha: .35) : line,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors?[0] ?? palette.tint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: colors?[1] ?? blue),
      ),
      title: Text(
        name,
        style: TextStyle(
          color: danger ? palette.danger : ink,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: subtitle,
      trailing: Icon(trailing, color: danger ? palette.danger : muted),
      onTap: onTap,
    ),
  );

  /// Moves a class dragged in the calendar, after checking for overlaps.
  Future<void> moveClass(Slot old, int day, int start) async {
    if (!editingSchedule || movingClass || !slots.contains(old)) return;
    final updated = moveSession(old, day, start, slots);
    if (updated == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ese día queda fuera de las fechas de esta clase.'),
        ),
      );
      return;
    }
    final moved = movedSlot(old, day, start)!;
    if (sameSlot(moved, old)) return;
    final clashes = {
      for (final s in updated)
        if (!sameSlot(s, moved) && slotsOverlap(s, moved)) s['name'] as String,
    }..remove(old['name']);
    movingClass = true;
    try {
      await channel.invokeMethod('save', settingsJson(names, updated));
      if (!mounted) return;
      setState(() => slots = updated);
      unawaited(sync());
      touchFeedback(confirm: true);
      if (clashes.isNotEmpty) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Se empalma con ${clashes.join(', ')}. Las fotos de esa hora quedarán en Sin materia.',
              ),
            ),
          );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo guardar el cambio. La clase sigue en su posición anterior.',
            ),
          ),
        );
      }
    } finally {
      movingClass = false;
    }
  }

  String get weekCaption {
    final end = DateTime(
      calendarWeek.year,
      calendarWeek.month,
      calendarWeek.day + 6,
    );
    final firstMonth = months[calendarWeek.month - 1].substring(0, 3);
    final lastMonth = months[end.month - 1].substring(0, 3);
    if (calendarWeek.year != end.year) {
      return '${calendarWeek.day} $firstMonth ${calendarWeek.year} – ${end.day} $lastMonth ${end.year}';
    }
    if (calendarWeek.month != end.month) {
      return '${calendarWeek.day} $firstMonth – ${end.day} $lastMonth ${end.year}';
    }
    return '${calendarWeek.day}–${end.day} $firstMonth ${end.year}';
  }

  Future<void> chooseWeek() async {
    final date = await showDatePicker(
      context: context,
      initialDate: calendarWeek,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      helpText: 'Elegir semana',
      cancelText: 'Cancelar',
      confirmText: 'Ver semana',
    );
    if (date != null && mounted) setState(() => calendarWeek = mondayOf(date));
  }

  Widget classChip(String name, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: subjectColors(name)[0],
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: subjectColors(name)[1],
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  /// Removes classes of one subject or all, whole or only on some days.
  Future<void> deleteScheduleClasses() async {
    if (slots.isEmpty || movingClass || importingSchedule) return;
    final subjects = {for (final slot in slots) slot['name'] as String};
    final selected = await sheet<String>(
      (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: title('Borrar clases', 26)),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: muted),
              ),
            ],
          ),
          note('Tus materias y fotos se conservan.'),
          const SizedBox(height: 16),
          for (final name in subjects) ...[
            scheduleOption(
              Icons.auto_stories_rounded,
              name,
              WeekDays(scheduledDays(name), subjectColors(name)[1]),
              () => Navigator.pop(context, name),
              colors: subjectColors(name),
              trailing: Icons.delete_outline_rounded,
            ),
            const SizedBox(height: 8),
          ],
          Divider(height: 24, color: line),
          scheduleOption(
            Icons.delete_sweep_rounded,
            'Todas las clases',
            Text(
              'Por día o el horario completo',
              style: TextStyle(color: palette.danger, fontSize: 14),
            ),
            () => Navigator.pop(context, '!'),
            colors: [palette.dangerFill, Colors.white],
            danger: true,
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    final all = selected == '!';
    final target =
        slots.where((slot) => all || slot['name'] == selected).toList()
          ..sort((a, b) {
            final day = (a['day'] as int).compareTo(b['day'] as int);
            return day == 0
                ? (a['start'] as int).compareTo(b['start'] as int)
                : day;
          });
    final available = {for (final slot in target) slot['day'] as int};
    // Nothing is chosen for the user unless there is only one possible day.
    final chosen = {if (available.length == 1) available.first};
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final going = target.where((s) => chosen.contains(s['day'])).toList();
          final count = going.length;
          final everyDay = chosen.length == available.length;
          Widget dayChip(String text, bool active, VoidCallback onTap) =>
              FilterChip(
                label: Text(text),
                selected: active,
                onSelected: (_) {
                  touchFeedback();
                  update(onTap);
                },
                showCheckmark: false,
                backgroundColor: palette.background,
                selectedColor: palette.dangerFill,
                side: BorderSide(color: active ? palette.dangerFill : line),
                shape: const StadiumBorder(),
                labelStyle: TextStyle(
                  fontFamily: 'Manrope',
                  color: active ? Colors.white : ink,
                  fontWeight: FontWeight.w700,
                ),
              );
          // What stays in the timetable fades; what will go keeps its color.
          Widget preview(String name, String text, bool active) =>
              AnimatedOpacity(
                duration: MediaQuery.disableAnimationsOf(ctx)
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
                opacity: active ? 1 : .3,
                child: classChip(name, text),
              );
          return AlertDialog(
            title: Text(
              all
                  ? '¿Qué días quieres borrar?'
                  : '¿Qué días de $selected quieres borrar?',
            ),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  children: [
                    if (available.length > 1)
                      dayChip('Todos', everyDay, () {
                        everyDay ? chosen.clear() : chosen.addAll(available);
                      }),
                    for (final day in available)
                      dayChip(
                        days[day - 1].substring(0, 3),
                        chosen.contains(day),
                        () {
                          if (!chosen.remove(day)) chosen.add(day);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                note(
                  count == 0
                      ? 'Elige uno o varios días.'
                      : 'Se ${count == 1 ? 'quitará 1 horario' : 'quitarán $count horarios'} de todos los periodos. Tus materias y fotos se conservan; los apuntes automáticos se ajustarán al horario restante.',
                ),
                Divider(height: 22, color: line),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (all)
                      for (final name in subjects)
                        preview(name, name, going.any((s) => s['name'] == name))
                    else
                      for (final (day, start) in {
                        for (final s in target)
                          (s['day'] as int, s['start'] as int),
                      })
                        preview(
                          selected,
                          '${days[day - 1].substring(0, 3)} ${hour(start)}',
                          chosen.contains(day),
                        ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: palette.dangerFill,
                  foregroundColor: Colors.white,
                ),
                onPressed: count == 0 ? null : () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
                label: const Text('Borrar'),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true || !mounted) return;
    final updated = slots
        .where(
          (s) => !((all || s['name'] == selected) && chosen.contains(s['day'])),
        )
        .toList();
    final count = slots.length - updated.length;
    try {
      await channel.invokeMethod('save', settingsJson(names, updated));
      if (!mounted) return;
      setState(() => slots = updated);
      unawaited(sync());
      touchFeedback(confirm: true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count ${count == 1 ? 'horario eliminado' : 'horarios eliminados'}',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudieron borrar los horarios. Inténtalo de nuevo.',
            ),
          ),
        );
      }
    }
  }

  /// Leaves edit mode with the timetable as it was before "Editar".
  Future<void> cancelEditing() async {
    if (movingClass) return;
    final original = slotsBeforeEditing;
    if (!identical(slots, original)) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('¿Descartar los cambios?'),
          content: note('Tu horario volverá a como estaba antes de editar.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Seguir editando'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: palette.dangerFill,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Descartar'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted || movingClass) return;
      movingClass = true;
      try {
        await channel.invokeMethod('save', settingsJson(names, original));
        if (!mounted) return;
        slots = original;
        unawaited(sync());
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No se pudieron descartar los cambios. Inténtalo de nuevo.',
              ),
            ),
          );
        }
        return;
      } finally {
        movingClass = false;
      }
    }
    setState(() => editingSchedule = false);
  }

  Widget headerPill(Widget icon, String text, VoidCallback? onTap) =>
      TextButton.icon(
        onPressed: onTap == null
            ? null
            : () {
                touchFeedback();
                onTap();
              },
        icon: icon,
        label: Text(text),
        style: TextButton.styleFrom(
          foregroundColor: blue,
          backgroundColor: onTap == null ? null : palette.tint,
          side: BorderSide(
            color: onTap == null ? line : blue.withValues(alpha: .25),
          ),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 13),
          textStyle: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  /// A small calendar leaf with today's number.
  Widget todayLeaf() {
    final color = calendarWeek == mondayOf(DateTime.now()) ? muted : blue;
    return Container(
      width: 20,
      height: 21,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border(
          top: BorderSide(color: color, width: 5),
          left: BorderSide(color: color, width: 1.5),
          right: BorderSide(color: color, width: 1.5),
          bottom: BorderSide(color: color, width: 1.5),
        ),
      ),
      child: FittedBox(
        child: Text(
          '${DateTime.now().day}',
          style: TextStyle(color: color, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  /// Card of a class, with the way to its notes.
  Future<void> classInfo(Slot slot) async {
    final name = slot['name'] as String;
    final now = DateTime.now();
    final start = slot['start'] as int, end = slot['end'] as int;
    final next = nextSession(slot, now);
    final minute = now.hour * 60 + now.minute;
    final today = next != null && dateKey(next) == dateKey(now);
    final running = today && minute >= start;
    final photos = items
        .where((p) => p['state'] == 2 && subject(p) == name)
        .length;
    final colors = subjectColors(name);
    // Every class shows the same fields, so the card never changes shape.
    Widget field(String caption, String? value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(caption, style: TextStyle(color: muted, fontSize: 12.5)),
        const SizedBox(height: 1),
        Text(
          value ?? 'Sin asignar',
          style: TextStyle(
            color: value == null ? muted : ink,
            fontSize: 16,
            height: 1.25,
            fontWeight: value == null ? FontWeight.w500 : FontWeight.w700,
          ),
        ),
      ],
    );
    Widget pair(Widget left, Widget right) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: 12),
        Expanded(child: right),
      ],
    );
    Widget detail(String caption, String key) =>
        field(caption, slot[key] as String?);
    final notes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The name owns the whole width: real subjects are long.
              Container(
                color: colors[1],
                padding: const EdgeInsets.fromLTRB(20, 6, 6, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            days[(slot['day'] as int) - 1],
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cerrar',
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: Text(
                        name,
                        style: TextStyle(
                          color: Colors.white,
                          fontFamily: 'SpaceGrotesk',
                          fontSize: name.length > 32 ? 19 : 23,
                          height: 1.18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              field('Empieza', hour(start)),
                              const SizedBox(height: 9),
                              field('Termina', hour(end)),
                              const SizedBox(height: 9),
                              field(
                                running ? 'En curso' : 'Próxima clase',
                                next == null
                                    ? 'Terminó el periodo'
                                    : running
                                    ? 'Faltan ${durationLabel(end - minute)}'
                                    : today
                                    ? 'Hoy, en ${durationLabel(start - minute)}'
                                    : '${days[next.weekday - 1].substring(0, 3)} ${next.day} ${months[next.month - 1].substring(0, 3)}',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 104,
                          child: Column(
                            children: [
                              NotebookCover(
                                name,
                                colorIndex: names.indexOf(name),
                                style: styles[name],
                              ),
                              const SizedBox(height: 6),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: classChip(
                                  name,
                                  durationLabel(end - start),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (running) ...[
                      const SizedBox(height: 14),
                      LinearProgressIndicator(
                        value: (minute - start) / (end - start),
                        minHeight: 6,
                        color: colors[1],
                        backgroundColor: colors[0],
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ],
                    Divider(height: 30, color: line),
                    pair(
                      detail('Edificio', 'building'),
                      detail('Salón', 'room'),
                    ),
                    const SizedBox(height: 12),
                    detail('Clave', 'code'),
                    const SizedBox(height: 18),
                    tap(
                      photos == 0 ? 'Ver apuntes' : 'Ver apuntes ($photos)',
                      () => Navigator.pop(ctx, true),
                      icon: Icons.auto_stories_outlined,
                      primary: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (notes == true && mounted) open(name);
  }

  Widget calendarPage() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: title('Tu horario', 30),
              ),
            ),
            const SizedBox(width: 8),
            // While editing, "Listo" takes over at the bottom of the screen.
            if (editingSchedule)
              headerPill(
                const Icon(Icons.close_rounded, size: 19),
                'Cancelar',
                cancelEditing,
              )
            else
              headerPill(
                const Icon(Icons.edit_calendar_rounded, size: 18),
                'Editar',
                initialized
                    ? () => setState(() {
                        slotsBeforeEditing = slots;
                        editingSchedule = true;
                      })
                    : null,
              ),
          ],
        ),
        Row(
          children: [
            action(
              Icons.chevron_left,
              'Semana anterior',
              () => setState(
                () => calendarWeek = DateTime(
                  calendarWeek.year,
                  calendarWeek.month,
                  calendarWeek.day - 7,
                ),
              ),
            ),
            Expanded(
              child: TextButton(
                key: const ValueKey('choose-week'),
                onPressed: chooseWeek,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                ),
                child: Text(
                  weekCaption,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            action(
              Icons.chevron_right,
              'Semana siguiente',
              () => setState(
                () => calendarWeek = DateTime(
                  calendarWeek.year,
                  calendarWeek.month,
                  calendarWeek.day + 7,
                ),
              ),
            ),
            headerPill(
              todayLeaf(),
              'Hoy',
              calendarWeek == mondayOf(DateTime.now())
                  ? null
                  : () =>
                        setState(() => calendarWeek = mondayOf(DateTime.now())),
            ),
          ],
        ),
        if (editingSchedule)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.drag_indicator_rounded, color: muted, size: 18),
                  const SizedBox(width: 4),
                  Flexible(child: note('Arrastra o toca')),
                ],
              ),
              TextButton.icon(
                onPressed: slots.isEmpty || movingClass || importingSchedule
                    ? null
                    : deleteScheduleClasses,
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
                label: const Text('Borrar clases'),
                style: TextButton.styleFrom(
                  foregroundColor: palette.danger,
                  backgroundColor: slots.isEmpty ? null : palette.dangerTint,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
              ),
            ],
          )
        else ...[
          note(weeklyScheduleSummary(visibleWeekSlots)),
          const SizedBox(height: 9),
        ],
        Expanded(
          child: WeekCalendar(
            key: ValueKey(dateKey(calendarWeek)),
            weekStart: calendarWeek,
            slots: visibleWeekSlots,
            names: names,
            styles: styles,
            editing: editingSchedule,
            onOpen: editingSchedule ? schedule : classInfo,
            onAdd: (day, minute) {
              if (initialized && !movingClass) schedule(null, day, minute);
            },
            onMove: moveClass,
          ),
        ),
      ],
    ),
  );
}
