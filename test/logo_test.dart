import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:maviq/core/widgets/logo.dart';

void main() {
  /// 1 facing the front, -1 the back.
  double facing(WidgetTester tester) => tester.widget<Transform>(find.descendant(of: find.byType(LiveLogo), matching: find.byType(Transform))).transform.entry(0, 0);

  Future<void> show(WidgetTester tester, {bool still = false, bool visible = true}) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Directionality(textDirection: TextDirection.ltr, child: TickerMode(enabled: visible, child: const LiveLogo())),
    ),
  );

  testWidgets('the logo keeps turning, and rests while it is hidden', (tester) async {
    await show(tester);
    for (var round = 0; round < 3; round++) {
      var lowest = 1.0;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (facing(tester) < lowest) lowest = facing(tester);
      }
      expect(lowest, lessThan(-0.8));
    }
    await tester.pump(const Duration(seconds: 3));
    await show(tester, visible: false);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
      expect(facing(tester), closeTo(1, 0.001));
    }
  });

  testWidgets('it stays still when the phone removes animations', (tester) async {
    await show(tester, still: true);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 700));
      expect(facing(tester), closeTo(1, 0.001));
    }
  });
}
