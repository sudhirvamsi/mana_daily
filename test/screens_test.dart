import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:maviq/app.dart';
import 'package:maviq/features/splash/splash_screen.dart';
import 'package:maviq/core/l10n/l10n.dart';
import 'package:maviq/core/utils/dates.dart';
import 'package:maviq/features/accounts/accounts_screen.dart';
import 'package:maviq/features/accounts/bank_account.dart';
import 'package:maviq/features/birthdays/birthday.dart';
import 'package:maviq/features/budgets/budget.dart';
import 'package:maviq/features/detection/inbox.dart';
import 'package:maviq/features/expenses/money_transaction.dart';
import 'package:maviq/features/health_notes/health_note.dart';
import 'package:maviq/features/home/home_page.dart';
import 'package:maviq/features/home/tool_widgets.dart';
import 'package:maviq/features/home/tools.dart';
import 'package:maviq/features/loans/loan.dart';
import 'package:maviq/features/loans/loans_screen.dart';
import 'package:maviq/features/lock/app_lock_screen.dart';
import 'package:maviq/features/medicine/medicine.dart';
import 'package:maviq/features/notes/note.dart';
import 'package:maviq/features/payments/due_payment.dart';
import 'package:maviq/features/savings/savings_goal.dart';
import 'package:maviq/features/savings/savings_screen.dart';
import 'package:maviq/features/settings/about_screens.dart';
import 'package:maviq/features/settings/backup_screen.dart';
import 'package:maviq/features/settings/notification_settings_screen.dart';
import 'package:maviq/features/shopping/shopping_item.dart';
import 'package:maviq/features/todo/todo_task.dart';
import 'package:maviq/features/walking/step_repository.dart';
import 'package:maviq/features/walking/walk_report_screen.dart';
import 'package:maviq/features/walking/walk_screen.dart';
import 'package:maviq/features/weight/weight_log.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Blank map squares instead of downloads.
class _NoTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(TileProvider.transparentImage);
}

