// Records the demos of the website from the app's real screens, filled with the
// samples of demo_main.dart. Writes PNG frames and demos.json, which say where
// the finger taps, to the folder given:
//   flutter test tool/website_demos_test.dart --dart-define=OUT=/tmp/demos
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:maviq/app.dart';
import 'package:maviq/core/widgets/motion_widgets.dart';
import 'package:maviq/core/widgets/form_kit.dart';
import 'package:maviq/features/detection/inbox.dart';
import 'package:maviq/shared/services/app_services.dart';

import '../test/helpers.dart';
import 'demo_main.dart' show fillSamples, fillWalks;

const _out = String.fromEnvironment('OUT', defaultValue: 'build/demos');
const _screen = Size(400, 800);
final _all = <String, Object>{};

class _Recorder {
  _Recorder(this.t, this.s, this.id, this.steps, this.app);
  final WidgetTester t;
  final AppServices s;
  final String id;
  final List<String> steps;
  final GlobalKey app;
  final frames = <Map<String, Object>>[];

  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  /// A picture of the screen. [at] is where the finger taps next.
  Future<void> snap(int step, [Offset? at]) async {
    await settle();
    final image = (await t.runAsync(() => (app.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.4)))!;
    await t.runAsync(() async {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('$_out/$id-${frames.length}.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png.buffer.asUint8List());
    });
    double pct(double v, double of) => (v / of * 1000).round() / 10;
    frames.add({'s': step, if (at != null) 'x': pct(at.dx, _screen.width), if (at != null) 'y': pct(at.dy, _screen.height)});
  }

  /// Shows the finger on [what], then taps it.
  Future<void> tap(int step, Finder what) async {
    await show(what);
    await snap(step, t.getCenter(what.last));
    await t.tap(what.last, warnIfMissed: false);
    await settle();
  }

  Future<void> show(Finder what) async {
    if (what.hitTestable().evaluate().isNotEmpty) return;
    await t.runAsync(() async {});
    Scrollable.ensureVisible(t.element(what.last), alignment: 0.5);
    await settle();
  }

  Finder text(String s) => find.text(s).hitTestable();
  Finder field(String label) => find.widgetWithText(TextFormField, label);
  Future<void> type(String label, String value) async {
    await t.enterText(field(label).last, value);
    await settle();
  }

  /// Sets a date without going through the calendar.
  Future<void> date(String name, DateTime to) async {
    t.widgetList<DateField>(find.byType(DateField)).lastWhere((d) => d.name == name).form.set(name, to);
    await settle();
  }

  Future<void> save(int step, [String label = 'Save']) => tap(step, find.widgetWithText(FilledButton, label));
}

class _Demo {
  const _Demo(this.id, this.tab, this.steps, this.run);
  final String id, tab;
  final List<String> steps;
  final Future<void> Function(_Recorder) run;
}

final _now = DateTime.now();
String get _message => 'Dear Customer, Rs.450.00 debited from A/c XX1234 on ${DateFormat('dd-MM-yy').format(_now)} to FRESH MART via UPI Ref 436098765432.';

final _demos = [
  _Demo('expenses', 'money', ['Tap Add', 'Enter the amount and pick a category', 'Tap Save. Your balance updates at once'], (r) async {
    await r.tap(0, r.text('Add'));
    await r.type('Amount', '450');
    await r.tap(1, find.widgetWithText(ChoiceChip, 'Groceries'));
    await r.type('Note (optional)', 'Vegetables');
    await r.save(2);
    await r.snap(2);
  }),
  _Demo('accounts', 'money', ['Tap Add bank', 'Enter the bank name, last 4 digits and balance', 'Tap Save. All balances show together'], (r) async {
    await r.tap(0, r.text('Add bank'));
    await r.type('Bank name', 'Village Bank');
    await r.type('Account number, or its last 4 digits', '9012');
    await r.type('Balance now (optional)', '15000');
    await r.snap(1);
    await r.save(2);
    await r.t.drag(find.byType(Scrollable).last, const Offset(0, -240));
    await r.snap(2);
  }),
  _Demo('tracker', 'money', ['Turn on tracking once', 'Pay as usual. Payments appear by themselves', 'If one needs checking, tap Add, then Save'], (r) async {
    await r.snap(0);
    await r.show(find.text('Recent payments'));
    await r.snap(1);
    await r.tap(1, find.textContaining('FRESH MART'));
    await _review(r);
    await r.t.pageBack();
    await r.snap(2);
  }),
  _Demo('messages', 'money', ['Tap Paste a bank message, or turn on automatic reading', 'Paste the message and tap Read it', 'Check it, tap Add, then Save'], (r) async {
    await r.tap(0, find.text('Paste a bank message'));
    await r.type('Message', _message);
    await r.save(1, 'Read it');
    await _review(r);
    await r.snap(2);
  }),
  _Demo('payments', 'money', ['Tap Add due date', 'Enter what it is for, the amount and the date', 'Tap Mark as paid when it is done'], (r) async {
    await r.tap(0, r.text('Add due date'));
    await r.type('What is the payment for?', 'Water bill');
    await r.type('Amount', '350');
    await r.date('due', DateTime(_now.year, _now.month, _now.day + 1));
    await r.snap(1);
    await r.save(1);
    await r.tap(2, find.text('Mark as paid').first);
    await r.tap(2, find.widgetWithText(ChoiceChip, 'None'));
    await r.save(2, 'Mark as paid');
    await r.snap(2);
  }),
  _Demo('budgets', 'money', ['Tap Set budget', 'Choose a category and the most you want to spend', 'Watch how much is used. Alerts come at 80% and 100%'], (r) async {
    await r.tap(0, r.text('Set budget'));
    await r.show(find.widgetWithText(ChoiceChip, 'Shopping'));
    await r.tap(1, find.widgetWithText(ChoiceChip, 'Shopping'));
    await r.type('Budget amount', '4000');
    await r.save(1);
    await r.snap(2);
  }),
  _Demo('savings', 'money', ['Tap New goal, or open one', 'Tap Add savings and enter the amount', 'See how close you are'], (r) async {
    await r.tap(0, find.text('New phone'));
    await r.tap(1, find.text('Add savings'));
    await r.type('Amount', '2000');
    await r.save(1);
    await r.snap(2);
  }),
  _Demo('loans', 'money', ['Tap Add loan, or open one', 'Tap Record payment after each EMI', 'See exactly what is left to pay'], (r) async {
    await r.tap(0, find.text('Bike loan'));
    await r.t.drag(find.byType(Scrollable).last, const Offset(0, -500));
    await r.settle();
    await r.tap(1, find.text('Record payment'));
    await r.save(1);
    await r.snap(2);
  }),
  _Demo('reports', 'money', ['See income, expenses and savings', 'Scroll for categories and the last 6 months', 'Tap Share PDF to send it'], (r) async {
    await r.snap(0);
    await r.show(find.text('Last 6 months'));
    await r.snap(1);
    await r.show(find.text('Share PDF'));
    await r.snap(2, r.t.getCenter(find.text('Share PDF').last));
  }),
  _Demo('todo', 'daily', ['Tap Add task', 'Write the task and set its priority', 'Tick it off when it is done'], (r) async {
    await r.tap(0, r.text('Add task'));
    await r.type('Task', 'Buy a birthday gift');
    await r.tap(1, find.widgetWithText(ChoiceChip, 'High'));
    await r.save(1);
    await r.tap(2, find.byType(TickBox));
    await r.snap(2);
  }),
  _Demo('notes', 'daily', ['Tap Add note', 'Write a title and your note', 'Tap Save. Search finds it any time'], (r) async {
    await r.tap(0, r.text('Add note'));
    await r.t.enterText(find.byType(EditableText).first, 'Gift ideas');
    await r.t.enterText(find.byType(EditableText).last, 'Watch for Ravi, a book for Anjali');
    await r.snap(1);
    await r.tap(2, r.text('Save'));
    await r.snap(2);
  }),
  _Demo('shopping', 'daily', ['Tap Add item', 'Enter the quantity, and a price if you like', 'Tick items off while you shop'], (r) async {
    await r.tap(0, r.text('Add item'));
    await r.type('Item name', 'Onions');
    await r.type('Quantity', '2');
    await r.type('Price per unit (optional)', '35');
    await r.save(1);
    await r.tap(2, find.text('Rice'));
    await r.snap(2);
  }),
  _Demo('birthdays', 'daily', ['Tap Add birthday', 'Enter the name and date of birth', 'Tap Save. A reminder comes every year'], (r) async {
    await r.tap(0, r.text('Add birthday'));
    await r.type('Name', 'Meena');
    await r.date('date', DateTime(1998, _now.month, _now.day).add(const Duration(days: 12)));
    await r.snap(1);
    await r.save(2);
    await r.snap(2);
  }),
  _Demo('medicine', 'daily', ['Tap Add medicine', 'Enter the dosage and times, then save', 'Tap Taken after each dose'], (r) async {
    await r.tap(0, r.text('Add medicine'));
    await r.type('Medicine name', 'Calcium');
    await r.type('Dosage, e.g. 1 tablet after food', '1 tablet after dinner');
    await r.snap(1);
    await r.save(1);
    await r.tap(2, find.text('Taken').first);
    await r.snap(2);
  }),
  _Demo('walking', 'health', ['Steps are counted by themselves all day', 'Tap Start walk when you go for a walk', 'Open the report for your day, week or month'], (r) async {
    await r.snap(0);
    await r.snap(1, r.t.getCenter(find.text('Start walk')));
    await r.tap(2, find.text('Day, week and month report'));
    await r.tap(2, find.text('Month'));
    await r.snap(2);
  }),
  _Demo('water', 'health', ['Open Water Intake to see today', 'Tap 1 glass each time you drink', 'Watch the level rise to your goal'], (r) async {
    await r.snap(0);
    await r.tap(1, find.textContaining('1 glass'));
    await r.tap(1, find.textContaining('1 glass'));
    await r.snap(2);
  }),
  _Demo('weight', 'health', ['Tap Record weight', 'Enter your weight and save', 'See the change on the chart'], (r) async {
    await r.tap(0, r.text('Record weight'));
    await r.type('Weight', '71.1');
    await r.date('date', DateTime(_now.year, _now.month, _now.day - 3));
    await r.save(1);
    await r.snap(2);
  }),
  _Demo('bmi', 'health', ['Enter your height', 'Enter your weight and tap Calculate', 'See your BMI and its category'], (r) async {
    await r.type('Height', '170');
    await r.snap(0);
    await r.type('Weight', '64');
    await r.save(1, 'Calculate');
    await r.snap(2);
  }),
  _Demo('health_notes', 'health', ['Tap Add note', 'Write the symptoms and how bad it was', 'Show the dates to your doctor'], (r) async {
    await r.tap(0, r.text('Add note'));
    await r.type('Title', 'Headache');
    await r.type('Symptoms', 'Since morning');
    await r.snap(1);
    await r.save(1);
    await r.snap(2);
  }),
  _calc('emi', ['Enter the loan amount and yearly rate', 'Enter the duration and tap Calculate', 'See the EMI and the total interest'], const [('Loan amount', '500000'), ('Interest rate per year', '9.5')], const [('Duration', '5')]),
  _calc('gst', ['Enter the amount', 'Choose the GST rate and tap Calculate', 'See the total, CGST and SGST'], const [('Amount', '2500')], const []),
  _calc('interest', ['Choose Simple or Compound, enter the amount', 'Enter the rate and time, tap Calculate', 'See the interest and the total'], const [('Principal amount', '50000')], const [('Interest rate', '12'), ('Years', '2')]),
  _calc('percentage', ['Choose what you want to find', 'Enter the two numbers and tap Calculate', 'See the answer'], const [], const [('Percentage', '18'), ('Number', '2400')]),
  _calc('discount', ['Enter the original price', 'Enter the discount and tap Calculate', 'See what you pay and what you save'], const [('Original price', '1999')], const [('Discount', '30')]),
  _Demo('age', 'home', ['Pick the date of birth', 'Tap Calculate', 'See the age and the next birthday'], (r) async {
    await r.date('birth', DateTime(1996, 8, 15));
    await r.snap(0);
    await r.save(1, 'Calculate');
    await _result(r);
  }),
  _Demo('date_difference', 'home', ['Pick the two dates', 'Tap Calculate', 'See the days, weeks and months'], (r) async {
    await r.date('to', DateTime(_now.year, _now.month + 4, 15));
    await r.snap(0);
    await r.save(1, 'Calculate');
    await _result(r);
  }),
];

_Demo _calc(String id, List<String> steps, List<(String, String)> first, List<(String, String)> second) => _Demo(id, 'home', steps, (r) async {
  for (final (label, value) in first) {
    await r.type(label, value);
  }
  await r.snap(0);
  for (final (label, value) in second) {
    await r.type(label, value);
  }
  await r.save(1, 'Calculate');
  await _result(r);
});

/// Adds the payment that waits under "Needs your review".
Future<void> _review(_Recorder r) async {
  if (find.text('Add').evaluate().isEmpty) await r.t.drag(find.byType(Scrollable).last, const Offset(0, -420), warnIfMissed: false);
  await r.settle();
  await r.tap(2, find.text('Add'));
  await r.save(2);
}

/// Scrolls to the end, where the answer is.
Future<void> _result(_Recorder r) async {
  await r.t.drag(find.byType(Scrollable).last, const Offset(0, -600), warnIfMissed: false);
  await r.snap(2);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    for (final f in (jsonDecode(await rootBundle.loadString('FontManifest.json')) as List).cast<Map<String, dynamic>>()) {
      final loader = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List) {
        loader.addFont(rootBundle.load((a as Map)['asset'] as String));
      }
      await loader.load();
    }
  });
  tearDownAll(() => File('$_out/demos.json').writeAsStringSync(jsonEncode(_all)));

  for (final demo in _demos) {
    testWidgets(demo.id, (t) async {
      debugDisableShadows = false;
      try {
        t.view
          ..devicePixelRatio = 1
          ..physicalSize = _screen
          ..padding = const FakeViewPadding(top: 40)
          ..viewPadding = const FakeViewPadding(top: 40);
        addTearDown(t.view.reset);
        final env = (await t.runAsync(() async {
          final e = await createEnv(noIsolate: true, steps: FakeSteps()..allowed = true);
          await fillSamples(e.services);
          if (demo.id == 'walking') await fillWalks(e.services);
          e.inbox.now = const InboxStatus(allowed: true, on: true, connected: true, smsApp: 'Messages');
          await e.services.detection.configure(on: true, apps: true);
          await e.services.detection.check();
          if (demo.id == 'tracker') debugPrint('paste: ${await e.services.detection.paste(_message)}');
          return e;
        }))!;
        addTearDown(env.close);
        final app = GlobalKey();
        await t.pumpWidget(RepaintBoundary(key: app, child: MaviqApp(services: env.services, showSplash: false)));
        final r = _Recorder(t, env.services, demo.id, demo.steps, app);
        await r.settle();
        await t.tap(find.byKey(ValueKey('tab_${demo.tab}')));
        await r.settle();
        openToolFromNotification(env.services, demo.id);
        await r.settle();
        await demo.run(r);
        _all[demo.id] = {'steps': demo.steps, 'frames': r.frames};
        await t.pumpWidget(const SizedBox());
      } finally {
        debugDisableShadows = true;
      }
    });
  }
}
