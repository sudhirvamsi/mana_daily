import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mana_daily/app.dart';
import 'package:mana_daily/shared/services/app_lock.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

void main() {
  setUpAll(initializeDateFormatting);

  group('rules', () {
    late DateTime now;
    late SharedPreferences prefs;
    late AppLock lock;
    AppLock make() => AppLock(prefs, device: FakeDevice(), now: () => now, inline: true);
    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      now = DateTime(2026, 1, 1, 9);
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      lock = make();
    });

    test('off until a PIN is set, locked on the next start', () async {
      expect((lock.enabled, lock.state), (false, AppLockState.open));
      await lock.setPin('4826');
      expect(lock.state, AppLockState.open, reason: 'setting a PIN must not lock you out at once');
      expect(make().state, AppLockState.locked);
    });

    test('the PIN itself is never stored', () async {
      await lock.setPin('482615');
      expect([for (final k in prefs.getKeys()) '${prefs.get(k)}'].where((v) => v.contains('482615')), isEmpty);
      expect(await lock.verify('482615'), isTrue);
      expect(await lock.verify('482616'), isFalse);
    });

    test('real hashing works off the main thread', () async {
      final real = AppLock(prefs, device: FakeDevice());
      await real.setPin('9035');
      expect((await real.verify('9035'), await real.verify('9034')), (true, false));
    });

    test('five wrong tries force a wait that survives a restart and grows', () async {
      await lock.setPin('4826');
      for (var i = 0; i < 5; i++) {
        expect(await lock.verify('0000'), isFalse);
      }
      expect(lock.waitLeft, const Duration(seconds: 30));
      expect(await make().verify('4826'), isFalse, reason: 'even the right PIN waits');
      now = now.add(const Duration(seconds: 31));
      expect(await lock.verify('0000'), isFalse);
      expect(lock.waitLeft, const Duration(seconds: 60));
      now = now.add(const Duration(seconds: 61));
      expect(await lock.verify('4826'), isTrue);
      expect(lock.triesLeft, 5);
    });

    test('locks at once, or after the chosen delay', () async {
      await lock.setPin('4826');
      lock.onBackground();
      expect(lock.state, AppLockState.locked);
      lock.open();
      await lock.setDelay(1);
      lock.onBackground();
      expect(lock.state, AppLockState.covered);
      now = now.add(const Duration(seconds: 30));
      lock.onForeground();
      expect(lock.state, AppLockState.open);
      lock.onBackground();
      now = now.add(const Duration(minutes: 2));
      lock.onForeground();
      expect(lock.state, AppLockState.locked);
    });

    test('easy PINs are refused', () {
      expect(['1111', '1234', '9876', '000000', '123456'].every(AppLock.tooSimple), isTrue);
      expect(['4826', '1123', '2468'].any(AppLock.tooSimple), isFalse);
    });

    test('turning it off removes every trace', () async {
      await lock.setPin('4826');
      await lock.disable();
      expect(prefs.getKeys().where((k) => k.startsWith('lock_')), isEmpty);
    });
  });

  testWidgets('set a PIN, get locked, back does not open it, then unlock', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final env = (await tester.runAsync(() => createEnv(noIsolate: true)))!;
    addTearDown(env.close);
    var closed = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'SystemNavigator.pop') closed++;
      return null;
    });
    await tester.pumpWidget(ManaDailyApp(services: env.services, showSplash: false));
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> type(String pin) async {
      for (final d in pin.split('')) {
        await tester.tap(find.text(d).hitTestable().last);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await settle();
    }

    await settle();
    await tester.tap(find.text('Settings').hitTestable().last);
    await settle();
    await tester.ensureVisible(find.text('App lock'));
    await tester.pump();
    await tester.tap(find.text('App lock'));
    await settle();
    await tester.tap(find.text('Lock with a PIN'));
    await settle();
    await type('1234');
    expect(find.text('That PIN is too easy to guess. Choose another.'), findsOneWidget);
    await type('4826');
    await type('4825');
    expect(find.text('The two PINs do not match'), findsOneWidget);
    await type('4826');
    expect(env.services.lock.enabled, isTrue);
    expect(env.services.settings.export().keys.where((k) => k.startsWith('lock')), isEmpty);

    env.services.lock.onBackground();
    await settle();
    expect(find.text('Enter your PIN').hitTestable(), findsOneWidget);
    expect(find.text('Change PIN').hitTestable(), findsNothing);
    await tester.binding.handlePopRoute();
    await settle();
    expect(closed, 1);
    expect(env.services.lock.state, AppLockState.locked);

    await type('1111');
    expect(find.text('Wrong PIN. 4 tries left'), findsOneWidget);
    await type('4826');
    expect(find.text('Change PIN').hitTestable(), findsOneWidget, reason: 'back exactly where you were');

    // Forgotten PIN: the phone's own lock lets the owner choose a new one.
    env.services.lock.onBackground();
    await settle();
    await tester.tap(find.text('Forgot PIN?'));
    await settle();
    expect(find.text('Enter your PIN'), findsOneWidget, reason: 'refused by the phone');
    (env.services.lock.device as FakeDevice).answer = true;
    await tester.tap(find.text('Forgot PIN?'));
    await settle();
    await type('7391');
    await type('7391');
    expect(env.services.lock.state, AppLockState.open);
    expect(await env.services.lock.verify('7391'), isTrue);
    expect(tester.takeException(), isNull);
  });
}
