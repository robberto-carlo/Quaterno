import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/models/class_slot.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';
import 'package:margen/theme/app_theme.dart';
import 'package:margen/utils/date_time.dart';
import 'package:margen/widgets/morphing_button.dart';
import 'package:margen/widgets/week_calendar.dart';
import 'package:margen/widgets/weekday_dots.dart';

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
    'moving preserves duration, stays inside the day and follows every period',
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
      expect(movedSlot(a, 7, 1350), {
        'day': 7,
        'name': 'Física',
        'start': 1350,
        'end': 1440,
      });
      expect(movedSlot(a, 7, 1400)?['end'], 1440);
      expect(movedSlot(a, 0, -20)?['start'], 0);
      expect(a['start'], 480);
      // Dates that only cover a Monday cannot hold a Tuesday class.
      expect(
        movedSlot(
          {...a, 'fromDate': '2026-08-10', 'toDate': '2026-08-10'},
          2,
          480,
        ),
        isNull,
      );

      final spring = {...a, 'fromDate': '2026-01-05', 'toDate': '2026-05-29'};
      final fall = {...a, 'fromDate': '2026-08-10', 'toDate': '2026-12-04'};
      final moved = moveSession(spring, 2, 540, [spring, fall, b])!;
      expect(moved.where((s) => s['name'] == 'Física'), [
        {...spring, 'day': 2, 'start': 540, 'end': 630},
        {...fall, 'day': 2, 'start': 540, 'end': 630},
      ]);
      expect(moved.contains(b), true);

      // Classes at the same hours share the column; others keep it whole.
      final c = {...b, 'name': 'Arte', 'start': 600, 'end': 660};
      final d = {...b, 'name': 'Inglés', 'start': 660, 'end': 720};
      final lanes = overlapLanes([a, b, c, d]);
      expect(
        [lanes[a], lanes[b], lanes[c], lanes[d]],
        [(0, 1), (0, 2), (1, 2), (0, 1)],
      );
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
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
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
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(550, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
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
    await tester.tap(find.byTooltip('Agregar'));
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
    expect(tester.getSize(find.byType(MorphingButton)).height, 56);
    final first = find.byKey(const ValueKey('slot-1-480-Física'));
    final dx =
        tester.getCenter(find.text('Mar')).dx -
        tester.getCenter(find.text('Lun')).dx;
    // Tuesday 09 is occupied: both classes stay visible, side by side.
    await tester.drag(first, Offset(dx, 52));
    await tester.pumpAndSettle();
    expect(writes.length, 1);
    expect(find.textContaining('Se empalma con Cálculo'), findsOneWidget);
    final calculus = tester.getRect(
      find.byKey(const ValueKey('slot-2-540-Cálculo-1')),
    );
    final physics = find.byKey(const ValueKey('slot-2-540-Física'));
    expect(tester.getRect(physics).overlaps(calculus), isFalse);
    await tester.drag(physics, Offset(dx, 0));
    await tester.pumpAndSettle();
    expect(writes.length, 2);
    final moved =
        (writes.last['slots'] as List).singleWhere((s) => s['name'] == 'Física')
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
          theme: buildAppTheme(dark: true),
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
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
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
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(550, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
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
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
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
      addTearDown(
        () => messenger.setMockMethodCallHandler(platformChannel, null),
      );
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(dark: true),
          home: const AlbumScreen(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Horario'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Agregar'));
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
      // A second tap removes a day, and at least one is needed.
      final today = DateTime.now().weekday - 1;
      await tester.tap(find.byKey(ValueKey('class-day-$today')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Elige al menos un día'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('class-day-6')));
      await tester.tap(find.byKey(const ValueKey('class-day-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Elegir 2 días'));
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
      expect(find.text('Lun, Dom'), findsOneWidget);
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
      expect(writes.last['slots'], [
        for (final day in [1, 7])
          {'day': day, 'name': 'Cálculo', 'start': 1335, 'end': 1440},
      ]);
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
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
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
      addTearDown(
        () => messenger.setMockMethodCallHandler(platformChannel, null),
      );
      await tester.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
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
      // Nothing can be deleted until a day is chosen.
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancelar'),
        ),
      );
      await tester.pumpAndSettle();
      expect(writes, isEmpty);

      fail = true;
      await choose('Mate');
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      expect(
        find.text('No se pudieron borrar los horarios. Inténtalo de nuevo.'),
        findsOneWidget,
      );
      fail = false;

      await choose('Mate');
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(writes.single['names'], ['Mate', 'Física']);
      expect(writes.single['slots'], [initial.last]);
      expect(scans.last['slots'], [initial.last]);

      // Only one day is left, so it is already chosen.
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

  test('next session respects the hour and the class dates', () {
    // 2026-12-23 is a Wednesday.
    final slot = <String, dynamic>{'day': 3, 'start': 540, 'end': 600};
    DateTime? next(Slot s, int h) => nextSession(s, DateTime(2026, 12, 23, h));
    expect(next(slot, 8), DateTime(2026, 12, 23));
    expect(next(slot, 9), DateTime(2026, 12, 23));
    expect(next(slot, 10), DateTime(2026, 12, 30));
    expect(next({...slot, 'toDate': '2026-12-25'}, 10), isNull);
    expect(
      next({...slot, 'fromDate': '2027-01-07'}, 10),
      DateTime(2027, 1, 13),
    );
    expect(durationLabel(90), '1 h 30 min');
    expect(durationLabel(60), '1 h');
    expect(durationLabel(45), '45 min');
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('class card informs without editing; cancel restores x$scale', (
      tester,
    ) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final slot = {
        'day': 1,
        'name': 'Física',
        'start': 480,
        'end': 570,
        'fromDate': '2020-01-01',
        'building': 'Aulas IV',
        'room': '417',
        'code': 'TC1000',
      };
      final writes = <Map>[];
      var fail = false;
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        if (call.method == 'settings') {
          return jsonEncode({
            'names': ['Física'],
            'slots': [slot],
          });
        }
        if (call.method == 'save') {
          if (fail) throw StateError('write failed');
          writes.add(jsonDecode(call.arguments as String));
          return null;
        }
        return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(platformChannel, null),
      );
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Horario'));
      await tester.pumpAndSettle();
      final block = find.byKey(const ValueKey('slot-1-480-Física'));
      // The block stays simple: subject and hours, without the place.
      // Hours too wide for the block take two lines instead of shrinking.
      expect(find.text('8–'), findsOneWidget);
      expect(find.text('9:30'), findsOneWidget);
      expect(find.text('417'), findsNothing);

      await tester.tap(block);
      await tester.pumpAndSettle();
      expect(find.text('Empieza'), findsOneWidget);
      expect(find.text('1 h 30 min'), findsOneWidget);
      for (final value in ['Aulas IV', '417', 'TC1000']) {
        expect(
          find.descendant(of: find.byType(Dialog), matching: find.text(value)),
          findsOneWidget,
        );
      }
      expect(find.text('CRN'), findsNothing);
      expect(find.text('Periodo'), findsNothing);
      expect(find.text('Guardar clase'), findsNothing);
      await tester.ensureVisible(find.text('Ver apuntes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver apuntes'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Editar materia'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();

      // Without changes, cancel just leaves.
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Editar'), findsOneWidget);
      expect(writes, isEmpty);

      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.drag(block, const Offset(0, 52));
      await tester.pumpAndSettle();
      expect((writes.single['slots'] as List).single['start'], isNot(480));
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(writes.length, 1);
      fail = true;
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(find.text('Cancelar'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(writes.last['slots'], [slot]);
      expect(block, findsOneWidget);
      expect(find.text('Editar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('manual class may have an explicit start and end date', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Map? saved;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') return '{"names":["Manual"],"slots":[]}';
      if (call.method == 'save') {
        saved = jsonDecode(call.arguments as String);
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

    await tester.ensureVisible(find.byKey(const ValueKey('class-details')));
    await tester.tap(find.text('Lugar y clave'));
    await tester.pumpAndSettle();
    for (final (key, value) in [
      ('building', 'Aulas IV'),
      ('room', ' 417 '),
      ('code', 'TC1000'),
    ]) {
      await tester.ensureVisible(find.byKey(ValueKey('class-$key')));
      await tester.enterText(find.byKey(ValueKey('class-$key')), value);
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
    expect(slot['building'], 'Aulas IV');
    expect(slot['room'], '417');
    expect(slot['code'], 'TC1000');
    expect(slot.containsKey('crn'), false);
    final weekday = slot['day'] as int;
    expect(isActiveOn(slot, DateTime(2026, 8, 10 + weekday - 1)), true);
    expect(isActiveOn(slot, DateTime(2026, 9, 14 + weekday - 1)), false);
  });

  testWidgets('delete flow shows class days and fits large text', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') {
        return jsonEncode({
          'names': ['Física'],
          'slots': [
            {'day': 2, 'name': 'Física', 'start': 480, 'end': 540},
            {'day': 5, 'name': 'Física', 'start': 480, 'end': 540},
          ],
        });
      }
      return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Borrar clases'));
    await tester.pumpAndSettle();
    expect(tester.widget<WeekdayDots>(find.byType(WeekdayDots)).active, {2, 5});
    final option = find.widgetWithText(ListTile, 'Física');
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(find.text('Mar 08:00'), findsOneWidget);
    expect(find.text('Vie 08:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deletes only the chosen days, for one subject or all', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Map slot(int day, String name, int start) => {
      'day': day,
      'name': name,
      'start': start,
      'end': start + 60,
    };
    final writes = <Map>[];
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') {
        return jsonEncode({
          'names': ['Mate', 'Física'],
          'slots': [
            slot(1, 'Mate', 480),
            slot(1, 'Física', 600),
            slot(2, 'Mate', 480),
            slot(3, 'Mate', 480),
            slot(3, 'Física', 600),
          ],
        });
      }
      if (call.method == 'save') {
        writes.add(jsonDecode(call.arguments as String));
        return null;
      }
      return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();

    Future<void> delete(String option, String day) async {
      await tester.tap(find.text('Borrar clases'));
      await tester.pumpAndSettle();
      final tile = find.widgetWithText(ListTile, option);
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, day));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
    }

    await delete('Mate', 'Mié');
    expect(writes.last['slots'], [
      slot(1, 'Mate', 480),
      slot(1, 'Física', 600),
      slot(2, 'Mate', 480),
      slot(3, 'Física', 600),
    ]);
    await delete('Todas las clases', 'Lun');
    expect(writes.last['slots'], [
      slot(2, 'Mate', 480),
      slot(3, 'Física', 600),
    ]);
    expect(writes.last['names'], ['Mate', 'Física']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the current time line advances every minute, only this week', (
    tester,
  ) async {
    // A Thursday, 18:13:40.
    var now = DateTime(2026, 9, 10, 18, 13, 40);
    Widget app(DateTime week) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: WeekCalendar(
          slots: const [],
          names: const [],
          weekStart: week,
          editing: false,
          clock: () => now,
          onOpen: (_) {},
          onAdd: (_, _) {},
          onMove: (_, _, _) {},
        ),
      ),
    );
    await tester.pumpWidget(app(mondayOf(now)));
    final line = find.byKey(const ValueKey('now-line'));
    Positioned place() => tester.widget<Positioned>(line);
    final before = place();
    expect(before.left! / before.width!, closeTo(3, .001));
    expect(before.top! + before.height! / 2, closeTo((18 + 13 / 60) * 52, .01));

    now = DateTime(2026, 9, 10, 18, 14);
    await tester.pump(const Duration(seconds: 20));
    expect(place().top! - before.top!, closeTo(52 / 60, .01));

    // Midnight moves it to the next day.
    now = DateTime(2026, 9, 11);
    await tester.pump(const Duration(seconds: 60));
    expect(place().left! / place().width!, closeTo(4, .001));

    await tester.pumpWidget(app(DateTime(2026, 9, 14)));
    expect(line, findsNothing);
  });
}
