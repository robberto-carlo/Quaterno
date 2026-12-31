import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaterno/screens/album/album_screen.dart';
import '../../helpers/test_environment.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('unreadable photos do not stop remaining batches', (
    tester,
  ) async {
    final skips = <List<String>>[];
    mockPlatform((call) async {
      if (call.method == 'settings') return '{"names":["Física"],"slots":[]}';
      if (call.method == 'image') return null;
      if (call.method != 'scan') return null;
      skips.add(List<String>.from(call.arguments['skipSources'] ?? []));
      final firstBatch = skips.length == 1;
      return {
        'access': 2,
        'items': [
          if (!firstBatch)
            {
              'id': 'good',
              'src': 'good',
              'time': DateTime(2026, 12, 23, 10).millisecondsSinceEpoch,
              'state': 2,
              'fixed': true,
              'tag': 'Física',
            },
        ],
        'errors': firstBatch ? 1 : 0,
        'failedSources': firstBatch ? ['unreadable'] : <String>[],
        'remaining': firstBatch ? 1 : 0,
      };
    });
    await setScreenSize(tester, const Size(390, 850));
    await tester.pumpWidget(const MaterialApp(home: AlbumScreen()));
    await tester.pumpAndSettle();
    expect(skips, [
      <String>[],
      ['unreadable'],
    ]);
    expect(find.text('Algunas fotos no se pudieron abrir.'), findsOneWidget);
    expect(find.text('Física'), findsOneWidget);
    await tester.tap(find.byTooltip('Sincronizar'));
    await tester.pumpAndSettle();
    expect(skips.last, isEmpty);
    expect(tester.takeException(), isNull);
  });
  for (final permission in [0, 1, 2]) {
    testWidgets('photo access $permission shows the right home and timetable', (
      tester,
    ) async {
      final calls = <String>[];
      mockPlatform((MethodCall call) async {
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
      await setScreenSize(tester, const Size(360, 800));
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
    });
  }
}
