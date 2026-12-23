import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('edits a subject and preserves its schedule', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Map<dynamic, dynamic>? rename;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      switch (call.method) {
        case 'pickSchedule':
          return {
            'text':
                'Mi horario\nUnidad de formación: WA1090\nServicio comunitario\nSin horario asignado',
            'ocr': false,
          };
        case 'settings':
          return '{"names":["Física"],"slots":[{"name":"Física","day":1,"start":480,"end":540}]}';
        case 'rename':
          rename = call.arguments as Map;
          return null;
        default:
          return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
      }
    });
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AlbumScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Materias'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Editar Física'));
    await tester.tap(find.byTooltip('Editar Física'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Física II');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(rename!['old'], 'Física');
    expect(rename!['name'], 'Física II');
    final settings = jsonDecode(rename!['settings'] as String);
    expect(settings['names'], ['Física II']);
    expect(settings['slots'][0]['name'], 'Física II');
    expect(find.text('Física II'), findsOneWidget);
    await tester.tap(find.text('Física II'));
    await tester.pumpAndSettle();
    expect(find.text('08:00 – 09:00'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Horario'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Física II, Lunes, 08:00 a 09:00'), findsOneWidget);
    expect(find.text('Lun'), findsOneWidget);
    expect(find.text('Dom'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('24:00'), findsOneWidget);
    await tester.tap(find.byTooltip('Agregar'));
    await tester.pumpAndSettle();
    expect(find.text('Crear clase manual'), findsOneWidget);
    await tester.tap(find.text('Importar horario del Tec'));
    await tester.pumpAndSettle();
    expect(find.text('Revisar horario'), findsOneWidget);
    expect(find.text('Servicio comunitario'), findsOneWidget);
    expect(find.textContaining('Sin horario confirmado'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Servicio comunitario'), findsNothing);
    messenger.setMockMethodCallHandler(platformChannel, null);
  });
}
