import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';
import 'package:margen/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'review accepts, reassigns, hides and undoes without touching the original',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? tag;
      final writes = <dynamic>[];
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        switch (call.method) {
          case 'settings':
            return '{"names":["Física","Cálculo"],"slots":[{"name":"Física","day":1,"start":480,"end":540}]}';
          case 'image':
            return null;
          case 'tag':
            tag = call.arguments['tag'];
            writes.add(tag);
            return null;
          default:
            return {
              'access': 2,
              'errors': 0,
              'remaining': 0,
              'items': [
                if (tag != '!')
                  {
                    'id': 'sample',
                    'src': 'sample',
                    'time': DateTime(2026, 1, 5, 8, 15).millisecondsSinceEpoch,
                    'state': tag == null ? 1 : 2,
                    'tag': tag ?? '',
                    'fixed': tag != null,
                  },
              ],
            };
        }
      });
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revisar ahora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Física'));
      await tester.pumpAndSettle();
      expect(find.text('¿Es un apunte?'), findsOneWidget);
      await tester.tap(find.text('Guardar apunte'));
      await tester.pumpAndSettle();
      expect(writes, ['Física']);
      expect(find.text('Deshacer'), findsOneWidget);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(writes.last, isNull);
      await tester.tap(find.text('Física'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otra materia'));
      await tester.pumpAndSettle();
      expect(find.text('Elegir materia'), findsOneWidget);
      await tester.tap(find.text('Cálculo'));
      await tester.pumpAndSettle();
      expect(writes.last, 'Cálculo');
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Física'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No es un apunte'));
      await tester.pumpAndSettle();
      expect(writes.last, '!');
      expect(
        find.text('Oculta de Quaterno. Original intacto.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      messenger.setMockMethodCallHandler(platformChannel, null);
    },
  );

  testWidgets('navigation remains readable with large text at 320dp', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') {
        return '{"names":["Física","Cálculo"],"slots":[]}';
      }
      return {'access': 2, 'errors': 0, 'remaining': 0, 'items': []};
    });
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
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
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Materias'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('0 materias · 0 sesiones semanales'), findsOneWidget);
    messenger.setMockMethodCallHandler(platformChannel, null);
  });
}
