import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/design.dart';
import 'package:margen/subject_art.dart';

void main() {
  test('subject visuals recognize Spanish names and fallback', () {
    expect(subjectArt('Física'), SubjectArt.physics);
    expect(subjectArt('Cálculo'), SubjectArt.calculus);
    expect(subjectArt('Álgebra lineal'), SubjectArt.algebra);
    expect(subjectArt('Inglés'), SubjectArt.language);
    expect(subjectArt('Programación'), SubjectArt.code);
    expect(subjectArt('Dibujo'), SubjectArt.general);
    expect(subjectArt('Educación física'), SubjectArt.sports);
    expect(subjectArt('Geografía'), SubjectArt.geography);
    expect(subjectArt('Fotografía'), SubjectArt.photography);
    expect(subjectArt('Estadística'), SubjectArt.statistics);
    expect(subjectArt('Química'), SubjectArt.chemistry);
    expect(subjectArt('Robótica'), SubjectArt.robotics);
  });

  testWidgets('illustrated cover renders in narrow layouts', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: margenTheme(),
        home: const Scaffold(
          body: Row(
            children: [
              Expanded(child: NotebookCover('Física', colorIndex: 0)),
              Expanded(child: NotebookCover('Cálculo', colorIndex: 1)),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(NotebookCover), findsNWidgets(2));
  });
}
