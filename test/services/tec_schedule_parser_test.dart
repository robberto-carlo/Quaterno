import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/models/class_slot.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';
import 'package:margen/services/schedule_import_plan.dart';
import 'package:margen/services/tec_schedule_parser.dart';

void main() {
  const noTime = '''
Mi horario
Unidades de formación: 1
Unidades de Formación Complementarias
Unidad de formación: WA1090
Servicio comunitario
Docente   Sub-períodos 1-3 | 101 | CRN 999
Presencial
Sin horario asignado
-
MTY | Edificio Indefinido | Servicio Social
''';
  const iris = '''
Mi horario
Unidad de formación: C1000
Materia A
Docente Sub-período 1 | 101 | CRN 1
Lun, Jue 10:05 - 11:25 Presencial
10.08.2026 - 13.09.2026
MTY | Aulas II | 100
Unidad de formación: C1001
Materia B
Docente Sub-período 2 | 201 | CRN 2
Lun, Jue 10:05 - 11:25
21.09.2026 - 25.10.2026
MTY | Aulas II | 101
''';
  test('IRIS without assigned hours creates only subject', () {
    final data = parseTecSchedule(noTime);
    expect(data.names, ['Servicio comunitario']);
    expect(data.slots, isEmpty);
    expect(data.unscheduled, data.names);
  });
  test('IRIS separates term ranges for the same times', () {
    final data = parseTecSchedule(iris);
    expect(data.names, ['Materia A', 'Materia B']);
    expect(data.slots.length, 4);
    expect(data.slots.map((s) => s['day']), [1, 4, 1, 4]);
    expect(subjectAt(DateTime(2026, 8, 10, 10, 30), data.slots), 'Materia A');
    expect(subjectAt(DateTime(2026, 9, 21, 10, 30), data.slots), 'Materia B');
    expect(subjectAt(DateTime(2026, 9, 14, 10, 30), data.slots), '');
    expect(slotsForWeek(data.slots, DateTime(2026, 9, 21)).length, 2);
    expect(slotsOverlap(data.slots[0], data.slots[2]), false);
  });
  test('MiTec detail uses individual day abbreviations, not a range', () {
    final data = parseTecSchedule('''
Horarios
10-08-2026 al 13-09-2026
TC1000.123 Fundamentos
CRN 100
Profesor Titular: Docente
Lu-Ju
10:05 a 11:25 hrs
Aulas II
Salón 101
''');
    expect(data.names, ['Fundamentos']);
    expect(data.slots.map((s) => s['day']), [1, 4]);
    expect(data.slots.first['fromDate'], '2026-08-10');
    expect(data.slots.first['building'], 'Aulas II');
    expect(data.slots.first['room'], '101');
    expect(data.slots.first['code'], 'TC1000');
    expect(data.slots.first['crn'], '100');
  });
  test('place, code and CRN are read as printed and never guessed', () {
    Map details(Slot s) => {for (final key in classDetailKeys) key: ?s[key]};
    final slots = parseTecSchedule(iris).slots;
    expect(details(slots.first), {
      'code': 'C1000',
      'crn': '1',
      'building': 'Aulas II',
      'room': '100',
    });
    expect(slots.last['room'], '101');
    Map one(String tail) => details(
      parseTecSchedule(
        'Mi horario\nUnidad de formación: C1\nMateria\nLun 09:00 - 10:00\n'
        '10.08.2026 - 04.12.2026 Presencial\n$tail',
      ).slots.single,
    );
    expect(one('Aulas II 115-J\nHorario 1 de 2'), {
      'code': 'C1',
      'building': 'Aulas II',
      'room': '115-J',
    });
    expect(one('MTY | Salón de prueba'), {
      'code': 'C1',
      'building': 'Salón de prueba',
    });
    expect(one('MTY | Por confirmar\nCRN por confirmar'), {'code': 'C1'});
    // Each period keeps its own room.
    final moved = parseTecSchedule(
      'Mi horario\nUnidad de formación: C1\nMateria\n'
      'Lun 09:00 - 10:00\n10.08.2026 - 13.09.2026\nMTY | Aulas I | 1\n'
      'Lun 09:00 - 10:00\n21.09.2026 - 25.10.2026\nMTY | Aulas II | 2',
    ).slots;
    expect(moved.map((s) => s['room']), ['1', '2']);
  });
  test('importing again completes saved classes without replacing edits', () {
    final draft = parseTecSchedule(iris);
    final saved = [
      {
        for (final e in draft.slots.first.entries)
          if (!classDetailKeys.contains(e.key)) e.key: e.value,
        'room': 'Mi salón',
      },
    ];
    final plan = planScheduleImport(draft, ['Materia A'], saved);
    expect(plan.duplicates, 1);
    expect(plan.resultingSlots.first['room'], 'Mi salón');
    expect(plan.resultingSlots.first['building'], 'Aulas II');
    expect(plan.resultingSlots.first['code'], 'C1000');
  });
  test('multiple IRIS day/time rows share one documented period', () {
    final original = iris.replaceFirst(
      'Lun, Jue 10:05 - 11:25 Presencial',
      'Lun, Jue 10:05 - 11:25 Presencial\nMar 09:00 - 10:00',
    );
    expect(parseTecSchedule(original).slots.length, 5);
  });
  test('dates and invalid times never produce a guessed block', () {
    final data = parseTecSchedule(
      iris.replaceFirst('10.08.2026 - 13.09.2026', '38.08.2026 - 13.09.2026'),
    );
    expect(data.unscheduled, ['Materia A']);
    expect(data.slots.length, 2);
    expect(() => parseTecSchedule('Otro archivo'), throwsFormatException);
  });
  test(
    'import preview preserves manual classes and skips duplicate or conflict',
    () {
      final draft = parseTecSchedule(iris);
      final existing = [
        draft.slots[0],
        {'name': 'Manual', 'day': 4, 'start': 605, 'end': 685},
      ];
      final plan = planScheduleImport(draft, ['Materia A', 'Manual'], existing);
      expect(plan.names, ['Materia A', 'Manual', 'Materia B']);
      expect(plan.duplicates, 1);
      expect(plan.conflicts.length, 2);
      expect(plan.accepted.length, 1);
      expect(existing.length, 2);
    },
  );
  test('a short date range cannot generate the wrong weekday', () {
    final slot = {
      'name': 'Clase',
      'day': 7,
      'start': 600,
      'end': 660,
      'fromDate': '2026-08-10',
      'toDate': '2026-08-12',
    };
    expect(slotOccursInRange(slot), false);
    expect(slotsForWeek([slot], DateTime(2026, 8, 10)), isEmpty);
  });
  testWidgets(
    'confirmed import saves dates, preserves subjects, and switches weeks',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? saved;
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        if (call.method == 'settings') return '{"names":["Manual"],"slots":[]}';
        if (call.method == 'pickSchedule') return {'text': iris, 'ocr': false};
        if (call.method == 'save') {
          saved = call.arguments as String;
          return null;
        }
        return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(platformChannel, null),
      );
      await tester.binding.setSurfaceSize(const Size(390, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: AlbumScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Horario'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Agregar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Importar horario del Tec'));
      await tester.pumpAndSettle();
      expect(find.text('Revisar horario'), findsOneWidget);
      expect(saved, isNull);
      await tester.ensureVisible(find.text('Importar horario'));
      await tester.tap(find.text('Importar horario'));
      await tester.pumpAndSettle();
      final settings = jsonDecode(saved!);
      expect(settings['names'], ['Manual', 'Materia A', 'Materia B']);
      expect(settings['slots'].length, 4);
      expect(settings['slots'][0]['fromDate'], '2026-08-10');
      expect(settings['slots'][0]['toDate'], '2026-09-13');
      expect(find.byTooltip('Semana siguiente'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('choose-week')),
          matching: find.textContaining('ago 2026'),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('day-number-0'))).data,
        '10',
      );
      await tester.tap(find.byTooltip('Semana siguiente'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('day-number-0'))).data,
        '17',
      );
      await tester.tap(find.byKey(const ValueKey('choose-week')));
      await tester.pumpAndSettle();
      expect(find.text('Elegir semana'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
    },
  );
  testWidgets('a save failure does not change the imported schedule', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') {
        return '{"names":["Manual"],"slots":[]}';
      }
      if (call.method == 'pickSchedule') return {'text': iris, 'ocr': false};
      if (call.method == 'save') throw PlatformException(code: 'storage');
      return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(390, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AlbumScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Agregar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Importar horario del Tec'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Importar horario'));
    await tester.tap(find.text('Importar horario'));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo guardar el horario. Inténtalo de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('0 materias · 0 sesiones semanales'), findsOneWidget);
    await tester.tap(find.byTooltip('Materias'));
    await tester.pumpAndSettle();
    expect(find.text('Manual'), findsOneWidget);
    expect(find.text('Materia A'), findsNothing);
  });

  test('IRIS public example pattern: different daily times and subperiods', () {
    final data = parseTecSchedule('''
Mi horario
Unidad de formación: X1000
Materia 1
Docente Sub-período 2 | 202 | CRN 100
Mar, Vie 17:00 - 19:00 Presencial
22.09.2026 - 23.10.2026
MTY | Edificio | 506
Unidad de formación: X1001
Materia 2
Docente Sub-período 3 | 301 | CRN 101
Presencial
Lun, Jue 13:00 - 15:00
Mar, Mié, Vie 11:00 - 15:00
02.11.2026 - 04.12.2026
MTY | Edificio | 807
''');
    expect(data.slots.length, 7);
    expect(
      data.slots.where((s) => s['name'] == 'Materia 2').map((s) => s['day']),
      [1, 4, 2, 3, 5],
    );
    expect(subjectAt(DateTime(2026, 11, 4, 12), data.slots), 'Materia 2');
    expect(subjectAt(DateTime(2026, 10, 2, 18), data.slots), 'Materia 1');
    expect(subjectAt(DateTime(2026, 12, 7, 14), data.slots), '');
  });
  test(
    'replacing an existing recurring class keeps dates outside imported period',
    () {
      final original = {'name': 'Manual', 'day': 1, 'start': 605, 'end': 685};
      final incoming = parseTecSchedule('''
Mi horario
Unidad de formación: X1000
Materia A
Lun 10:05 - 11:25
10.08.2026 - 13.09.2026
''');
      final draft = planScheduleImport(incoming, ['Manual'], [original]);
      expect(draft.accepted, isEmpty);
      expect(draft.resultingSlots, [original]);
      final key = slotKey(draft.conflicts.single);
      final replaced = planScheduleImport(
        incoming,
        ['Manual'],
        [original],
        replaceConflicts: {key},
      );
      expect(replaced.accepted.length, 1);
      expect(replaced.resultingSlots.length, 3);
      expect(
        subjectAt(DateTime(2026, 8, 3, 10, 30), replaced.resultingSlots),
        'Manual',
      );
      expect(
        subjectAt(DateTime(2026, 8, 10, 10, 30), replaced.resultingSlots),
        'Materia A',
      );
      expect(
        subjectAt(DateTime(2026, 9, 14, 10, 30), replaced.resultingSlots),
        'Manual',
      );
      final again = planScheduleImport(
        incoming,
        replaced.names,
        replaced.resultingSlots,
      );
      expect(again.duplicates, 1);
      expect(again.resultingSlots.length, 3);
    },
  );
  test('replacement of a dated class only removes overlapping occurrences', () {
    final previous = {
      'name': 'Anterior',
      'day': 1,
      'start': 600,
      'end': 660,
      'fromDate': '2026-08-10',
      'toDate': '2026-10-05',
    };
    final next = {
      'name': 'Nueva',
      'day': 1,
      'start': 600,
      'end': 660,
      'fromDate': '2026-09-07',
      'toDate': '2026-09-21',
    };
    final plan = planScheduleImport(
      TecSchedule(['Nueva'], [next], []),
      ['Anterior'],
      [previous],
      replaceConflicts: {slotKey(next)},
    );
    expect(
      subjectAt(DateTime(2026, 8, 31, 10, 15), plan.resultingSlots),
      'Anterior',
    );
    expect(
      subjectAt(DateTime(2026, 9, 14, 10, 15), plan.resultingSlots),
      'Nueva',
    );
    expect(
      subjectAt(DateTime(2026, 9, 28, 10, 15), plan.resultingSlots),
      'Anterior',
    );
    expect(subjectAt(DateTime(2026, 10, 12, 10, 15), plan.resultingSlots), '');
  });
  testWidgets('conflict choice changes preview only until confirmed', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? saved;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') {
        return '{"names":["Manual"],"slots":[{"name":"Manual","day":1,"start":605,"end":685}]}';
      }
      if (call.method == 'pickSchedule') {
        return {
          'text':
              'Mi horario\nUnidad de formación: X1000\nMateria A\nLun 10:05 - 11:25\n10.08.2026 - 13.09.2026',
          'ocr': false,
        };
      }
      if (call.method == 'save') {
        saved = call.arguments as String;
        return null;
      }
      return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(390, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AlbumScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Agregar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Importar horario del Tec'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Anterior: Manual'), findsOneWidget);
    expect(find.textContaining('0 para agregar'), findsOneWidget);
    await tester.ensureVisible(find.text('Nueva'));
    await tester.tap(find.text('Nueva'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 para agregar'), findsOneWidget);
    expect(saved, isNull);
    await tester.ensureVisible(find.text('Importar horario'));
    await tester.tap(find.text('Importar horario'));
    await tester.pumpAndSettle();
    final decoded = jsonDecode(saved!);
    final List<Slot> imported = List<Slot>.from(decoded['slots']);
    expect(subjectAt(DateTime(2026, 8, 3, 10, 30), imported), 'Manual');
    expect(subjectAt(DateTime(2026, 8, 10, 10, 30), imported), 'Materia A');
    expect(subjectAt(DateTime(2026, 9, 14, 10, 30), imported), 'Manual');
  });
}
