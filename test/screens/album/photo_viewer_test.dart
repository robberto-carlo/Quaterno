import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';
import 'package:margen/widgets/photo_image.dart';
import 'package:margen/widgets/swipeable_photo.dart';

void main() {
  testWidgets(
    'viewer swipes, retags and hides the shown photo without leaving',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final tags = <String, String?>{
        'a': 'Álgebra',
        'b': 'Física',
        'c': 'Cálculo',
      };
      final writes = <Map>[];
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        if (call.method == 'settings') {
          return '{"names":["Álgebra","Física","Cálculo"],"slots":[]}';
        }
        if (call.method == 'image') return null;
        if (call.method == 'tag') {
          final change = Map.from(call.arguments as Map);
          writes.add(change);
          tags[change['id'] as String] = change['tag'] as String?;
          return null;
        }
        return {
          'access': 2,
          'errors': 0,
          'remaining': 0,
          'items': [
            for (final id in ['a', 'b', 'c'])
              if (tags[id] != '!')
                {
                  'id': id,
                  'src': id,
                  'state': 2,
                  'time': DateTime(
                    2026,
                    12,
                    23,
                    10,
                    3 - ['a', 'b', 'c'].indexOf(id),
                  ).millisecondsSinceEpoch,
                  'fixed': tags[id] != null,
                  'tag': tags[id] ?? '',
                },
          ],
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(platformChannel, null),
      );
      await tester.binding.setSurfaceSize(const Size(390, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: AlbumScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Álgebra').first);
      await tester.pumpAndSettle();
      expect(find.text('1 de 3'), findsOneWidget);
      expect(find.byTooltip('Foto anterior'), findsOneWidget);
      final viewer = find.byType(SwipeablePhoto);
      final back = find.byTooltip('Foto anterior');
      final next = find.byTooltip('Foto siguiente');
      final imageBounds = tester.getRect(viewer);
      expect(tester.getCenter(back).dy, closeTo(imageBounds.center.dy, 1));
      expect(tester.getCenter(next).dy, closeTo(imageBounds.center.dy, 1));
      expect(tester.getCenter(back).dx, lessThan(imageBounds.center.dx));
      expect(tester.getCenter(next).dx, greaterThan(imageBounds.center.dx));
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('2 de 3'), findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('1 de 3'), findsOneWidget);
      await tester.drag(viewer, const Offset(-190, 0));
      await tester.pumpAndSettle();
      expect(find.text('2 de 3'), findsOneWidget);
      expect(find.text('Física'), findsOneWidget);
      await tester.drag(viewer, const Offset(190, 0));
      await tester.pumpAndSettle();
      expect(find.text('1 de 3'), findsOneWidget);
      final bounds = tester.getRect(viewer);
      await tester.tapAt(
        Offset(bounds.left + bounds.width * .75, bounds.center.dy),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 de 3'), findsOneWidget);
      await tester.tapAt(
        Offset(bounds.left + bounds.width * .75, bounds.center.dy),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 de 3'), findsOneWidget);
      await tester.tapAt(
        Offset(bounds.left + bounds.width * .75, bounds.center.dy),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 de 3'), findsOneWidget);
      await tester.tapAt(
        Offset(bounds.left + bounds.width * .25, bounds.center.dy),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 de 3'), findsOneWidget);

      await tester.tap(find.text('Cambiar materia'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Álgebra'));
      await tester.pumpAndSettle();
      expect(writes.last, {'id': 'b', 'tag': 'Álgebra'});
      expect(find.text('Apunte original'), findsOneWidget);
      expect(find.text('2 de 3'), findsOneWidget);

      await tester.tap(find.text('Ocultar de Quaterno'));
      await tester.pumpAndSettle();
      expect(writes.last, {'id': 'b', 'tag': '!'});
      expect(find.text('Apunte original'), findsOneWidget);
      expect(find.text('2 de 2'), findsOneWidget);
      expect(find.text('Cálculo'), findsOneWidget);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(writes.last, {'id': 'b', 'tag': 'Álgebra'});
      expect(find.text('3 de 3'), findsOneWidget);
      await tester.drag(viewer, const Offset(190, 0));
      await tester.pumpAndSettle();
      expect(find.text('2 de 3'), findsOneWidget);
      expect(find.text('Álgebra'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pinch zoom and vertical pan do not change photo', (
    tester,
  ) async {
    var changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SwipeablePhoto(
            onPrevious: () => changes++,
            onNext: () => changes++,
            child: const SizedBox.expand(child: ColoredBox(color: Colors.blue)),
          ),
        ),
      ),
    );
    final viewer = find.byType(SwipeablePhoto);
    await tester.drag(viewer, const Offset(0, 140));
    await tester.pumpAndSettle();
    expect(changes, 0);
    final center = tester.getCenter(viewer);
    final first = await tester.startGesture(
      center - const Offset(30, 0),
      pointer: 1,
    );
    final second = await tester.startGesture(
      center + const Offset(30, 0),
      pointer: 2,
    );
    await first.moveTo(center - const Offset(90, 0));
    await second.moveTo(center + const Offset(90, 0));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(changes, 0);
    await tester.drag(viewer, const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(changes, 0);
    final bounds = tester.getRect(viewer);
    await tester.tapAt(
      Offset(bounds.left + bounds.width * .75, bounds.center.dy),
    );
    await tester.pumpAndSettle();
    expect(changes, 0);
  });

  for (final config in [
    (const Size(320, 640), 1.0),
    (const Size(390, 850), 1.3),
    (const Size(600, 960), 1.0),
    (const Size(850, 390), 1.0),
    (const Size(320, 640), 2.0),
  ]) {
    testWidgets('viewer adapts to ${config.$1} at text scale ${config.$2}', (
      tester,
    ) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        if (call.method == 'settings') {
          return '{"names":["Álgebra","Física"],"slots":[]}';
        }
        if (call.method == 'image') return null;
        return {
          'access': 2,
          'errors': 0,
          'remaining': 0,
          'items': [
            for (final entry in [
              ('first', 'Álgebra', 2),
              ('second', 'Física', 1),
            ])
              {
                'id': entry.$1,
                'src': entry.$1,
                'state': 2,
                'time': DateTime(
                  2026,
                  12,
                  23,
                  10,
                  entry.$3,
                ).millisecondsSinceEpoch,
                'fixed': true,
                'tag': entry.$2,
              },
          ],
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(platformChannel, null),
      );
      await tester.binding.setSurfaceSize(config.$1);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(config.$2)),
            child: child!,
          ),
          home: const AlbumScreen(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(PhotoImage).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PhotoImage).first);
      await tester.pumpAndSettle();
      expect(find.byType(SwipeablePhoto), findsOneWidget);
      expect(
        tester.getSize(find.byType(SwipeablePhoto)).height,
        greaterThan(0),
      );
      expect(find.text('1 de 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Foto siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('2 de 2'), findsOneWidget);
      expect(find.text('Física'), findsOneWidget);
      await tester.ensureVisible(find.text('Cambiar materia'));
      expect(tester.takeException(), isNull);
    });
  }
}
