import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaterno/theme/app_theme.dart';
import 'package:quaterno/widgets/schedule_time_picker.dart';

void main() {
  testWidgets(
    'hour wheel reaches 24:00 only for end; confirms exact selection',
    (tester) async {
      int? value;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(dark: true),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  value = await showModalBottomSheet<int>(
                    context: context,
                    builder: (_) => const ScheduleTimePicker(
                      label: 'Hora de fin',
                      initial: 23 * 60 + 15,
                      allowEndOfDay: true,
                    ),
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      final hours = find.byType(CupertinoPicker).first;
      await tester.drag(hours, const Offset(0, -47));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Elegir hora'));
      await tester.pumpAndSettle();
      expect(value, 1440);
      expect(tester.takeException(), isNull);
    },
  );
}
