part of 'album_screen.dart';

/// Importing a timetable from a PDF.
mixin _ScheduleImport on _AlbumScreenBase {
  /// Reads a timetable PDF, shows what it found and saves what is accepted.
  Future<void> importTecSchedule() async {
    if (importingSchedule) return;
    setState(() => importingSchedule = true);
    try {
      final picked = await platformChannel.invokeMapMethod<String, dynamic>(
        'pickSchedule',
      );
      if (picked == null || !mounted) return;
      final draft = parseTecSchedule(picked['text'] as String);
      final replaceChoices = <String>{};
      final confirmed = await showSheet<bool>((update) {
        final plan = planScheduleImport(
          draft,
          subjectNames,
          slots,
          replaceConflicts: replaceChoices,
        );
        final remainingConflicts = plan.conflicts
            .where((s) => !replaceChoices.contains(slotKey(s)))
            .length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TitleText('Revisar horario', 26),
            const SizedBox(height: 8),
            BodyText(
              '${countLabel(draft.names.length, 'materia', 'materias')} · ${draft.slots.length} sesiones detectadas',
            ),
            BodyText(
              '${plan.accepted.length} para agregar · $remainingConflicts conflictos conservados',
            ),
            if (picked['ocr'] == true)
              BodyText(
                'El PDF se leyó desde una imagen. Comprueba los días y las horas.',
              ),
            const SizedBox(height: 12),
            if (plan.conflicts.isNotEmpty) ...[
              Text(
                'Conflictos',
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 19,
                ),
              ),
              BodyText(
                'Conserva la clase anterior o usa la nueva solo durante sus fechas. Las fotos y materias quedan intactas.',
              ),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => update(replaceChoices.clear),
                      child: const Text('Conservar todas'),
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: () => update(
                        () =>
                            replaceChoices.addAll(plan.conflicts.map(slotKey)),
                      ),
                      child: const Text('Usar nuevas'),
                    ),
                  ),
                ],
              ),
              for (final slot in plan.conflicts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nueva: ${slot['name']}',
                          style: TextStyle(
                            color: textColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        BodyText(
                          '${weekdayNames[(slot['day'] as int) - 1]} · ${formatTime(slot['start'])}–${formatTime(slot['end'])}\n${slot['fromDate']} a ${slot['toDate']}',
                        ),
                        const SizedBox(height: 8),
                        for (final previous
                            in plan.conflictingClasses[slotKey(slot)] ??
                                <Slot>[])
                          BodyText(
                            'Anterior: ${previous['name']} · ${formatTime(previous['start'])}–${formatTime(previous['end'])}',
                          ),
                        const SizedBox(height: 10),
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('Anterior'),
                            ),
                            ButtonSegment(value: true, label: Text('Nueva')),
                          ],
                          selected: {replaceChoices.contains(slotKey(slot))},
                          onSelectionChanged: (selection) => update(() {
                            if (selection.first) {
                              replaceChoices.add(slotKey(slot));
                            } else {
                              replaceChoices.remove(slotKey(slot));
                            }
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            for (final name in draft.names) ...[
              Text(
                name,
                style: TextStyle(color: textColor, fontWeight: FontWeight.w800),
              ),
              if (draft.unscheduled.contains(name))
                BodyText(
                  draft.slots.any((s) => s['name'] == name)
                      ? 'Algunas sesiones no tienen horario confirmado; no se agregarán.'
                      : 'Sin horario confirmado en el PDF. Solo se crea la materia.',
                ),
              for (final slot in draft.slots.where((s) => s['name'] == name))
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: BodyText(
                    [
                      '${weekdayNames[(slot['day'] as int) - 1]} · ${formatTime(slot['start'])}–${formatTime(slot['end'])}',
                      ?placeLabel(slot),
                      '${slot['fromDate']} a ${slot['toDate']}',
                    ].join('\n'),
                  ),
                ),
              const SizedBox(height: 12),
            ],
            if (plan.duplicates > 0)
              BodyText(
                '${plan.duplicates} bloques ya existentes; no se duplicarán, solo se completan salón y clave si les faltan.',
              ),
            const SizedBox(height: 16),
            AppButton(
              'Importar horario',
              () => Navigator.pop(context, true),
              primary: true,
            ),
            const SizedBox(height: 8),
            AppButton('Cancelar', () => Navigator.pop(context, false)),
          ],
        );
      });
      if (confirmed != true || !mounted) return;
      final plan = planScheduleImport(
        draft,
        subjectNames,
        slots,
        replaceConflicts: replaceChoices,
      );
      final updated = plan.resultingSlots;
      // A finished subject that is back in the timetable leaves its folder.
      final updatedFolders = {
        ...folders,
      }..removeWhere((key, _) => draft.names.contains(key) && !hasClasses(key));
      try {
        await platformChannel.invokeMethod(
          'save',
          settingsJson(plan.names, updated, coverStyles, updatedFolders),
        );
      } catch (_) {
        if (mounted) {
          showMessage(
            'No se pudo guardar el horario. Inténtalo de nuevo.',
            kind: NoticeKind.error,
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        subjectNames = plan.names;
        folders = updatedFolders;
        slots = updated;
        if (plan.accepted.isNotEmpty) {
          final starts =
              plan.accepted.map((s) => s['fromDate'] as String).toList()
                ..sort();
          calendarWeek = mondayOf(DateTime.parse(starts.first));
        }
      });
      unawaited(sync());
      touchFeedback(confirm: true);
      showMessage('Horario importado · ${plan.accepted.length} bloques nuevos');
    } catch (_) {
      if (!mounted) return;
      showMessage(
        'No se reconoció el horario. Elige el PDF de IRIS o MiTec.',
        kind: NoticeKind.error,
      );
    } finally {
      if (mounted) setState(() => importingSchedule = false);
    }
  }
}
