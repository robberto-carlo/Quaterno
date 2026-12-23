import 'package:flutter_test/flutter_test.dart';
import 'package:quaterno/models/class_slot.dart';
import 'package:quaterno/utils/date_time.dart';

void main() {
  final slots = [
    {'day': 1, 'start': 480, 'end': 540, 'name': 'Física'},
  ];
  test('a class includes its start time and excludes its end', () {
    expect(subjectAt(DateTime(2026, 1, 5, 8), slots), 'Física');
    expect(subjectAt(DateTime(2026, 1, 5, 9), slots), '');
    expect(subjectAt(DateTime(2026, 1, 6, 8), slots), '');
  });
  test('overlapping classes do not pick a subject', () {
    expect(
      subjectAt(DateTime(2026, 1, 5, 8, 20), [
        ...slots,
        {...slots.first, 'name': 'Arte'},
      ]),
      '',
    );
  });
  test(
    'minutes are shown as a clock time',
    () => expect(formatTime(539), '08:59'),
  );
}
