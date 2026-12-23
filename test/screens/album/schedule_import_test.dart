import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaterno/models/class_slot.dart';
import 'package:quaterno/screens/album/album_screen.dart';
import '../../helpers/sample_schedules.dart';
import '../../helpers/test_environment.dart';

void main() {
  testWidgets(
    'confirmed import saves dates, preserves subjects, and switches weeks',
    (tester) async {
      String? saved;
      mockPlatform((call) async {
        if (call.method == 'settings') return '{"names":["Manual"],"slots":[]}';
        if (call.method == 'pickSchedule') return {'text': iris, 'ocr': false};
        if (call.method == 'save') {
          saved = call.arguments as String;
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
    mockPlatform((call) async {
      if (call.method == 'settings') {
        return '{"names":["Manual"],"slots":[]}';
      }
      if (call.method == 'pickSchedule') return {'text': iris, 'ocr': false};
      if (call.method == 'save') throw PlatformException(code: 'storage');
      return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
    });
    await setScreenSize(tester, const Size(390, 850));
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

  testWidgets('conflict choice changes preview only until confirmed', (
    tester,
  ) async {
    String? saved;
    mockPlatform((call) async {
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
    await setScreenSize(tester, const Size(390, 850));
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
