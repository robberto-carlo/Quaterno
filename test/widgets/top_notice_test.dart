import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaterno/theme/app_theme.dart';
import 'package:quaterno/widgets/top_notice.dart';
import '../helpers/test_environment.dart';

void main() {
  const long = 'No se reconoció el horario. Elige el PDF de IRIS o MiTec.';

  var taps = 0;

  Future<BuildContext> pumpHost(WidgetTester tester, {double scale = 1}) async {
    late BuildContext host;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) {
            host = context;
            return Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: TextButton(
                  onPressed: () => taps++,
                  child: const Text('Debajo'),
                ),
              ),
            );
          },
        ),
      ),
    );
    return host;
  }

  testWidgets('a notice stays at the top and leaves on its own', (
    tester,
  ) async {
    await setScreenSize(tester, const Size(320, 700));
    for (final scale in [1.0, 2.0]) {
      final host = await pumpHost(tester, scale: scale);
      showTopNotice(host, long, kind: NoticeKind.error);
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byKey(const ValueKey('top-notice')));
      expect(box.top, lessThan(20));
      final before = taps;
      await tester.tapAt(tester.getCenter(find.text('Debajo')));
      expect(taps, before + 1);
      expect(box.bottom, lessThan(700));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text(long), findsNothing);
    }
  });

  testWidgets('swiping up closes it, undo runs once, a new one replaces it', (
    tester,
  ) async {
    final host = await pumpHost(tester);
    showTopNotice(host, 'Primero', onUndo: () {});
    await tester.pumpAndSettle();
    await tester.drag(find.text('Primero'), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(find.text('Primero'), findsNothing);

    var undone = 0;
    showTopNotice(host, 'Segundo');
    showTopNotice(host, 'Tercero', onUndo: () => undone++);
    await tester.pumpAndSettle();
    expect(find.text('Segundo'), findsNothing);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(undone, 1);
    expect(find.text('Tercero'), findsNothing);
  });
}
