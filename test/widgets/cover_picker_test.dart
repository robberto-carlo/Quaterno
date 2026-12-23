import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/models/cover_style.dart';
import 'package:margen/models/subject_art.dart';
import 'package:margen/screens/album/album_screen.dart';
import 'package:margen/services/platform_channel.dart';
import 'package:margen/theme/app_theme.dart';
import 'package:margen/widgets/cover_picker.dart';
import 'package:margen/widgets/notebook_cover.dart';

void main() {
  testWidgets('automatic photo fills its cover without a notebook inset', (
    tester,
  ) async {
    const key = ValueKey('cover-photo');
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 160,
            child: NotebookCover(
              '',
              photo: ColoredBox(key: key, color: Colors.blue),
            ),
          ),
        ),
      ),
    );
    final size = tester.getSize(find.byKey(key));
    expect(size.width, 160);
    expect(size.height, closeTo(160 / 1.16 - 5, .01));
  });

  test('cover style validates and round trips without affecting defaults', () {
    expect(artNames.keys, unorderedEquals(SubjectArt.values));
    expect(colorNames.length, coverColors.length);
    expect(artNames[SubjectArt.sports], 'Deportes');
    expect(artNames[SubjectArt.geography], 'Geografía');
    final style = CoverStyle.fromJson({'color': 5, 'art': 'chemistry'});
    expect(style.colorIndex, 5);
    expect(style.art, SubjectArt.chemistry);
    expect(style.toJson(), {'color': 5, 'art': 'chemistry'});
    expect(
      CoverStyle.fromJson({'color': -1, 'art': 'bad', 'photo': '@@@'}).toJson(),
      isEmpty,
    );
    expect(coverColorsFor('Mate', index: 4), coverColors[0]);
    expect(coverColorsFor('Mate', index: 4, style: style), coverColors[5]);
  });

  testWidgets(
    'create, customize, rename and restore a subject without losing its schedule',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Map settings = {
        'names': ['Física'],
        'slots': [
          {'name': 'Física', 'day': 1, 'start': 480, 'end': 540},
        ],
      };
      int photoRequests = 0;
      final photo = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        if (call.method == 'settings') return jsonEncode(settings);
        if (call.method == 'save') {
          settings = jsonDecode(call.arguments);
          return null;
        }
        if (call.method == 'rename') {
          settings = jsonDecode(call.arguments['settings']);
          return null;
        }
        if (call.method == 'pickCover') {
          photoRequests++;
          return photo;
        }
        return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(platformChannel, null),
      );
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(dark: true),
          home: const AlbumScreen(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Materias'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Editar Física'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('choose-cover')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cover-color-5')));
      await tester.pumpAndSettle();
      final art = find.byKey(const ValueKey('cover-art-chemistry'));
      await tester.ensureVisible(art);
      await tester.tap(art);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Usar portada'));
      await tester.tap(find.text('Usar portada'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(settings['covers']['Física'], {'color': 5, 'art': 'chemistry'});
      expect(settings['slots'][0]['name'], 'Física');
      await tester.tap(find.byTooltip('Editar Física'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('choose-cover')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('own-cover-photo')));
      await tester.tap(find.byKey(const ValueKey('own-cover-photo')));
      await tester.pumpAndSettle();
      expect(photoRequests, 1);
      await tester.ensureVisible(find.text('Listo'));
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('subject-name')),
        'Física II',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(settings['covers'].containsKey('Física'), false);
      expect(settings['covers']['Física II']['photo'], base64Encode(photo));
      expect(settings['covers']['Física II']['color'], 5);
      expect(settings['slots'][0]['name'], 'Física II');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Materias'));
      await tester.pumpAndSettle();
      final cover = tester.widget<NotebookCover>(
        find.byType(NotebookCover).first,
      );
      expect(cover.style?.photo, photo);
      expect(cover.style?.colorIndex, 5);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('create a subject with a chosen cover and cancel a later edit', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Map setting = {'names': [], 'slots': []};
    int saves = 0;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      if (call.method == 'settings') return jsonEncode(setting);
      if (call.method == 'save') {
        saves++;
        setting = jsonDecode(call.arguments);
        return null;
      }
      return {'access': 2, 'items': [], 'errors': 0, 'remaining': 0};
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const AlbumScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Materias'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nueva materia'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('subject-name')), 'Arte');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('choose-cover')));
    await tester.tap(find.byKey(const ValueKey('choose-cover')));
    await tester.pumpAndSettle();
    final art = find.byKey(const ValueKey('cover-art-art'));
    await tester.ensureVisible(art);
    await tester.tap(art);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Usar portada'));
    await tester.tap(find.text('Usar portada'));
    await tester.pumpAndSettle();
    expect(saves, 0);
    await tester.ensureVisible(find.text('Crear materia'));
    await tester.tap(find.text('Crear materia'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(setting['covers']['Arte']['art'], 'art');
    await tester.tap(find.byTooltip('Editar Arte'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-cover')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cover-color-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(setting['covers']['Arte']['color'], 0);
  });
}
