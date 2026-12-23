import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/app.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';
import 'package:margen/theme/app_palette.dart';
import 'package:margen/theme/app_theme.dart';
import 'package:margen/widgets/bottom_dock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('both themes switch, persist, and keep navigation usable', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String saved = 'paper';
    final writes = <String>[];
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      switch (call.method) {
        case 'getTheme':
          return saved;
        case 'setTheme':
          saved = call.arguments as String;
          writes.add(saved);
          return null;
        case 'settings':
          return '{"names":["Física","Cálculo"],"slots":[]}';
        default:
          return {'access': 2, 'errors': 0, 'remaining': 0, 'items': []};
      }
    });
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    Future<void> start() async {
      await tester.pumpWidget(const QuaternoApp());
      await tester.pumpAndSettle();
    }

    await start();
    expect(
      Theme.of(tester.element(find.byType(BottomDock))).brightness,
      Brightness.light,
    );
    expect(find.byTooltip('Modo Tinta'), findsOneWidget);
    await tester.tap(find.byTooltip('Modo Tinta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // The previous theme is still being uncovered.
    expect(find.byType(RawImage), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(RawImage), findsNothing);
    expect(
      Theme.of(tester.element(find.byType(BottomDock))).brightness,
      Brightness.dark,
    );
    expect(writes, ['ink']);
    await tester.tap(find.byTooltip('Materias'));
    await tester.pumpAndSettle();
    expect(find.text('Física'), findsOneWidget);
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    expect(find.text('0 materias · 0 sesiones semanales'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await start();
    expect(
      Theme.of(tester.element(find.byType(BottomDock))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.byTooltip('Modo Papel'));
    await tester.pumpAndSettle();
    expect(writes, ['ink', 'paper']);
    expect(
      Theme.of(tester.element(find.byType(BottomDock))).brightness,
      Brightness.light,
    );
  });

  testWidgets('Quaterno navigation stays compact and legible in both themes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        var selected = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(dark: dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                bottomNavigationBar: BottomDock(
                  selected: selected,
                  onSelect: (i) => setState(() => selected = i),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final dock = find.byType(BottomDock);
        final nav = tester.getSize(dock);
        expect(nav.height, greaterThanOrEqualTo(48));
        if (scale == 1) expect(nav.height, lessThanOrEqualTo(56));
        expect(find.byIcon(Icons.home_rounded), findsOneWidget);
        await tester.tap(find.byTooltip('Horario'));
        await tester.pumpAndSettle();
        expect(selected, 2);
        expect(find.byIcon(Icons.calendar_month_rounded), findsOneWidget);
        expect(find.byIcon(Icons.home_outlined), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
    'filmstrip selection applies the manual tag only to the selected photo',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final writes = <Map>[];
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        switch (call.method) {
          case 'settings':
            return '{"names":["Física"],"slots":[]}';
          case 'image':
            return null;
          case 'tag':
            writes.add(call.arguments as Map);
            return null;
          default:
            return {
              'access': 2,
              'errors': 0,
              'remaining': 0,
              'items': [
                for (final id in ['a', 'b'])
                  {
                    'id': id,
                    'src': id,
                    'time': DateTime(2026, 1, 5, 8).millisecondsSinceEpoch,
                    'state': 1,
                    'tag': '',
                    'fixed': false,
                  },
              ],
            };
        }
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(platformChannel, null),
      );
      await tester.binding.setSurfaceSize(const Size(390, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(dark: true),
          home: const AlbumScreen(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revisar ahora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sin materia').first);
      await tester.pumpAndSettle();
      expect(find.text('1 de 2'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Foto 2'));
      await tester.pumpAndSettle();
      expect(find.text('2 de 2'), findsOneWidget);
      await tester.tap(find.text('Guardar apunte'));
      await tester.pumpAndSettle();
      expect(writes.single['id'], 'b');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('explicit import forwards only the selected subject', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final imports = <dynamic>[];
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') return '{"names":["Física"],"slots":[]}';
      if (call.method == 'pick') {
        imports.add(call.arguments);
        return null;
      }
      return {'access': 2, 'errors': 0, 'remaining': 0, 'items': []};
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(dark: true),
        home: const AlbumScreen(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Materias'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Física'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Agregar foto'),
      130,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Agregar foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar foto'));
    await tester.pumpAndSettle();
    expect(imports, ['Física']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every part of the album takes its colors from the theme', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') {
        return '{"names":["Física"],"slots":[{"name":"Física","day":1,"start":480,"end":540}]}';
      }
      return {'access': 2, 'errors': 0, 'remaining': 0, 'items': []};
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(390, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final theme = buildAppTheme(dark: true);
    await tester.pumpWidget(
      MaterialApp(theme: theme, home: const AlbumScreen()),
    );
    await tester.pumpAndSettle();
    const palette = AppPalette(true);
    Color? color(String text) => tester
        .widget<RichText>(
          find.descendant(
            of: find.text(text).last,
            matching: find.byType(RichText),
          ),
        )
        .text
        .style
        ?.color;

    expect(color('uaterno'), palette.text);
    await tester.tap(find.byTooltip('Materias'));
    await tester.pumpAndSettle();
    expect(color('Física'), palette.text);
    await tester.tap(find.text('Crear carpeta'));
    await tester.pumpAndSettle();
    expect(color('Física'), palette.text);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    expect(color('Editar'), palette.accent);
  });
}
