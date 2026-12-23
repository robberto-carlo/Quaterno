import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/models/class_slot.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';
import 'package:margen/theme/app_theme.dart';
import 'package:margen/utils/date_time.dart';
import 'package:margen/widgets/app_button.dart';

void main() {
  test('ending classes keeps past weeks and drops future ones', () {
    Slot slot(String name, [String? from, String? to]) => {
      'name': name,
      'day': 1,
      'start': 480,
      'end': 540,
      'fromDate': ?from,
      'toDate': ?to,
    };
    final today = DateTime(2026, 12, 23);
    expect(
      endClasses(
        [
          slot('A'),
          slot('A', '2026-08-10', '2026-12-04'),
          slot('A', '2026-08-10', '2027-01-30'),
          slot('A', '2027-01-10'),
          // Never met before today.
          slot('A', '2026-12-22', '2027-01-30'),
          slot('B'),
        ],
        {'A'},
        today,
      ),
      [
        slot('A', null, '2026-12-23'),
        slot('A', '2026-08-10', '2026-12-04'),
        slot('A', '2026-08-10', '2026-12-23'),
        slot('B'),
      ],
    );
    expect(semesterName(today), 'Ago–Dic 2026');
    expect(semesterName(DateTime(2027, 2)), 'Ene–Jun 2027');
  });

  for (final (size, scale) in [
    (const Size(390, 850), 1.0),
    (const Size(320, 640), 1.6),
  ]) {
    testWidgets('folders are created, edited and deleted x$scale', (
      tester,
    ) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var settings = jsonEncode({
        'names': ['Física', 'Cálculo', 'Arte'],
        'slots': [
          {'name': 'Física', 'day': 1, 'start': 480, 'end': 540},
          {'name': 'Cálculo', 'day': 2, 'start': 480, 'end': 540},
        ],
      });
      Map saved() => jsonDecode(settings) as Map;
      Map? deleted;
      var fail = false;
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        switch (call.method) {
          case 'settings':
            return settings;
          case 'image':
            return null;
          case 'save':
            if (fail) throw StateError('write failed');
            settings = call.arguments as String;
            return null;
          case 'deleteSubjects':
            if (fail) throw StateError('write failed');
            deleted = call.arguments as Map;
            settings = deleted!['settings'] as String;
            return null;
        }
        return {
          'access': 2,
          'errors': 0,
          'remaining': 0,
          'items': [
            {
              'id': 'p',
              'src': 'p',
              'time': DateTime(2026, 1, 5, 8).millisecondsSinceEpoch,
              'state': 2,
              'tag': '',
              'fixed': deleted != null,
              'suggested': 'Física',
            },
          ],
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(platformChannel, null),
      );
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
      );
      await tester.pumpAndSettle();
      Future<void> press(Finder finder) async {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            finder,
            120,
            scrollable: find.byType(Scrollable).last,
          );
        }
        await tester.ensureVisible(finder.last);
        await tester.pumpAndSettle();
        await tester.tap(finder.last);
        await tester.pumpAndSettle();
      }

      await press(find.byTooltip('Materias'));

      Future<void> menu(String item) async {
        await press(find.byTooltip('Opciones de Semestre 1'));
        await tester.tap(find.text(item));
        await tester.pumpAndSettle();
      }

      Future<void> quiet() async {
        // The notice leaves by itself.
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
      }

      // Classes go on unless they are said to be over.
      await press(find.text('Crear carpeta'));
      expect(find.text(semesterName(DateTime.now())), findsOneWidget);
      expect(find.text('Elige al menos una materia'), findsOneWidget);
      await press(find.widgetWithText(CheckboxListTile, 'Física'));
      await tester.enterText(
        find.byKey(const ValueKey('folder-name')),
        'Semestre 1',
      );
      await tester.pumpAndSettle();
      await press(find.widgetWithText(AppButton, 'Crear carpeta'));
      expect(saved()['folders'], {'Física': 'Semestre 1'});
      expect((saved()['slots'] as List).first.containsKey('toDate'), isFalse);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(saved()['folders'], isEmpty);

      // From the subject's own form, ending its classes.
      await press(find.byTooltip('Editar Física'));
      await press(find.text('Guardar en carpeta'));
      await tester.enterText(
        find.byKey(const ValueKey('folder-name')),
        'Semestre 1',
      );
      await tester.pumpAndSettle();
      await press(find.byType(SwitchListTile));
      await press(find.widgetWithText(AppButton, 'Guardar'));
      expect(
        (saved()['slots'] as List).first['toDate'],
        dateKey(DateTime.now()),
      );
      await quiet();

      // Rename, take one out and put others in.
      await menu('Editar carpeta');
      await tester.enterText(
        find.byKey(const ValueKey('folder-name')),
        'Otoño',
      );
      await tester.pumpAndSettle();
      await press(find.widgetWithText(CheckboxListTile, 'Física'));
      await press(find.widgetWithText(CheckboxListTile, 'Cálculo'));
      await press(find.widgetWithText(CheckboxListTile, 'Arte'));
      await press(find.widgetWithText(AppButton, 'Guardar'));
      expect(saved()['folders'], {'Cálculo': 'Otoño', 'Arte': 'Otoño'});
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(saved()['folders'], {'Física': 'Semestre 1'});

      // Inside the folder; back returns to the subjects.
      await press(find.text('Semestre 1'));
      expect(find.text('1 materia'), findsOneWidget);
      expect(find.byTooltip('Editar Física'), findsOneWidget);
      expect(find.byTooltip('Editar Arte'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('3 materias en tu biblioteca'), findsOneWidget);

      // Deleting only the folder keeps the subject.
      await menu('Borrar carpeta');
      await press(find.text('Sacar la materia'));
      expect(saved()['folders'], isEmpty);
      expect(saved()['names'], ['Física', 'Cálculo', 'Arte']);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(saved()['folders'], {'Física': 'Semestre 1'});

      // A failed deletion changes nothing.
      fail = true;
      await menu('Borrar carpeta');
      await press(find.text('Borrar también la materia'));
      expect(find.text('¿Borrar Física?'), findsOneWidget);
      expect(find.textContaining('1 foto pasa a Sin materia'), findsOneWidget);
      await press(find.widgetWithText(FilledButton, 'Borrar'));
      expect(saved()['names'], ['Física', 'Cálculo', 'Arte']);
      expect(saved()['folders'], {'Física': 'Semestre 1'});
      await quiet();

      fail = false;
      await menu('Borrar carpeta');
      await press(find.text('Borrar también la materia'));
      await press(find.widgetWithText(FilledButton, 'Borrar'));
      expect(deleted!['names'], ['Física']);
      expect(deleted!['ids'], ['p']);
      expect(saved()['names'], ['Cálculo', 'Arte']);
      expect(saved()['folders'], isEmpty);
      expect((saved()['slots'] as List).single['name'], 'Cálculo');
      // The others keep the color they had.
      expect(saved()['covers'], {
        'Cálculo': {'color': 1},
        'Arte': {'color': 2},
      });
      // The empty folder is gone and the photo is still there.
      expect(find.text('Semestre 1'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Sin materia'),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long list keeps saving in sight and skips other folders', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final loose = [for (var i = 1; i <= 25; i++) 'Materia $i'];
    Map? saved;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') {
        return jsonEncode({
          'names': ['Física', 'Química', 'Historia', ...loose],
          'slots': [],
          'folders': {'Física': 'A', 'Química': 'A', 'Historia': 'B'},
        });
      }
      if (call.method == 'save') {
        saved = jsonDecode(call.arguments as String) as Map;
      }
      return {'access': 2, 'errors': 0, 'remaining': 0, 'items': []};
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    // Tall enough to lay out every card; the sheet is still longer.
    await tester.binding.setSurfaceSize(const Size(390, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Materias'));
    await tester.pumpAndSettle();
    final menu = find.byTooltip('Opciones de A');
    await tester.scrollUntilVisible(
      menu,
      300,
      scrollable: find.byType(Scrollable).last,
      maxScrolls: 100,
    );
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar carpeta'));
    await tester.pumpAndSettle();

    Finder row(String name) => find.widgetWithText(CheckboxListTile, name);
    expect(row('Física'), findsOneWidget);
    expect(row('Materia 25'), findsOneWidget);
    expect(row('Historia'), findsNothing);
    final save = find.widgetWithText(AppButton, 'Guardar');
    expect(save.hitTestable(), findsOneWidget);

    await tester.tap(find.text('Desmarcar todas'));
    await tester.pumpAndSettle();
    expect(find.text('Elige al menos una materia'), findsOneWidget);
    await tester.tap(find.text('Marcar todas').last);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved!['folders'], {'Historia': 'B', for (final n in loose) n: 'A'});
    expect(tester.takeException(), isNull);
  });
}
