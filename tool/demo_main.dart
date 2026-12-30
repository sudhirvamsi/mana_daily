// Test data only. Never part of the real app, whose entry point is lib/main.dart.
// Fills an empty app with samples and opens it. Existing data is left alone:
//   flutter run -t tool/demo_main.dart
// Remove the samples again with: adb shell pm clear com.maviq.app
import 'package:intl/date_symbol_data_local.dart';
import 'package:maviq/core/database/app_database.dart';
import 'package:maviq/core/utils/dates.dart';
import 'package:maviq/features/accounts/bank_account.dart';
import 'package:maviq/features/birthdays/birthday.dart';
import 'package:maviq/features/budgets/budget.dart';
import 'package:maviq/features/detection/detection_repository.dart';
import 'package:maviq/features/expenses/money_transaction.dart';
import 'package:maviq/features/health_notes/health_note.dart';
import 'package:maviq/features/loans/loan.dart';
import 'package:maviq/features/medicine/medicine.dart';
import 'package:maviq/features/notes/note.dart';
import 'package:maviq/features/payments/due_payment.dart';
import 'package:maviq/features/savings/savings_goal.dart';
import 'package:maviq/features/shopping/shopping_item.dart';
import 'package:maviq/features/todo/todo_task.dart';
import 'package:maviq/features/walking/step_repository.dart';
import 'package:maviq/features/walking/walk.dart';
import 'package:maviq/features/weight/weight_log.dart';
import 'package:maviq/main.dart' as app;
import 'package:maviq/shared/services/app_services.dart';
import 'package:maviq/shared/services/place_source.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'demo_routes.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  final s = AppServices(database: AppDatabase(), prefs: prefs);
  await s.loadAll();
  if (s.transactions.items.isNotEmpty || s.notes.items.isNotEmpty || s.walking.logs.isNotEmpty) {
    await addSampleRoutes(s); // For samples from before routes were recorded.
    debugPrint('The app already has data, so no samples were added.');
  } else {
    await fillSamples(s);
    await fillWalks(s);
    await fillPayments(s);
    await prefs.setBool('welcomed', true);
    debugPrint('Sample data ready');
  }
  await s.database.close();
  await app.main();
}

/// Two months of steps and some walks. Today stays 100 steps short of the goal,
/// so adding 100 shows the celebration.
Future<void> fillWalks(AppServices s) async {
  final today = dateOnly(DateTime.now());
  // fillSamples has the last seven days.
  for (var d = 7; d < 60; d++) {
    if (d % 11 != 0) await s.walking.addManual(addDays(today, -d), 2600 + (d * 1730) % 6200);
  }
  await s.walking.addManual(today, s.profile.profile.stepGoal - 100 - s.walking.stepsOn(today));

  // Around Hyderabad. Names are left out, so the app looks them up itself.
  const lake = Spot(17.4229, 78.4633), lakeNorth = Spot(17.4311, 78.4655), park = Spot(17.4204, 78.4262), parkEast = Spot(17.4163, 78.4316), old = Spot(17.3616, 78.4747), oldNorth = Spot(17.3713, 78.4766);
  final repository = StepRepository(s.database);
  for (final (daysAgo, hour, minutes, steps, start, end) in const [
    (1, 6, 37, 3900, lake, lakeNorth),
    (2, 18, 19, 2050, park, parkEast),
    (4, 7, 42, 4450, old, oldNorth),
    (5, 19, 12, 1200, null, null), // Location was off.
    (9, 6, 38, 3900, lakeNorth, lake),
    (16, 18, 20, 2050, parkEast, park),
    (34, 7, 43, 4450, oldNorth, old),
  ]) {
    final day = addDays(today, -daysAgo), at = DateTime(day.year, day.month, day.day, hour, 10);
    // Two minutes of rest on the way.
    await repository.endActiveWalk(at, Walk(startedAt: at, endedAt: at.add(Duration(minutes: minutes + 2)), active: Duration(minutes: minutes), steps: steps, start: start, end: end));
  }
  await s.walking.load();
  await addSampleRoutes(s);
}

