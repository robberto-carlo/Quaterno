import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaterno/models/class_slot.dart';
import 'package:quaterno/screens/album/album_screen.dart';
import 'package:quaterno/theme/app_theme.dart';
import 'package:quaterno/widgets/morphing_button.dart';
import 'package:quaterno/widgets/week_calendar.dart';
import 'package:quaterno/widgets/weekday_dots.dart';
import '../../helpers/test_environment.dart';

void main() {
  testWidgets('calendar has all days, whole day, manual add and guarded drag', (
    tester,
  ) async {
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
    mockPlatform((call) async {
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
    await setScreenSize(tester, const Size(550, 800));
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

  testWidgets('empty cell preselects day and hour; creating a class persists', (
    tester,
  ) async {
    final writes = <Map>[];
    mockPlatform((call) async {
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
    await setScreenSize(tester, const Size(550, 800));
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

  testWidgets(
    'class form creates a new subject and preserves day and typed time',
    (tester) async {
      final writes = <Map>[];
      mockPlatform((call) async {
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
      await setScreenSize(tester, const Size(360, 780));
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
      mockPlatform((call) async {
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
      await setScreenSize(tester, const Size(360, 720));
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

  for (final scale in [1.0, 1.6]) {
    testWidgets('class card informs without editing; cancel restores x$scale', (
      tester,
    ) async {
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
      mockPlatform((call) async {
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
      await setScreenSize(tester, const Size(320, 640));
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
    Map? saved;
    mockPlatform((call) async {
      if (call.method == 'settings') return '{"names":["Manual"],"slots":[]}';
      if (call.method == 'save') {
        saved = jsonDecode(call.arguments as String);
        return null;
      }
      return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
    });
    await setScreenSize(tester, const Size(390, 850));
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
    mockPlatform((call) async {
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
    await setScreenSize(tester, const Size(320, 640));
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
    Map slot(int day, String name, int start) => {
      'day': day,
      'name': name,
      'start': start,
      'end': start + 60,
    };
    final writes = <Map>[];
    mockPlatform((call) async {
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
    await setScreenSize(tester, const Size(360, 720));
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
}
