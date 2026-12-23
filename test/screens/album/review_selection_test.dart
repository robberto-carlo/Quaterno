import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';
import 'package:margen/theme/app_theme.dart';

/// Two days: a and b on Monday (Física, Cálculo), c and d on Tuesday (Física).
class Phone {
  final tags = <String, String?>{};
  final writes = <(String, String?)>[];
  String? failOn;
  Completer<void>? slowScan;

  Future<Object?> call(dynamic call) async {
    switch (call.method) {
      case 'settings':
        return '{"names":["Física","Cálculo"],"slots":[]}';
      case 'image':
        return null;
      case 'tag':
        final id = call.arguments['id'] as String;
        if (id == failOn) throw StateError('write failed');
        writes.add((id, call.arguments['tag'] as String?));
        tags[id] = call.arguments['tag'] as String?;
        return null;
    }
    await slowScan?.future;
    return {
      'access': 2,
      'errors': 0,
      'remaining': 0,
      'items': [
        for (final (i, id) in ['a', 'b', 'c', 'd'].indexed)
          if (tags[id] != '!')
            {
              'id': id,
              'src': id,
              'time': DateTime(
                2026,
                1,
                i < 2 ? 5 : 6,
                9 - i,
              ).millisecondsSinceEpoch,
              'state': tags[id] == null ? 1 : 2,
              'tag': tags[id] ?? '',
              'fixed': tags[id] != null,
              'suggested': id == 'b' ? 'Cálculo' : 'Física',
            },
      ],
    };
  }
}

void main() {
  Future<Phone> openReview(
    WidgetTester tester, {
    Size size = const Size(360, 800),
    double scale = 1,
  }) async {
    final phone = Phone();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(platformChannel, phone.call);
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
    await tester.ensureVisible(find.text('Revisar ahora'));
    await tester.tap(find.text('Revisar ahora'));
    await tester.pumpAndSettle();
    return phone;
  }

  testWidgets('deciding shows the next photo at once, notice on top', (
    tester,
  ) async {
    final phone = await openReview(tester);
    await tester.tap(find.bySemanticsLabel('Abrir foto de Física').first);
    await tester.pumpAndSettle();
    expect(find.text('1 de 4'), findsOneWidget);

    // The notice and the next photo do not wait for the scan.
    phone.slowScan = Completer();
    await tester.tap(find.text('Guardar apunte'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1 de 3'), findsOneWidget);
    final notice = find.text('Guardado en Física');
    expect(notice, findsOneWidget);
    expect(tester.getBottomLeft(notice).dy, lessThan(200));
    await tester.tap(find.text('No es un apunte'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1 de 2'), findsOneWidget);
    expect(phone.writes, [('c', 'Física'), ('d', '!')]);

    // Undo returns to that photo.
    await tester.tap(find.text('Deshacer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(phone.writes.last, ('d', null));
    expect(find.text('1 de 3'), findsOneWidget);
    phone.slowScan!.complete();
    phone.slowScan = null;
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar apunte'));
    await tester.pumpAndSettle();
    expect(find.text('Guardado en Física'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Guardado en Física'), findsNothing);

    await tester.tap(find.text('Guardar apunte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar apunte'));
    await tester.pumpAndSettle();
    expect(find.text('Todo revisado.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long press, day and subject choose several to save or hide', (
    tester,
  ) async {
    final phone = await openReview(tester);
    await tester.longPress(find.bySemanticsLabel('Abrir foto de Física').first);
    await tester.pumpAndSettle();
    expect(find.text('1 elegida'), findsOneWidget);
    // A tap now chooses, and a second one removes, without opening the photo.
    await tester.tap(find.bySemanticsLabel('Elegir foto de Física').at(1));
    await tester.pumpAndSettle();
    expect(find.text('2 elegidas'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Elegir foto de Física').at(1));
    await tester.pumpAndSettle();
    expect(find.text('1 elegida'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancelar selección'));
    await tester.pumpAndSettle();
    expect(find.text('Por revisar'), findsOneWidget);
    expect(phone.writes, isEmpty);

    // Each photo goes to its own subject.
    final monday = find.byTooltip('Elegir fotos: Lunes 5 de enero');
    await tester.scrollUntilVisible(
      monday,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(monday);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar 2'));
    await tester.pumpAndSettle();
    expect(phone.writes, [('a', 'Física'), ('b', 'Cálculo')]);
    expect(find.text('2 fotos guardadas'), findsOneWidget);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(phone.tags, {'a': null, 'b': null});

    phone.writes.clear();
    await tester.ensureVisible(find.text('Física · 3'));
    await tester.tap(find.text('Física · 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No son apuntes'));
    await tester.pumpAndSettle();
    expect(phone.writes, [('c', '!'), ('d', '!'), ('a', '!')]);
    expect(find.text('3 fotos ocultas. Originales intactos.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failure keeps the rest pending and fits large text', (
    tester,
  ) async {
    final phone = await openReview(
      tester,
      size: const Size(320, 640),
      scale: 1.6,
    );
    phone.failOn = 'd';
    await tester.ensureVisible(find.text('Todas · 4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todas · 4'));
    await tester.pumpAndSettle();
    expect(find.text('4 elegidas'), findsOneWidget);
    await tester.tap(find.text('Guardar 4'));
    await tester.pumpAndSettle();
    expect(phone.writes, [('c', 'Física')]);
    expect(
      find.text('Solo se guardaron 1 de 4. Intenta con las demás.'),
      findsOneWidget,
    );
    expect(find.text('3 elegidas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
