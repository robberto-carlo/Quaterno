import 'package:flutter_test/flutter_test.dart';
import 'package:margen/agenda.dart';

void main() {
  final slots = [
    {'day': 1, 'start': 480, 'end': 540, 'name': 'Física'},
  ];
  test('inicio incluido y final excluido', () {
    expect(course(DateTime(2026, 1, 5, 8), slots), 'Física');
    expect(course(DateTime(2026, 1, 5, 9), slots), '');
    expect(course(DateTime(2026, 1, 6, 8), slots), '');
  });
  test('solapamiento no fuerza una materia', () {
    expect(
      course(DateTime(2026, 1, 5, 8, 20), [
        ...slots,
        {...slots.first, 'name': 'Arte'},
      ]),
      '',
    );
  });
  test('hora local', () => expect(hour(539), '08:59'));
}
