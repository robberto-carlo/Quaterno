part of 'album_screen.dart';

/// Form to add or edit a class.
mixin _ClassForm on _Subjects {
  /// Picks the subject of a class, or creates one.
  Future<String?> chooseClassSubject(String? current) async {
    final value = await showSheet<String>(
      (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader('Elegir materia', size: 26),
          const SizedBox(height: 10),
          for (final n in activeSubjects) ...[
            Material(
              color: n == current ? palette.tint : palette.background,
              borderRadius: BorderRadius.circular(13),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: subjectColors(n)[0],
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.auto_stories_outlined,
                    color: subjectColors(n)[1],
                    size: 18,
                  ),
                ),
                title: Text(
                  n,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                trailing: n == current
                    ? Icon(Icons.check_rounded, color: accentColor)
                    : Icon(Icons.chevron_right_rounded, color: secondaryColor),
                onTap: () => Navigator.pop(context, n),
              ),
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 6),
          AppButton(
            'Nueva materia',
            () => Navigator.pop(context, newSubjectChoice),
            icon: Icons.add_rounded,
            primary: true,
          ),
        ],
      ),
    );
    if (!mounted || value == null) return null;
    return value == newSubjectChoice ? await editSubject() : value;
  }

  /// Form to add a class, or edit [old].
  @override
  Future<void> editClass([Slot? old, int? day, int? minute]) async {
    if (movingClass || !mounted) return;
    String? name = old?['name'] ?? activeSubjects.firstOrNull;
    // One session is saved per chosen day.
    List<int> weekdays = [old?['day'] ?? day ?? DateTime.now().weekday];
    String from = formatTime(old?['start'] ?? minute ?? 480);
    String to = formatTime(
      old?['end'] ?? ((minute ?? 480) + 60).clamp(0, 1440).toInt(),
    );
    String? fromDate = old?['fromDate'] as String?;
    String? toDate = old?['toDate'] as String?;
    final details = {
      for (final key in classDetailKeys) key: old?[key] as String? ?? '',
    };
    Slot candidate(int start, int end, [int? on]) => {
      ...({...?old}
        ..remove('fromDate')
        ..remove('toDate')
        ..removeWhere((key, _) => classDetailKeys.contains(key))),
      for (final MapEntry(:key, :value) in details.entries)
        if (value.trim().isNotEmpty) key: value.trim(),
      'day': on ?? weekdays.first,
      'name': name,
      'start': start,
      'end': end,
      'fromDate': ?fromDate,
      'toDate': ?toDate,
    };
    bool getBadDates() =>
        fromDate != null && toDate != null && fromDate!.compareTo(toDate!) > 0;
    final result = await showSheet<int>(
      (update) => Builder(
        builder: (formContext) {
          final start = parseClassTime(from);
          final end = parseClassTime(to, allowEndOfDay: true);
          final clash =
              start != null &&
              end != null &&
              weekdays.any((d) {
                final session = candidate(start, end, d);
                return slots.any(
                  (s) => !identical(s, old) && slotsOverlap(s, session),
                );
              });
          final outsidePeriod = weekdays.any(
            (d) => !slotOccursInRange(candidate(start ?? 0, end ?? 1, d)),
          );
          final error = start == null || end == null
              ? 'Escribe una hora válida, por ejemplo 08:30.'
              : end <= start
              ? 'La clase debe terminar después de empezar.'
              : getBadDates()
              ? 'La fecha de fin debe ser igual o posterior al inicio.'
              : outsidePeriod
              ? weekdays.length == 1
                    ? 'Ese día no está dentro de las fechas de esta clase.'
                    : 'Uno de los días no está dentro de las fechas de esta clase.'
              : null;
          final valid = name != null && error == null;
          Widget scheduleRow(
            IconData icon,
            String label,
            String value,
            VoidCallback action, {
            Key? key,
          }) => ListTile(
            key: key,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            leading: Icon(icon, color: accentColor, size: 21),
            title: Text(
              label,
              style: TextStyle(color: secondaryColor, fontSize: 13),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: secondaryColor,
                  size: 19,
                ),
              ],
            ),
            onTap: action,
          );
          Future<void> pickTime(bool isStart) async {
            final selected = await showSheet<int>(
              (_) => ScheduleTimePicker(
                label: isStart ? 'Hora de inicio' : 'Hora de fin',
                initial: (isStart ? start : end) ?? (isStart ? 480 : 540),
                allowEndOfDay: !isStart,
              ),
            );
            if (selected != null && formContext.mounted) {
              update(() {
                if (isStart) {
                  from = formatTime(selected);
                } else {
                  to = formatTime(selected);
                }
              });
            }
          }

          Future<void> pickValidity(bool isStart) async {
            final initial = (isStart ? fromDate : toDate);
            final suggested = initial == null
                ? DateTime(
                    calendarWeek.year,
                    calendarWeek.month,
                    calendarWeek.day + weekdays.first - 1,
                  )
                : DateTime.parse(initial);
            final selected = await showDatePicker(
              context: formContext,
              initialDate: suggested,
              firstDate: DateTime(1900),
              lastDate: DateTime(2200, 12, 31),
              helpText: isStart ? 'Fecha de inicio' : 'Fecha de fin',
              cancelText: 'Cancelar',
              confirmText: 'Elegir fecha',
            );
            if (selected != null && formContext.mounted) {
              update(() {
                if (isStart) {
                  fromDate = dateKey(selected);
                } else {
                  toDate = dateKey(selected);
                }
              });
            }
          }

          String formatValidity(String? date) {
            if (date == null) return 'Sin límite';
            final value = DateTime.parse(date);
            return '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
          }

          final validityLabel = fromDate == null && toDate == null
              ? 'Siempre'
              : '${formatValidity(fromDate)} – ${formatValidity(toDate)}';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(
                old == null ? 'Nueva clase' : 'Editar clase',
                size: 27,
              ),
              const SizedBox(height: 12),
              Text(
                'Materia',
                style: TextStyle(color: textColor, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Material(
                color: palette.background,
                borderRadius: BorderRadius.circular(14),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: borderColor),
                  ),
                  dense: true,
                  leading: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: name == null
                          ? palette.tint
                          : subjectColors(name!)[0],
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.auto_stories_outlined,
                      size: 20,
                      color: name == null
                          ? accentColor
                          : subjectColors(name!)[1],
                    ),
                  ),
                  title: Text(
                    name ?? 'Elegir o crear materia',
                    style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  trailing: Icon(
                    Icons.expand_more_rounded,
                    color: secondaryColor,
                  ),
                  onTap: () async {
                    FocusScope.of(formContext).unfocus();
                    final selected = await chooseClassSubject(name);
                    if (selected != null && formContext.mounted) {
                      update(() => name = selected);
                    }
                  },
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Se repite cada semana',
                style: TextStyle(
                  color: secondaryColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 7),
              Material(
                color: palette.background,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    scheduleRow(
                      Icons.calendar_month_outlined,
                      weekdays.length == 1 ? 'Día' : 'Días',
                      switch (weekdays.length) {
                        1 => weekdayNames[weekdays.first - 1],
                        2 || 3 =>
                          weekdays
                              .map((d) => weekdayNames[d - 1].substring(0, 3))
                              .join(', '),
                        final count => '$count días',
                      },
                      () async {
                        final selected = await showSheet<List<int>>(
                          (_) => ScheduleDayPicker(
                            initial: weekdays,
                            slots: visibleWeekSlots
                                .where((s) => !identical(s, old))
                                .toList(),
                            names: subjectNames,
                            styles: coverStyles,
                          ),
                        );
                        if (selected != null && formContext.mounted) {
                          update(() => weekdays = selected);
                        }
                      },
                      key: const ValueKey('class-day'),
                    ),
                    Divider(height: 1, indent: 48, color: borderColor),
                    scheduleRow(
                      Icons.schedule_rounded,
                      'Desde',
                      from,
                      () => pickTime(true),
                      key: const ValueKey('class-start'),
                    ),
                    Divider(height: 1, indent: 48, color: borderColor),
                    scheduleRow(
                      Icons.schedule_rounded,
                      'Hasta',
                      to,
                      () => pickTime(false),
                      key: const ValueKey('class-end'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: palette.background,
                borderRadius: BorderRadius.circular(16),
                child: ExpansionTile(
                  key: const ValueKey('class-validity'),
                  leading: Icon(Icons.date_range_outlined, color: accentColor),
                  title: Text(
                    'Vigencia',
                    style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: BodyText(validityLabel),
                  children: [
                    scheduleRow(
                      Icons.calendar_today_outlined,
                      'Fecha de inicio',
                      formatValidity(fromDate),
                      () => pickValidity(true),
                      key: const ValueKey('class-from-date'),
                    ),
                    Divider(height: 1, indent: 48, color: borderColor),
                    scheduleRow(
                      Icons.event_available_outlined,
                      'Fecha de fin',
                      formatValidity(toDate),
                      () => pickValidity(false),
                      key: const ValueKey('class-to-date'),
                    ),
                    if (fromDate != null || toDate != null)
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          if (fromDate != null)
                            TextButton(
                              onPressed: () => update(() => fromDate = null),
                              child: const Text('Quitar inicio'),
                            ),
                          if (toDate != null)
                            TextButton(
                              onPressed: () => update(() => toDate = null),
                              child: const Text('Quitar fin'),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: palette.background,
                borderRadius: BorderRadius.circular(16),
                child: ExpansionTile(
                  key: const ValueKey('class-details'),
                  leading: Icon(Icons.place_outlined, color: accentColor),
                  title: Text(
                    'Lugar y clave',
                    style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: BodyText(
                    placeLabel(candidate(0, 1)) ??
                        (details['code']!.trim().isEmpty
                            ? 'Opcional'
                            : details['code']!.trim()),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    for (final (key, label) in const [
                      ('building', 'Edificio'),
                      ('room', 'Salón'),
                      ('code', 'Clave de la materia'),
                      ('crn', 'CRN'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: TextFormField(
                          key: ValueKey('class-$key'),
                          initialValue: details[key],
                          maxLength: 40,
                          decoration: InputDecoration(
                            labelText: label,
                            counterText: '',
                            fillColor: palette.surface,
                          ),
                          onChanged: (value) =>
                              update(() => details[key] = value),
                        ),
                      ),
                  ],
                ),
              ),
              if (start != null && end != null && end > start) ...[
                const SizedBox(height: 10),
                Text(
                  '${end - start} min de clase',
                  style: TextStyle(color: secondaryColor, fontSize: 12),
                ),
              ],
              if (error == null && clash) ...[
                const SizedBox(height: 9),
                BodyText(
                  'Se empalma con otra clase. Las fotos de esa hora quedarán en Sin materia.',
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 9),
                Text(
                  error,
                  style: TextStyle(
                    color: palette.danger,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              AppButton(
                'Guardar clase',
                valid ? () => Navigator.pop(context, 1) : null,
                primary: true,
              ),
              if (old != null) ...[
                const SizedBox(height: 8),
                AppButton(
                  'Quitar del horario',
                  () => Navigator.pop(context, 0),
                  icon: Icons.delete_outline_rounded,
                  danger: true,
                ),
              ],
            ],
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    final updated = slots.where((s) => !identical(s, old)).toList();
    if (result == 1) {
      final start = parseClassTime(from);
      final end = parseClassTime(to, allowEndOfDay: true);
      if (name == null ||
          !subjectNames.contains(name) ||
          start == null ||
          end == null ||
          end <= start ||
          getBadDates()) {
        return;
      }
      final sessions = [for (final d in weekdays) candidate(start, end, d)];
      if (!sessions.every(slotOccursInRange)) {
        return;
      }
      updated.addAll(sessions);
    }
    updated.sort((a, b) => (a['start'] as int).compareTo(b['start'] as int));
    try {
      await platformChannel.invokeMethod(
        'save',
        settingsJson(subjectNames, updated),
      );
      if (mounted) {
        setState(() => slots = updated);
        unawaited(sync());
      }
    } catch (_) {
      if (mounted) {
        showMessage(
          'No se pudo guardar el horario. Inténtalo de nuevo.',
          kind: NoticeKind.error,
        );
      }
    }
  }
}