Future<void> seed(TestEnv env) async {
  final s = env.services, now = DateTime.now(), today = dateOnly(now);
  await s.notes.save(Note(title: 'A fairly long note title that must not overflow', body: 'Body ' * 30, category: 'Family', pinned: true, createdAt: now, updatedAt: now));
  await s.shopping.save(ShoppingItem(name: 'Basmati rice premium quality', quantity: 25, unit: 'kg', price: 1234567, createdAt: now));
  await s.todos.save(TodoTask(title: 'Pay the electricity bill', details: 'Before noon', dueAt: now.add(const Duration(hours: 3)), remind: true, priority: Priority.high, createdAt: now));
  await s.birthdays.save(Birthday(name: 'Venkata Lakshmi Narasimha', date: DateTime(1990, now.month, now.day)));
  await s.medicines.save(Medicine(name: 'Paracetamol', dosage: '1 tablet after food', times: const [480, 840, 1260], start: today));
  await s.medicines.mark(s.medicines.dosesOn(today).first, DoseStatus.taken);
  await s.accounts.save(BankAccount(bank: 'State Bank of India', lastDigits: '1234', balance: 123456789000, balanceAt: now, fromBank: true, createdAt: now));
  await s.accounts.save(BankAccount(bank: 'A Rather Long Cooperative Bank Name', balance: -5000, balanceAt: now, createdAt: now));
  await s.accounts.save(BankAccount(bank: 'HDFC', createdAt: now));
  for (final text in const ['Your account XX1234 is debited with Rs. 5,000.', 'Available balance is Rs. 75,000.', 'EMI of Rs 3,150 for loan with Bajaj Finserv is due on 05/01/2027']) {
    await s.detection.paste(text);
  }
  env.inbox.now = InboxStatus(allowed: true, on: true, connected: false, smsApp: 'Messages', seen: now, hidden: now);
  await s.detection.configure(on: true);
  for (final (income, amount, category) in const [(true, 1234567890, 'Salary'), (false, 98765432, 'Entertainment'), (false, 5000, 'Food')]) {
    await s.transactions.save(MoneyTransaction(isIncome: income, amount: amount, category: category, method: 'Bank transfer', date: today, createdAt: now));
  }
  for (final (title, days, repeat) in const [
    ('Electricity bill', -4, PaymentRepeat.monthly),
    ('House rent', 0, PaymentRepeat.monthly),
    ('Health insurance premium', 5, PaymentRepeat.yearly),
    ('School fees', 40, PaymentRepeat.quarterly),
  ]) {
    await s.payments.save(DuePayment(title: title, description: 'Pay online', category: 'Electricity', amount: 1234500, dueDate: addDays(today, days), repeat: repeat, createdAt: now));
  }
  await s.payments.markPaid(s.payments.items.last, amount: 1234500, paidOn: today);
  await s.budgets.save(Budget(month: monthKey(now), amount: 100000000));
  final goal = await s.savings.save(SavingsGoal(name: 'New motorcycle', target: 15000000, targetDate: DateTime(now.year + 1, 1, 1), createdAt: now));
  await s.savings.contribute(Contribution(goalId: goal, amount: 5000000, date: today));
  final loan = await s.loans.save(Loan(name: 'Home loan', lender: 'State Bank', principal: 250000000, rate: 8.5, months: 240, emi: 2169558, start: DateTime(now.year - 1, now.month)));
  await s.loans.pay(LoanPayment(loanId: loan, amount: 2169558, date: today));
  await s.water.add(1500);
  await s.weights.save(WeightLog(date: addDays(today, -3), kg: 72));
  await s.weights.save(WeightLog(date: today, kg: 71.4));
  await s.healthNotes.save(HealthNote(date: today, title: 'Fever', symptoms: 'Headache', observations: 'Better by evening', severity: 2));
  await s.walking.addManual(today, 4321);
  await s.favorites.toggle('emi');
  await s.settings.addRecent('gst');
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    // The real font, so that overflow checks mean something.
    final font = FontLoader('GoogleSansFlex')..addFont(File('assets/fonts/GoogleSansFlex.ttf').readAsBytes().then(ByteData.sublistView));
    await font.load();
  });

  Future<TestEnv> start(WidgetTester tester, {Size size = const Size(400, 850), double text = 1, bool data = true, FakeSteps? steps, FakePlaces? places}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true)
      ..textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final env = (await tester.runAsync(() async {
      final e = await createEnv(noIsolate: true, steps: steps, places: places);
      if (data) await seed(e);
      return e;
    }))!;
    addTearDown(env.close);
    await tester.pumpWidget(MaviqApp(services: env.services, showSplash: false));
    await tester.pump(const Duration(seconds: 1));
    return env;
  }

  /// Lets real database work finish, then draws the outcome.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// Scrolls the list on the left until the tool can be tapped.
  Future<void> findTool(WidgetTester tester, String name) async {
    for (var i = 0; i < 40 && find.text(name).hitTestable().evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(250, 400), Offset(0, i < 20 ? -150 : 150));
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// Scrolls to the end so that every lazily built row is laid out.
  Future<void> scrollThrough(WidgetTester tester) async {
    final lists = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
    if (lists.evaluate().isEmpty) return;
    for (var i = 0; i < 12; i++) {
      await tester.drag(lists.first, const Offset(0, -500), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 1));
  }

  for (final (name, size, text, data) in [
    ('phone', const Size(400, 850), 1.0, true),
    ('small phone, large text', const Size(320, 600), 1.5, true),
    ('unfolded phone', const Size(673, 841), 1.0, true),
    ('empty app, tablet', const Size(1000, 800), 1.0, false),
  ]) {
    testWidgets('every screen lays out: $name', (tester) async {
      final env = await start(tester, size: size, text: text, data: data);
      final broken = <String>[];
      void check(String where) {
        for (Object? e; (e = tester.takeException()) != null;) {
          broken.add('$where: ${e.toString().split('\n').first}');
        }
      }

      for (var tab = 0; tab < 5; tab++) {
        await tester.tap(find.byKey(ValueKey('tab_${const ['home', 'daily', 'money', 'health', 'settings'][tab]}')).hitTestable().first);
        await tester.pump(const Duration(seconds: 1));
        check('tab $tab');
        await scrollThrough(tester);
        check('tab $tab scrolled');
      }

      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      final screens = <String, WidgetBuilder>{
        for (final t in appTools) t.id: t.build,
        'calculators': (_) => const CalculatorsPage(),
        'search': (_) => const SearchScreen(),
        'notification settings': (_) => const NotificationSettingsScreen(),
        'app lock': (_) => const AppLockScreen(),
        'backup': (_) => const BackupScreen(),
        'privacy': (_) => const PrivacyScreen(),
        'about': (_) => const AboutScreen(),
        if (data) 'account': (_) => AccountScreen(accountId: env.services.accounts.items.first.id!),
        if (data) 'goal': (_) => GoalScreen(goalId: env.services.savings.items.first.id!),
        if (data) 'loan': (_) => LoanScreen(loanId: env.services.loans.items.first.id!),
      };
      for (final e in screens.entries) {
        nav.push(MaterialPageRoute<void>(builder: e.value));
        await settle(tester);
        check(e.key);
        for (var i = 1; i < find.byType(Tab).evaluate().length; i++) {
          await tester.tap(find.byType(Tab).at(i));
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          check('${e.key} tab $i');
        }
        await scrollThrough(tester);
        check('${e.key} scrolled');
        final fab = find.byType(FloatingActionButton).hitTestable();
        if (fab.evaluate().isNotEmpty) {
          await tester.tap(fab.first);
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          check('${e.key} form');
          nav.pop();
          await tester.pump(const Duration(seconds: 1));
        }
        nav.popUntil((r) => r.isFirst);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }
      expect(broken, isEmpty);
    });
  }

  testWidgets('add, find and delete a note through the UI', (tester) async {
    final env = await start(tester, data: false);
    await tester.tap(find.text('Daily Life').hitTestable().last);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Personal Notes').hitTestable());
    await settle(tester);
    await tester.tap(find.text('Add note'));
    await settle(tester);
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('This field is required'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Gas booking');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(env.services.notes.items.single.title, 'Gas booking');
    expect(find.text('Gas booking').hitTestable(), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);
    expect(env.services.notes.items, isEmpty);
  });

  testWidgets('add an expense from Home', (tester) async {
    final env = await start(tester, data: false);
    await tester.tap(find.text('Add expense'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField).first, '250.50');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);
    final t = env.services.transactions.items.single;
    expect((t.amount, t.isIncome, t.category), (25050, false, 'Food'));
    expect(find.textContaining('₹250.50'), findsWidgets);
  });

  testWidgets('each bank shows its own balance, and an expense asks for its bank', (tester) async {
    final env = await start(tester, data: false);
    final now = DateTime.now();
    await tester.runAsync(() async {
      await env.services.accounts.save(BankAccount(bank: 'SBI', lastDigits: '1234', balance: 1000000, balanceAt: now, createdAt: now));
      await env.services.accounts.save(BankAccount(bank: 'HDFC', balance: 500000, balanceAt: now, createdAt: now));
    });
    await settle(tester);
    expect(find.text('₹10,000'), findsOneWidget);
    expect(find.text('₹5,000'), findsOneWidget);

    await tester.tap(find.text('Add expense'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField).first, '750');
    expect(find.text('Bank account'), findsNothing, reason: 'cash does not touch a bank');
    Future<void> press(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.tap(f);
      await settle(tester);
    }

    await press(find.widgetWithText(ChoiceChip, 'UPI'));
    await press(find.widgetWithText(FilledButton, 'Save'));
    expect(env.services.transactions.items, isEmpty, reason: 'the bank must be chosen first');
    await press(find.widgetWithText(ChoiceChip, 'HDFC'));
    await press(find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('₹5,000'), findsOneWidget, reason: 'a balance is never worked out from entries');
    expect(find.textContaining('1 transaction after this'), findsOneWidget);
  });

  testWidgets('detection asks for consent first, and a pasted message is added after review', (tester) async {
    final env = await start(tester, data: false);
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: toolById('messages')!.build));
    await settle(tester);
    await tester.tap(find.text('Turn on'));
    await settle(tester);
    expect(env.inbox.now.on, isFalse);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect((env.inbox.now.on, env.inbox.opened), (false, 0));
    await tester.tap(find.text('Turn on'));
    await settle(tester);
    await tester.tap(find.text('I agree'));
    await settle(tester);
    expect((env.inbox.now.on, env.inbox.opened), (true, 1));

    await tester.ensureVisible(find.text('Paste a bank message'));
    await tester.tap(find.text('Paste a bank message'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField), 'HDFC Bank: Rs 640 debited from A/c XX5678 to MEDPLUS. Avl Bal Rs 9,360.00');
    await tester.tap(find.text('Read it'));
    await settle(tester);
    expect(env.services.transactions.items, isEmpty);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Add'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await settle(tester);
    await tester.tap(find.text('Add account'));
    await settle(tester);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);
    await settle(tester);
    final t = env.services.transactions.items.single, a = env.services.accounts.items.single;
    expect((t.amount, t.category, t.detected, t.accountId), (64000, 'Health', true, a.id));
    expect((a.label, a.balance, a.fromBank), ('HDFC Bank ··5678', 936000, true));
    expect(env.services.detection.review, isEmpty);
  });

  testWidgets('GST calculator shows, clears and stores its result', (tester) async {
    final env = await start(tester, data: false);
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: toolById('gst')!.build));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField).first, '1000');
    await tester.tap(find.text('Calculate'));
    await settle(tester);
    expect(find.text('₹1,180'), findsOneWidget);
    expect(env.services.calculations.of('gst'), hasLength(1));
    await tester.enterText(find.byType(TextFormField).first, '2000');
    await tester.pump();
    expect(find.text('₹1,180'), findsNothing, reason: 'old result must not sit beside new input');
  });

  testWidgets('splash shows the name, then opens Home; a tap skips it', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 850)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late TestEnv env;
    await tester.runAsync(() async => env = await createEnv(noIsolate: true));
    addTearDown(env.close);
    await tester.pumpWidget(MaviqApp(services: env.services));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('MAVIQ'), findsOneWidget);
    expect(find.text('Make Life Smarter'), findsOneWidget);
    expect(find.text('Add expense'), findsNothing);
    await tester.tapAt(const Offset(200, 300));
    await tester.pumpAndSettle();
    expect(find.text('Add expense'), findsOneWidget);
    expect(find.byType(SplashGate), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add expense and Add income share one row on every width', (tester) async {
    for (final (width, text) in [(320.0, 1.5), (360.0, 1.0), (411.0, 1.3)]) {
      await start(tester, size: Size(width, 800), text: text, data: false);
      expect(tester.getCenter(find.text('Add expense')).dy, tester.getCenter(find.text('Add income')).dy, reason: '$width');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a walk is started, paused and ended with buttons', (tester) async {
    final steps = FakeSteps()..allowed = true;
    WalkMap.tiles = _NoTiles.new;
    addTearDown(() => WalkMap.tiles = null);
    final env = await start(tester, size: const Size(320, 800), text: 1.5, data: false, steps: steps);
    openToolFromNotification(env.services, 'walking');
    await settle(tester);
    await tester.tap(find.text('Start walk'));
    await settle(tester);
    steps.walk(1500);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(find.text('Walking'), findsOneWidget);
    expect(find.text('1.05 km'), findsWidgets);
    await tester.tap(find.text('Pause'));
    await settle(tester);
    expect(find.text('Paused'), findsOneWidget);
    await tester.tap(find.text('End'));
    await settle(tester);
    await settle(tester); // The end point and its name come a little later.
    expect(find.byType(WalkMap), findsOneWidget);
    expect(find.text('Necklace Road, Hyderabad'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    Navigator.pop(tester.element(find.byType(WalkMap)));
    await settle(tester);
    expect(find.text('Start walk'), findsOneWidget);
    expect(env.services.walking.walks.single.steps, 1500);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    env.services.walking.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('location is explained before it is asked for, and only once', (tester) async {
    final places = FakePlaces()..allowed = false;
    final env = await start(tester, size: const Size(320, 800), text: 1.5, data: false, steps: FakeSteps()..allowed = true, places: places);
    openToolFromNotification(env.services, 'walking');
    await settle(tester);
    await tester.tap(find.text('Start walk'));
    await settle(tester);
    expect(find.text('Show your walks on a map?'), findsOneWidget);
    expect(env.services.walking.walk, isNull);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(places.asked, 0);
    expect(find.text('Walking'), findsOneWidget, reason: 'the walk starts without a map');
    await tester.tap(find.text('End'));
    await settle(tester);
    await tester.tap(find.text('Start walk'));
    await settle(tester);
    expect(find.text('Show your walks on a map?'), findsNothing);
    expect(env.services.walking.walk, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    env.services.walking.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('walking history starts afresh each month, the data stays', (tester) async {
    final env = await start(tester, size: const Size(400, 5000), data: false);
    final now = DateTime.now(), last = DateTime(now.year, now.month, 0);
    await tester.runAsync(() async {
      await env.services.walking.addManual(last, 4567);
      await env.services.walking.addManual(now, 1234);
    });
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => toolById('walking')!.build(tester.element(find.byType(HomePage)))));
    await settle(tester);
    expect(find.widgetWithText(ListTile, '1234'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '4567'), findsNothing);
    expect(env.services.walking.stepsOn(last), 4567);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reaching the step goal is celebrated once a day', (tester) async {
    final env = await start(tester, data: false);
    final p = env.services.walking;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures();
    openToolFromNotification(env.services, 'walking');
    await settle(tester);
    final badge = find.byIcon(Icons.emoji_events_rounded);
    Future<void> add(int steps) async {
      await tester.runAsync(() => p.addManual(DateTime.now(), steps));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 1000));
    }

    await add(5999);
    expect(badge, findsNothing);
    await add(1);
    expect(badge, findsOneWidget);
    expect(find.text('6000 steps today. Well done!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await settle(tester); // Lets the day be stored before the database is used again.
    expect(badge, findsNothing);
    await add(100);
    expect(badge, findsNothing);
    expect(await tester.runAsync(StepRepository(env.services.database).goalDay), dateKey(DateTime.now()));
    expect(tester.takeException(), isNull);
  });

  for (final (width, scale) in [(400.0, 1.0), (320.0, 1.5)]) {
    testWidgets('walking report by day, week and month at $width', (tester) async {
      final env = await start(tester, size: Size(width, 850), text: scale, data: false);
      final now = DateTime.now();
      await tester.runAsync(() async {
        for (var i = 0; i < 45; i++) {
          await env.services.walking.addManual(addDays(now, -i), 2500 + (i * 1370) % 5200);
        }
      });
      tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const WalkReportScreen()));
      await settle(tester);
      expect(find.text('Daily average'), findsOneWidget);
      await tester.tap(find.text('Month'));
      await settle(tester);
      expect(find.text(const L10n().month(now)), findsOneWidget);
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_right_rounded)).onPressed, isNull, reason: 'no future months');
      await tester.tap(find.byTooltip('Previous month'));
      await settle(tester);
      expect(find.text(const L10n().month(DateTime(now.year, now.month - 1))), findsOneWidget);
      await tester.tap(find.text('Day'));
      await settle(tester);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('2500'), findsWidgets);
      await tester.tap(find.byTooltip('Previous day'));
      await settle(tester);
      expect(find.text('Yesterday'), findsOneWidget);
      await scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('search finds tools', (tester) async {
    await start(tester, data: false);
    await tester.tap(find.byTooltip('Search all tools'));
    await settle(tester);
    for (final (query, title) in [('emi', 'EMI Calculator'), ('drink', 'Water Intake'), ('steps', 'Walking Counter')]) {
      await tester.enterText(find.byType(TextField).hitTestable().first, query);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(title).hitTestable(), findsOneWidget, reason: query);
    }
  });

  group('foldable', () {
    const folded = Size(380, 840), open = Size(841, 701);
    Future<void> fold(WidgetTester tester, Size size, [List<DisplayFeature> features = const []]) async {
      tester.view
        ..physicalSize = size
        ..displayFeatures = features;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('rail when open, bar when closed', (tester) async {
      await start(tester, size: folded);
      expect(find.byType(NavigationRail), findsNothing);
      await fold(tester, open);
      expect(find.byType(NavigationRail), findsOneWidget);
      await fold(tester, folded);
      expect(find.byType(NavigationRail), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a half-written note survives unfolding and folding', (tester) async {
      await start(tester, size: folded, data: false);
      await tester.ensureVisible(find.text('New note'));
      await tester.pump();
      await tester.tap(find.text('New note'));
      await settle(tester);
      await tester.enterText(find.byType(TextFormField).first, 'Half written');
      await fold(tester, open);
      expect(find.text('Half written'), findsOneWidget);
      expect(find.byType(NavigationRail).hitTestable(), findsOneWidget, reason: 'list and note are side by side');
      // Opening something else must ask first, not throw the text away.
      await tester.tap(find.text('Health').hitTestable().first);
      await settle(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      await fold(tester, folded);
      expect(find.text('Half written').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tools open beside the list and replace each other', (tester) async {
      await start(tester, size: open);
      await tester.tap(find.text('Money').hitTestable().first);
      await settle(tester);
      await findTool(tester, 'Loan Details');
      await tester.tap(find.text('Loan Details').hitTestable());
      await settle(tester);
      expect(find.text('Home loan').hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(find.text('Home loan')).dx, greaterThan(340));
      await findTool(tester, 'Savings Tracker');
      await tester.tap(find.text('Savings Tracker').hitTestable().first);
      await settle(tester);
      expect(find.text('New motorcycle').hitTestable(), findsOneWidget);
      expect(find.text('Home loan'), findsNothing);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('New motorcycle'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('book posture keeps the open tool off the hinge', (tester) async {
      await start(tester, size: open);
      await fold(tester, open, const [DisplayFeature(bounds: Rect.fromLTRB(410, 0, 431, 701), type: DisplayFeatureType.hinge, state: DisplayFeatureState.postureHalfOpened)]);
      await tester.tap(find.text('Money').hitTestable().first);
      await settle(tester);
      await findTool(tester, 'Loan Details');
      await tester.tap(find.text('Loan Details').hitTestable());
      await settle(tester);
      expect(tester.getTopLeft(find.text('Home loan')).dx, greaterThanOrEqualTo(431));
      expect(tester.getTopRight(find.byType(NavigationRail)).dx, lessThan(410));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tabletop posture shows progress above the hinge and keeps inputs', (tester) async {
      const hinge = [DisplayFeature(bounds: Rect.fromLTRB(0, 420, 701, 421), type: DisplayFeatureType.fold, state: DisplayFeatureState.postureHalfOpened)];
      final env = await start(tester, size: const Size(701, 841));
      env.services.detailNavigator.currentState!.push(MaterialPageRoute<void>(builder: toolById('water')!.build));
      await settle(tester);
      await fold(tester, const Size(701, 841), hinge);
      expect(tester.getBottomLeft(find.text('1500 ml').first).dy, lessThan(420));
      expect(tester.getTopLeft(find.textContaining('1 glass')).dy, greaterThan(420));
      await fold(tester, const Size(701, 841));
      env.services.detailNavigator.currentState!.push(MaterialPageRoute<void>(builder: toolById('gst')!.build));
      await settle(tester);
      await tester.enterText(find.byType(TextFormField).hitTestable().first, '1000');
      await fold(tester, const Size(701, 841), hinge);
      expect(find.text('1000'), findsOneWidget);
      await tester.ensureVisible(find.text('Calculate'));
      await tester.pump();
      await tester.tap(find.text('Calculate'));
      await settle(tester);
      expect(tester.getBottomLeft(find.text('₹1,180')).dy, lessThan(420));
      expect(tester.takeException(), isNull);
    });
  });
}
