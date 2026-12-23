import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaterno/models/class_slot.dart';
import 'package:quaterno/theme/app_theme.dart';
import 'package:quaterno/utils/date_time.dart';
import 'package:quaterno/widgets/week_calendar.dart';
import '../helpers/test_environment.dart';

void main() {
  test(
    'weekly summary counts unique scheduled subjects, not every meeting',
    () {
      expect(weeklyScheduleSummary([]), '0 materias · 0 sesiones semanales');
      expect(
        weeklyScheduleSummary([
          {'name': 'Física'},
        ]),
        '1 materia · 1 sesión semanal',
      );
      expect(
        weeklyScheduleSummary([
          {'name': 'Mate'},
          {'name': 'Mate'},
          {'name': 'Mate'},
          {'name': 'Física'},
        ]),
        '2 materias · 4 sesiones semanales',
      );
    },
  );

  test(
    'moving preserves duration, stays inside the day and follows every period',
    () {
      final a = <String, dynamic>{
        'day': 1,
        'name': 'Física',
        'start': 480,
        'end': 570,
      };
      final b = <String, dynamic>{
        'day': 2,
        'name': 'Cálculo',
        'start': 540,
        'end': 630,
      };
      expect(movedSlot(a, 7, 1350), {
        'day': 7,
        'name': 'Física',
        'start': 1350,
        'end': 1440,
      });
      expect(movedSlot(a, 7, 1400)?['end'], 1440);
      expect(movedSlot(a, 0, -20)?['start'], 0);
      expect(a['start'], 480);
      // Dates that only cover a Monday cannot hold a Tuesday class.
      expect(
        movedSlot(
          {...a, 'fromDate': '2026-08-10', 'toDate': '2026-08-10'},
          2,
          480,
        ),
        isNull,
      );

      final spring = {...a, 'fromDate': '2026-01-05', 'toDate': '2026-05-29'};
      final fall = {...a, 'fromDate': '2026-08-10', 'toDate': '2026-12-04'};
      final moved = moveSession(spring, 2, 540, [spring, fall, b])!;
      expect(moved.where((s) => s['name'] == 'Física'), [
        {...spring, 'day': 2, 'start': 540, 'end': 630},
        {...fall, 'day': 2, 'start': 540, 'end': 630},
      ]);
      expect(moved.contains(b), true);

      // Classes at the same hours share the column; others keep it whole.
      final c = {...b, 'name': 'Arte', 'start': 600, 'end': 660};
      final d = {...b, 'name': 'Inglés', 'start': 660, 'end': 720};
      final lanes = overlapLanes([a, b, c, d]);
      expect(
        [lanes[a], lanes[b], lanes[c], lanes[d]],
        [(0, 1), (0, 2), (1, 2), (0, 1)],
      );
    },
  );

  testWidgets(
    'narrow calendar scrolls into weekend while moving and reaches midnight',
    (tester) async {
      final slot = <String, dynamic>{
        'day': 1,
        'name': 'Física',
        'start': 480,
        'end': 540,
      };
      final moves = <(int, int)>[];
      await setScreenSize(tester, const Size(360, 720));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(dark: true),
          home: Scaffold(
            body: WeekCalendar(
              slots: [slot],
              names: ['Física'],
              editing: true,
              onOpen: (_) {},
              onAdd: (_, _) {},
              onMove: (_, day, start) => moves.add((day, start)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final initial = tester.getCenter(
        find.byKey(const ValueKey('slot-1-480-Física')),
      );
      final gesture = await tester.startGesture(initial);
      await gesture.moveTo(Offset(300, initial.dy));
      await tester.pump();
      await gesture.moveTo(Offset(349, initial.dy));
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(moves, [(7, 480)]);
      // The time ruler moves with the timeline, and can actually display both ends.
      await tester.dragFrom(const Offset(180, 350), const Offset(0, 900));
      await tester.pumpAndSettle();
      final top = tester.getCenter(find.text('00:00'));
      expect(top.dy, inInclusiveRange(38, 720));
      await tester.dragFrom(const Offset(180, 600), const Offset(0, -1500));
      await tester.pumpAndSettle();
      final bottom = tester.getCenter(find.text('24:00'));
      expect(bottom.dy, inInclusiveRange(38, 720));
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'direct time entry validates HH:mm and compact input including 24:00',
    () {
      expect(parseClassTime('08:30'), 510);
      expect(parseClassTime('830'), 510);
      expect(parseClassTime('0830'), 510);
      expect(parseClassTime('0:00'), 0);
      expect(parseClassTime('24:00'), isNull);
      expect(parseClassTime('24:00', allowEndOfDay: true), 1440);
      expect(parseClassTime('24:01', allowEndOfDay: true), isNull);
      expect(parseClassTime('08:60'), isNull);
      expect(parseClassTime('8:'), isNull);
      expect(parseClassTime('99:00'), isNull);
    },
  );

  test('next session respects the hour and the class dates', () {
    // 2026-12-23 is a Wednesday.
    final slot = <String, dynamic>{'day': 3, 'start': 540, 'end': 600};
    DateTime? next(Slot s, int h) => nextSession(s, DateTime(2026, 12, 23, h));
    expect(next(slot, 8), DateTime(2026, 12, 23));
    expect(next(slot, 9), DateTime(2026, 12, 23));
    expect(next(slot, 10), DateTime(2026, 12, 30));
    expect(next({...slot, 'toDate': '2026-12-25'}, 10), isNull);
    expect(
      next({...slot, 'fromDate': '2027-01-07'}, 10),
      DateTime(2027, 1, 13),
    );
    expect(durationLabel(90), '1 h 30 min');
    expect(durationLabel(60), '1 h');
    expect(durationLabel(45), '45 min');
  });

  testWidgets('the current time line advances every minute, only this week', (
    tester,
  ) async {
    // A Thursday, 18:13:40.
    var now = DateTime(2026, 9, 10, 18, 13, 40);
    Widget app(DateTime week) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: WeekCalendar(
          slots: const [],
          names: const [],
          weekStart: week,
          editing: false,
          clock: () => now,
          onOpen: (_) {},
          onAdd: (_, _) {},
          onMove: (_, _, _) {},
        ),
      ),
    );
    await tester.pumpWidget(app(mondayOf(now)));
    final line = find.byKey(const ValueKey('now-line'));
    Positioned place() => tester.widget<Positioned>(line);
    final before = place();
    expect(before.left! / before.width!, closeTo(3, .001));
    expect(before.top! + before.height! / 2, closeTo((18 + 13 / 60) * 52, .01));

    now = DateTime(2026, 9, 10, 18, 14);
    await tester.pump(const Duration(seconds: 20));
    expect(place().top! - before.top!, closeTo(52 / 60, .01));

    // Midnight moves it to the next day.
    now = DateTime(2026, 9, 11);
    await tester.pump(const Duration(seconds: 60));
    expect(place().left! / place().width!, closeTo(4, .001));

    await tester.pumpWidget(app(DateTime(2026, 9, 14)));
    expect(line, findsNothing);
  });
}
