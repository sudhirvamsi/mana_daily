import 'package:flutter_test/flutter_test.dart';
import 'package:mana_daily/app.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  Future<TestEnv> start(WidgetTester tester, {Size size = const Size(400, 900), double text = 1, bool biometrics = false, bool asked = true}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final env = (await tester.runAsync(() => createEnv(prefs: {'messages_asked': asked}, noIsolate: true)))!;
    addTearDown(env.close);
    (env.services.lock.device as FakeDevice)
      ..biometrics = biometrics
      ..answer = true;
    await tester.pumpWidget(ManaDailyApp(services: env.services, showSplash: false));
    await tester.pumpAndSettle();
    return env;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label).last);
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String pin) async {
    for (final d in pin.split('')) {
      await tester.tap(find.text(d).hitTestable().last);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('a new user gives a name, a PIN and a fingerprint, once', (tester) async {
    final env = await start(tester, biometrics: true);
    await tap(tester, 'Continue');
    expect(find.text('Enter your name'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  Asha ');
    await tap(tester, 'Continue');
    await tap(tester, 'Set a PIN');
    await type(tester, '4826');
    await type(tester, '4826');
    expect(env.services.lock.enabled, isTrue);
    expect(env.services.settings.welcomed, isFalse);
    await tap(tester, 'Use fingerprint or face');
    expect(env.services.lock.biometrics, isTrue);
    expect(find.text('Asha'), findsOneWidget);
    expect(env.services.settings.welcomed, isTrue);
  });

  testWidgets('the app itself asks to read bank messages, once, and keeps a card until allowed', (tester) async {
    final env = await start(tester, asked: false);
    await tester.enterText(find.byType(TextField), 'Asha');
    await tap(tester, 'Continue');
    await tap(tester, 'Not now');
    // Reading the inbox folder is real file work, one step per turn.
    for (var i = 0; i < 20 && find.text('I agree').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pumpAndSettle();
    }
    expect(find.text('I agree'), findsOneWidget);
    await tap(tester, 'Cancel');
    expect(env.inbox.now.on, isFalse);
    expect(env.inbox.opened, 0);
    expect(env.services.settings.messagesAsked, isTrue);
    await tap(tester, 'Turn on bank messages');
    await tap(tester, 'I agree');
    expect(env.inbox.now.on, isTrue);
    expect(env.inbox.opened, 1);
    expect(find.text('One step left: allow access'), findsOneWidget);
  });

  testWidgets('without a fingerprint on the phone the PIN is the last step', (tester) async {
    final env = await start(tester);
    await tester.enterText(find.byType(TextField), 'Asha');
    await tap(tester, 'Continue');
    await tap(tester, 'Set a PIN');
    await type(tester, '4826');
    await type(tester, '4826');
    expect(find.text('Add expense'), findsOneWidget);
    expect(env.services.lock.biometrics, isFalse);
  });

  testWidgets('back returns to the name, and the PIN can wait; fits a small phone with large text', (tester) async {
    final env = await start(tester, size: const Size(320, 600), text: 1.5);
    await tester.enterText(find.byType(TextField), 'Asha');
    await tap(tester, 'Continue');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('What should we call you?'), findsOneWidget);
    await tap(tester, 'Continue');
    await tap(tester, 'Not now');
    expect(env.services.lock.enabled, isFalse);
    expect(env.services.settings.welcomed, isTrue);
    expect(tester.takeException(), isNull);
  });
}
