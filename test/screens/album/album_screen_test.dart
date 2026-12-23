import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final permission in [0, 1, 2]) {
    testWidgets('Estado de acceso $permission y agenda', (tester) async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(platformChannel, (
        MethodCall call,
      ) async {
        calls.add(call.method);
        if (call.method == 'settings') {
          return '{"names":["Física"],"slots":[{"name":"Física","day":1,"start":480,"end":540}]}';
        }
        return {
          'access': permission,
          'items': [],
          'errors': 0,
          'remaining': 0,
          'settings':
              '{"names":["Física"],"slots":[{"name":"Física","day":1,"start":480,"end":540}]}',
        };
      });
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: AlbumScreen()));
      await tester.pumpAndSettle();
      expect(calls, ['settings', 'scan']);
      expect(
        find.text('Importar una foto'),
        permission == 0 ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Acceso limitado · Cambiar'),
        permission == 1 ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.byTooltip('Horario'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Física, Lunes, 08:00 a 09:00'), findsOneWidget);
      expect(find.byTooltip(RegExp('^Física, ')), findsOneWidget);
      await tester.tap(find.byTooltip('Materias'));
      await tester.pumpAndSettle();
      expect(find.text('Física'), findsOneWidget);
      messenger.setMockMethodCallHandler(platformChannel, null);
    });
  }
}
