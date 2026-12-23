import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaterno/theme/app_theme.dart';
import 'package:quaterno/widgets/bottom_dock.dart';

void main() {
  testWidgets(
    'dock press highlights a small circle, not the entire clickable cell',
    (tester) async {
      int? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(dark: true),
          home: Scaffold(
            bottomNavigationBar: BottomDock(
              selected: 0,
              onSelect: (i) => selected = i,
            ),
          ),
        ),
      );
      final icon = find.byIcon(Icons.home_rounded);
      final circle = find.byKey(
        ValueKey('dock-feedback-${Icons.home_rounded.codePoint}'),
      );
      expect(tester.getSize(circle), const Size(32, 32));
      final center = tester.getCenter(icon);
      final gesture = await tester.startGesture(center + const Offset(-55, 0));
      await tester.pump(const Duration(milliseconds: 150));
      final decoration =
          tester.widget<Container>(circle).decoration as BoxDecoration;
      expect(decoration.shape, BoxShape.circle);
      expect(decoration.color, isNot(Colors.transparent));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 100));
      expect(selected, 0);
      expect(
        (tester.widget<Container>(circle).decoration as BoxDecoration).color!.a,
        greaterThan(.3),
      );
      await tester.pumpAndSettle();
      final idle = tester.widget<Container>(circle).decoration as BoxDecoration;
      expect(idle.color!.a, 0);
    },
  );
}
