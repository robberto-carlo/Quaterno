import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/agenda.dart';
import 'package:margen/design.dart';
import 'package:margen/main.dart';
import 'package:margen/week_calendar.dart';

void main() {
  test(
    'weekly summary counts unique scheduled subjects, not every meeting',
    () {
      expect(weeklyScheduleSummary([]), '0 materias · 0 sesiones semanales');
      expect(
        weeklyScheduleSummary([
          {'name': 'Física'},
        ]),
        '1 materia · 1 sesión semanal',
      );
      expect(
        weeklyScheduleSummary([
          {'name': 'Mate'},
          {'name': 'Mate'},
          {'name': 'Mate'},
          {'name': 'Física'},
        ]),
        '2 materias · 4 sesiones semanales',
      );
    },
  );

  test(
    'moving preserves duration, allows adjacent classes, rejects overlaps and midnight crossing',
    () {
      final a = <String, dynamic>{
        'day': 1,
        'name': 'Física',
        'start': 480,
        'end': 570,
      };
      final b = <String, dynamic>{
        'day': 2,
        'name': 'Cálculo',
        'start': 540,
        'end': 630,
      };
      final before = [a, b];
      expect(movedSlot(a, 7, 1350, before), {
        'day': 7,
        'name': 'Física',
        'start': 1350,
        'end': 1440,
      });
      expect(movedSlot(a, 7, 1365, before), isNull);
      expect(movedSlot(a, 0, 480, before), isNull);
      expect(movedSlot(a, 2, 480, before), isNull);
      expect(movedSlot(a, 2, 450, before)?['end'], 540);
      expect(movedSlot(a, 1, 0, before)?['start'], 0);
      expect(a['start'], 480);
    },
  );

  testWidgets('calendar has all days, whole day, manual add and guarded drag', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final a = <String, dynamic>{
      'day': 1,
      'name': 'Física',
      'start': 480,
      'end': 540,
    };
    final b = <String, dynamic>{
      'day': 2,
      'name': 'Cálculo',
      'start': 540,
      'end': 600,
    };
    final writes = <Map>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'settings':
          return jsonEncode({
            'names': ['Física', 'Cálculo'],
            'slots': [a, b],
          });
        case 'save':
          writes.add(jsonDecode(call.arguments as String));
          return null;
        default:
          return {'access': 2, 'errors': 0, 'remaining': 0, 'items': []};
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.binding.setSurfaceSize(const Size(550, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: margenTheme(), home: const Album()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    expect(find.byType(WeekCalendar), findsOneWidget);
    expect(find.text('Lun'), findsOneWidget);
    expect(find.text('Dom'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('24:00'), findsOneWidget);
    expect(find.byType(Draggable<Slot>), findsNothing);
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(find.text('Importar horario del Tec'), findsOneWidget);
    await tester.tap(find.text('Crear clase manual'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva clase'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(find.byType(Draggable<Slot>), findsNWidgets(2));
    final first = find.byKey(const ValueKey('slot-1-480-Física'));
    final dx =
        tester.getCenter(find.text('Mar')).dx -
        tester.getCenter(find.text('Lun')).dx;
    // Move Monday 08 to Tuesday 09: occupied; no persistence.
    await tester.drag(first, Offset(dx, 52));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    expect(find.byKey(const ValueKey('slot-1-480-Física')), findsOneWidget);
    await tester.drag(first, Offset(dx * 2, 52));
    await tester.pumpAndSettle();
    expect(writes.length, 1);
    final moved =
        (writes.single['slots'] as List).singleWhere(
              (s) => s['name'] == 'Física',
            )
            as Map;
    expect(moved['day'], 3);
    expect(moved['start'], 540);
    expect(moved['end'], 600);
    expect(find.byKey(const ValueKey('slot-3-540-Física')), findsOneWidget);
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.byType(Draggable<Slot>), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'narrow calendar scrolls into weekend while moving and reaches midnight',
    (tester) async {
      final slot = <String, dynamic>{
        'day': 1,
        'name': 'Física',
        'start': 480,
        'end': 540,
      };
      final moves = <(int, int)>[];
      await tester.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: margenTheme(dark: true),
          home: Scaffold(
            body: WeekCalendar(
              slots: [slot],
              names: ['Física'],
              editing: true,
              onOpen: (_) {},
              onAdd: (_, _) {},
              onMove: (_, day, start) => moves.add((day, start)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final initial = tester.getCenter(
        find.byKey(const ValueKey('slot-1-480-Física')),
      );
      final gesture = await tester.startGesture(initial);
      await gesture.moveTo(Offset(300, initial.dy));
      await tester.pump();
      await gesture.moveTo(Offset(349, initial.dy));
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(moves, [(7, 480)]);
      // The time ruler moves with the timeline, and can actually display both ends.
      await tester.dragFrom(const Offset(180, 350), const Offset(0, 900));
      await tester.pumpAndSettle();
      final top = tester.getCenter(find.text('00:00'));
      expect(top.dy, inInclusiveRange(38, 720));
      await tester.dragFrom(const Offset(180, 600), const Offset(0, -1500));
      await tester.pumpAndSettle();
      final bottom = tester.getCenter(find.text('24:00'));
      expect(bottom.dy, inInclusiveRange(38, 720));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('empty cell preselects day and hour; creating a class persists', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final writes = <Map>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'settings') {
        return jsonEncode({
          'names': ['Física'],
          'slots': [],
        });
      }
      if (call.method == 'save') {
        writes.add(jsonDecode(call.arguments as String));
        return null;
      }
      return {'access': 2, 'errors': 0, 'remaining': 0, 'items': []};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.binding.setSurfaceSize(const Size(550, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: margenTheme(), home: const Album()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    final x = tester.getCenter(find.text('Dom')).dx;
    final y = tester.getTopLeft(find.text('08:00')).dy + 19;
    await tester.tapAt(Offset(x, y));
    await tester.pumpAndSettle();
    expect(find.text('Nueva clase'), findsOneWidget);
    expect(find.text('Domingo'), findsWidgets);
    await tester.ensureVisible(find.text('Guardar clase'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar clase'));
    await tester.pumpAndSettle();
    expect(writes.length, 1);
    final slot = (writes.single['slots'] as List).single as Map;
    expect(slot['day'], 7);
    expect(slot['start'], 495);
    expect(slot['end'], 555);
    expect(find.byTooltip('Física, Domingo, 08:15 a 09:15'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test(
    'direct time entry validates HH:mm and compact input including 24:00',
    () {
      expect(parseClassTime('08:30'), 510);
      expect(parseClassTime('830'), 510);
      expect(parseClassTime('0830'), 510);
      expect(parseClassTime('0:00'), 0);
      expect(parseClassTime('24:00'), isNull);
      expect(parseClassTime('24:00', allowEndOfDay: true), 1440);
      expect(parseClassTime('24:01', allowEndOfDay: true), isNull);
      expect(parseClassTime('08:60'), isNull);
      expect(parseClassTime('8:'), isNull);
      expect(parseClassTime('99:00'), isNull);
    },
  );

  testWidgets(
    'class form creates a new subject and preserves day and typed time',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final writes = <Map>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'settings') {
          return jsonEncode({
            'names': ['Física'],
            'slots': [],
          });
        }
        if (call.method == 'save') {
          writes.add(jsonDecode(call.arguments as String));
          return null;
        }
        return {'access': 2, 'errors': 0, 'remaining': 0, 'items': []};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(theme: margenTheme(dark: true), home: const Album()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Horario'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crear clase manual'));
      await tester.pumpAndSettle();
      expect(find.text('Nueva clase'), findsOneWidget);
      Future<void> enterTime(String key, String value) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Escribir hora'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('picker-time-input')),
          value,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Elegir hora'));
        await tester.tap(find.text('Elegir hora'));
        await tester.pumpAndSettle();
      }

      await enterTime('class-start', '22:15');
      await enterTime('class-end', '24:00');
      await tester.tap(find.byKey(const ValueKey('class-day')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('class-day-6')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Elegir día'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Física'));
      await tester.tap(find.text('Física'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nueva materia'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('subject-name')),
        'Cálculo',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Crear materia'));
      await tester.tap(find.text('Crear materia'));
      await tester.pumpAndSettle();
      expect(find.text('Nueva clase'), findsOneWidget);
      expect(find.text('Cálculo'), findsOneWidget);
      expect(find.text('Domingo'), findsWidgets);
      expect(find.text('22:15'), findsWidgets);
      expect(find.text('24:00'), findsWidgets);
      expect(writes.length, 1);
      expect(writes.single['names'], ['Física', 'Cálculo']);
      expect(writes.single['slots'], isEmpty);
      await tester.ensureVisible(find.text('Guardar clase'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar clase'));
      await tester.pumpAndSettle();
      expect(writes.length, 2);
      final slot = (writes.last['slots'] as List).single as Map;
      expect(slot, {'day': 7, 'name': 'Cálculo', 'start': 1335, 'end': 1440});
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'bulk delete confirms, preserves subjects, and clears all periods',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final initial = [
        {
          'day': 1,
          'name': 'Mate',
          'start': 480,
          'end': 540,
          'fromDate': '2026-08-10',
          'toDate': '2026-09-11',
        },
        {
          'day': 2,
          'name': 'Mate',
          'start': 480,
          'end': 540,
          'fromDate': '2026-09-21',
          'toDate': '2026-12-04',
        },
        {'day': 3, 'name': 'Física', 'start': 480, 'end': 540},
      ];
      final writes = <Map>[];
      final scans = <Map>[];
      final tags = <Object?>[];
      var fail = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'settings') {
          return jsonEncode({
            'names': ['Mate', 'Física'],
            'slots': initial,
          });
        }
        if (call.method == 'save') {
          if (fail) throw StateError('write failed');
          writes.add(jsonDecode(call.arguments as String));
          return null;
        }
        if (call.method == 'tag') tags.add(call.arguments);
        if (call.method == 'scan') scans.add(Map.from(call.arguments as Map));
        return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(theme: margenTheme(), home: const Album()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Horario'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();

      Future<void> choose(String name) async {
        await tester.tap(find.text('Borrar clases'));
        await tester.pumpAndSettle();
        final option = find.widgetWithText(ListTile, name);
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
      }

      await choose('Mate');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);

      fail = true;
      await choose('Mate');
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      expect(
        find.text('No se pudieron borrar los horarios. Inténtalo de nuevo.'),
        findsOneWidget,
      );
      fail = false;

      await choose('Mate');
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(writes.single['names'], ['Mate', 'Física']);
      expect(writes.single['slots'], [initial.last]);
      expect(scans.last['slots'], [initial.last]);

      await choose('Todas las clases');
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(writes.last['names'], ['Mate', 'Física']);
      expect(writes.last['slots'], isEmpty);
      expect(scans.last['slots'], isEmpty);
      expect(writes.length, 2);
      expect(tags, isEmpty);
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Borrar clases'),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('manual class may have an explicit start and end date', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Map? saved;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'settings') return '{"names":["Manual"],"slots":[]}';
      if (call.method == 'save') {
        saved = jsonDecode(call.arguments as String);
        return null;
      }
      return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.binding.setSurfaceSize(const Size(390, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: Album()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear clase manual'));
    await tester.pumpAndSettle();
    expect(find.text('Siempre'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('class-validity')));
    await tester.tap(find.byKey(const ValueKey('class-validity')));
    await tester.pumpAndSettle();
    Future<void> pick(String key, String input) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to input'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, input);
      await tester.tap(find.text('Elegir fecha'));
      await tester.pumpAndSettle();
    }

    await pick('class-from-date', '08/10/2026');
    await pick('class-to-date', '09/13/2026');
    await tester.ensureVisible(find.text('Guardar clase'));
    await tester.tap(find.text('Guardar clase'));
    await tester.pumpAndSettle();
    final slot = Map<String, dynamic>.from((saved!['slots'] as List).single);
    expect(slot['fromDate'], '2026-08-10');
    expect(slot['toDate'], '2026-09-13');
    final weekday = slot['day'] as int;
    expect(activeOn(slot, DateTime(2026, 8, 10 + weekday - 1)), true);
    expect(activeOn(slot, DateTime(2026, 9, 14 + weekday - 1)), false);
  });
}
