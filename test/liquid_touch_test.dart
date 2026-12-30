import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:maviq/core/widgets/glass.dart';
import 'package:maviq/core/widgets/liquid_touch.dart';
import 'package:maviq/core/widgets/system_glass.dart';

void main() {
  const box = Key('box');
  Rect rect(WidgetTester t) => t.getRect(find.byKey(box));
  Widget app(Widget child, {bool still = false}) => MaterialApp(
    builder: (context, page) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: page!,
    ),
    home: Material(child: child),
  );
  Widget liquid() => const Center(
    child: LiquidTouch(
      child: ColoredBox(key: box, color: Colors.red, child: SizedBox(width: 200, height: 60)),
    ),
  );

  Future<void> run(WidgetTester t) async {
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('grows, stretches towards the finger and settles exactly', (t) async {
    await t.pumpWidget(app(liquid()));
    final rest = rect(t);
    final g = await t.startGesture(rest.center);
    await run(t);
    expect(rect(t).width, closeTo(212, 0.5));
    await g.moveBy(const Offset(120, 0));
    await run(t);
    expect(rect(t).width, greaterThan(215));
    expect(rect(t).height, lessThan(63));
    expect(rect(t).center.dx, greaterThan(rest.center.dx + 5));
    await g.up();
    await t.pumpAndSettle();
    expect(rect(t), rest);
  });

  testWidgets('keeps still when animations are off', (t) async {
    await t.pumpWidget(app(liquid(), still: true));
    final rest = rect(t);
    final g = await t.startGesture(rest.center);
    await run(t);
    expect(rect(t), rest);
    await g.up();
  });

  testWidgets('a scrolling list lets go of the card, and a tap still counts', (t) async {
    var taps = 0;
    await t.pumpWidget(
      app(
        ListView(
          children: [
            Glass(
              shape: const StadiumBorder(),
              onTap: () => taps++,
              child: const SizedBox(key: box, height: 80),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    final width = rect(t).width;
    await t.tap(find.byKey(box));
    await t.pumpAndSettle();
    expect(taps, 1);
    expect(rect(t).width, width);
    final g = await t.startGesture(rect(t).center);
    await run(t);
    expect(rect(t).width, greaterThan(width + 5));
    for (var i = 0; i < 4; i++) {
      await g.moveBy(const Offset(0, -12));
    }
    await run(t);
    expect(rect(t).width, closeTo(width, 0.5));
    await g.up();
    await t.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets("the phone's glass makes way for a dialog", (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (_) async => null);
    SystemGlass.instance.value = true;
    addTearDown(() => SystemGlass.instance.value = false);
    await t.pumpWidget(
      app(
        const Center(
          child: Frost(
            system: true,
            shape: StadiumBorder(),
            child: SizedBox(key: box, width: 200, height: 60),
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.byType(SystemGlassView), findsOneWidget);
    final context = t.element(find.byKey(box));
    showDialog<void>(context: context, builder: (_) => const Text('hi'));
    await t.pumpAndSettle();
    expect(find.byType(SystemGlassView), findsNothing);
    Navigator.of(context).pop();
    await t.pumpAndSettle();
    expect(find.byType(SystemGlassView), findsOneWidget);
  });
}
