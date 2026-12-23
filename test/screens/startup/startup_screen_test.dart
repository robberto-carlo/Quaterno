import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/screens/startup/startup_screen.dart';
import 'package:margen/services/platform_channel.dart';

void main() {
  testWidgets('startup progress disappears with the first real scan response', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final scan = Completer<Map>();
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') return '{"names":[],"slots":[]}';
      if (call.method == 'scan') return scan.future;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AlbumScreen()));
    await tester.pump();
    expect(find.byType(StartupScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('startup-logo')), findsOneWidget);
    expect(find.textContaining('Cargando tus apuntes'), findsOneWidget);
    expect(find.text('uaterno'), findsOneWidget);
    expect(find.text('quaterno'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    final mark = find.byKey(const ValueKey('startup-mark'));
    final reveal = find.byKey(const ValueKey('startup-word-reveal'));
    final before = tester.getSize(mark).width;
    expect(before, closeTo(288 * .68, .01));
    expect(tester.getCenter(mark), const Offset(180, 390));
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, StartupScreen.background);
    final boxes = tester.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(StartupScreen),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect(
      boxes.where(
        (box) =>
            box.decoration is BoxDecoration &&
            (box.decoration as BoxDecoration).gradient != null,
      ),
      isEmpty,
    );
    expect(tester.widget<Opacity>(reveal).opacity, 0);
    await tester.pump(const Duration(milliseconds: 250));
    // Android already displays the static mark: Flutter starts moving promptly.
    expect(tester.getSize(mark).width, lessThan(before));
    expect(tester.widget<Opacity>(reveal).opacity, 0);
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.getSize(mark).width, lessThan(before));
    expect(tester.widget<Opacity>(reveal).opacity, greaterThan(0));
    scan.complete({'access': 0, 'errors': 0, 'remaining': 0, 'items': []});
    await tester.pump();
    expect(find.byType(StartupScreen), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(StartupScreen), findsNothing);
    expect(find.text('Tus apuntes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('holds the first frame until the display is ready', (
    tester,
  ) async {
    final ready = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(home: StartupScreen(ready: ready.future)),
    );
    final mark = find.byKey(const ValueKey('startup-mark'));
    final reveal = find.byKey(const ValueKey('startup-word-reveal'));
    final original = tester.getSize(mark).width;
    await tester.pump(const Duration(seconds: 3));
    expect(tester.getSize(mark).width, original);
    expect(tester.widget<Opacity>(reveal).opacity, 0);
    ready.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getSize(mark).width, lessThan(original));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(tester.getSize(mark).width, lessThan(original));
    expect(tester.widget<Opacity>(reveal).opacity, greaterThan(0));
    await tester.pumpAndSettle();
  });

  testWidgets('failed initial read exits loading instead of getting stuck', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') throw StateError('test failure');
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.pumpWidget(const MaterialApp(home: AlbumScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(StartupScreen), findsNothing);
    expect(
      find.text('No se pudo abrir la galería. Inténtalo de nuevo.'),
      findsOneWidget,
    );
  });
  testWidgets('reduced motion keeps the logo static', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const StartupScreen(),
      ),
    );
    await tester.pumpAndSettle();
    final mark = find.byKey(const ValueKey('startup-mark'));
    final reveal = find.byKey(const ValueKey('startup-word-reveal'));
    expect(tester.getSize(mark).width, 65);
    expect(tester.widget<Opacity>(reveal).opacity, 1);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.getSize(mark).width, 65);
  });
}