/// Gives sample walks without a route theirs. Knows them by their exact ends.
Future<void> addSampleRoutes(AppServices s) async {
  final repository = StepRepository(s.database);
  for (final w in s.walking.walks) {
    final a = w.start, b = w.end;
    if (a == null || b == null || (await repository.route(w.startedAt)).isNotEmpty) continue;
    for (final (from, to, route) in const [(17.4229, 17.4311, lakeRoute), (17.4204, 17.4163, parkRoute), (17.3616, 17.3713, oldRoute)]) {
      final there = a.lat == from && b.lat == to, back = a.lat == to && b.lat == from;
      if (!there && !back) continue;
      for (final (lat, lng) in there ? route : route.reversed) {
        await repository.addPoint(w.startedAt, 0, Spot(lat, lng));
      }
    }
  }
}

/// Payments as PhonePe, other apps and a bank report them, read by the app's own
/// code: money in, money out, a refund, a failed one and one to review.
Future<void> fillPayments(AppServices s) async {
  final repository = DetectionRepository(s.database), now = DateTime.now();
  const phonePe = 'com.phonepe.app';
  for (final (hoursAgo, app, text) in const [
    (1, phonePe, 'RAVI KUMAR\nhas sent ₹500 to your bank account'),
    (2, phonePe, 'SITA DEVI\nhas sent ₹1,200 to your State Bank of India account'),
    (3, phonePe, 'M/s SRI TRADERS\nhas sent ₹2,750 to your bank account'),
    (4, phonePe, '₹80 received from ANIL 🎉'),
    (5, phonePe, 'Paid ₹240 to FRESH MART'),
    (6, 'com.google.android.apps.nbu.paisa.user', 'Google Pay\nKIRAN paid you ₹350.00'),
    (7, 'net.one97.paytm', 'Paid ₹120 to TEA STALL'),
    (8, phonePe, 'Refund of ₹199 from AMAZON has been credited'),
    (9, phonePe, 'Payment failed\nPayment of ₹900 to GITA failed'),
    (10, phonePe, 'SWIGGY\n₹300 received'),
  ]) {
    await repository.process(IncomingMessage(text: text, time: now.subtract(Duration(hours: hoursAgo)), origin: MessageOrigin.app, app: app));
  }
}

Future<void> fillSamples(AppServices s) async {
  final now = DateTime.now(), today = dateOnly(now);
  DateTime day(int n) => addDays(today, n);

  Future<void> money(bool income, int rupees, String category, DateTime date, String note, [String method = 'UPI']) =>
      s.transactions.save(MoneyTransaction(isIncome: income, amount: rupees * 100, category: category, method: method, date: date, note: note, createdAt: now));
  for (var m = 5; m >= 0; m--) {
    final first = DateTime(now.year, now.month - m);
    final items = [
      (true, 45000, 'Salary', 1, 'Monthly salary'),
      (false, 9000, 'Rent', 2, 'House rent'),
      (false, 3200 + m * 140, 'Groceries', 4, 'Monthly groceries'),
      (false, 1450 - m * 60, 'Bills', 7, 'Electricity bill'),
      (false, 780 + m * 95, 'Food', 11, 'Family dinner'),
      (false, 1200, 'Travel', 14, 'Bus tickets'),
      (false, 2300 - m * 210, 'Shopping', 18, 'Clothes'),
      (false, 640, 'Health', 20, 'Medicines'),
    ];
    for (final (income, amount, category, d, note) in items) {
      final date = DateTime(first.year, first.month, d);
      if (!date.isAfter(today)) await money(income, amount, category, date, note, income ? 'Bank transfer' : 'UPI');
    }
  }
  await money(false, 180, 'Food', today, 'Tiffin', 'Cash');
  await money(false, 95, 'Travel', today, 'Auto', 'Cash');

  for (final (bank, digits, balance) in const [('Family Savings', '1234', 2450000), ('Salary Account', '5678', 812550)]) {
    await s.accounts.save(BankAccount(bank: bank, lastDigits: digits, balance: balance, balanceAt: now, createdAt: now));
  }

  for (final (title, rupees, days, repeat, category) in const [
    ('Mobile recharge', 299, -2, PaymentRepeat.monthly, 'Mobile / Internet'),
    ('Gas cylinder', 905, 0, PaymentRepeat.once, 'Gas / Water'),
    ('Electricity bill', 1450, 3, PaymentRepeat.monthly, 'Electricity'),
    ('Bike EMI', 3150, 6, PaymentRepeat.monthly, 'Loan / EMI'),
    ('School fees', 12000, 24, PaymentRepeat.quarterly, 'School fees'),
    ('Bike insurance', 2100, 95, PaymentRepeat.yearly, 'Insurance'),
  ]) {
    await s.payments.save(DuePayment(title: title, category: category, amount: rupees * 100, dueDate: day(days), repeat: repeat, createdAt: now));
  }
  await s.payments.save(DuePayment(title: 'Internet bill', category: 'Mobile / Internet', amount: 70700, dueDate: day(-8), repeat: PaymentRepeat.monthly, createdAt: now));
  await s.payments.markPaid(s.payments.items.firstWhere((p) => p.title == 'Internet bill'), amount: 70700, paidOn: day(-9));

  await s.budgets.save(Budget(month: monthKey(now), amount: 2500000));
  await s.budgets.save(Budget(month: monthKey(now), category: 'Food', amount: 300000));
  final phone = await s.savings.save(SavingsGoal(name: 'New phone', target: 2500000, targetDate: day(120), createdAt: now));
  await s.savings.contribute(Contribution(goalId: phone, amount: 1100000, date: day(-20)));
  final trip = await s.savings.save(SavingsGoal(name: 'Family trip', target: 4000000, targetDate: day(200), createdAt: now));
  await s.savings.contribute(Contribution(goalId: trip, amount: 900000, date: day(-10)));
  final loan = await s.loans.save(Loan(name: 'Bike loan', lender: 'Sample Bank', principal: 9000000, rate: 10.5, months: 36, emi: 292500, start: DateTime(now.year, now.month - 8, 5)));
  for (var m = 7; m >= 1; m--) {
    await s.loans.pay(LoanPayment(loanId: loan, amount: 292500, date: DateTime(now.year, now.month - m, 5)));
  }

  for (final (title, hours, priority) in const [('Pay the electricity bill', 4, Priority.high), ('Call the plumber', 26, Priority.medium), ('Renew library card', 74, Priority.low)]) {
    await s.todos.save(
      TodoTask(
        title: title,
        dueAt: now.add(Duration(hours: hours)),
        remind: true,
        priority: priority,
        createdAt: now,
      ),
    );
  }
  for (final (title, body, category, pinned) in const [
    ('Wi-Fi details', 'Router is in the hall. Ask at home for the password.', 'Family', true),
    ('Book list', 'Two novels and one cookbook', 'Personal', false),
  ]) {
    await s.notes.save(Note(title: title, body: body, category: category, pinned: pinned, createdAt: now, updatedAt: now));
  }
  for (final (name, quantity, unit, rupees) in const [('Rice', 5.0, 'kg', 320), ('Milk', 2.0, 'litre', 120), ('Tomatoes', 1.0, 'kg', 40), ('Soap', 3.0, 'pcs', 105)]) {
    await s.shopping.save(ShoppingItem(name: name, quantity: quantity, unit: unit, price: rupees * 100, createdAt: now));
  }
  await s.birthdays.save(Birthday(name: 'Ravi', date: DateTime(1996, day(5).month, day(5).day)));
  await s.birthdays.save(Birthday(name: 'Anjali', date: DateTime(2002, day(21).month, day(21).day)));
  await s.medicines.save(Medicine(name: 'Vitamin D', dosage: '1 tablet after food', times: const [540, 1260], start: day(-3)));

  for (final ml in const [250, 250, 500, 250]) {
    await s.water.add(ml);
  }
  for (var d = 6; d >= 0; d--) {
    await s.walking.addManual(day(-d), 3200 + (d * 1370) % 4100);
    await s.weights.save(WeightLog(date: day(-d * 7), kg: 71 + d * 0.4));
  }
  await s.healthNotes.save(HealthNote(date: day(-4), title: 'Mild cold', symptoms: 'Sneezing', observations: 'Better after rest', severity: 0));
  for (final id in const ['payments', 'todo', 'emi']) {
    await s.favorites.toggle(id);
  }
}
