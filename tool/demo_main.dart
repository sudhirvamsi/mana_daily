// Test data for the emulator only. Never part of the real app, whose entry point
// is lib/main.dart. Fills an empty app with samples, and refuses if it has data:
//   flutter build apk --release -t tool/demo_main.dart
// Remove the samples again with: adb shell pm clear com.manadaily.app
import 'package:intl/date_symbol_data_local.dart';
import 'package:mana_daily/core/database/app_database.dart';
import 'package:mana_daily/core/utils/dates.dart';
import 'package:mana_daily/features/accounts/bank_account.dart';
import 'package:mana_daily/features/birthdays/birthday.dart';
import 'package:mana_daily/features/budgets/budget.dart';
import 'package:mana_daily/features/expenses/money_transaction.dart';
import 'package:mana_daily/features/health_notes/health_note.dart';
import 'package:mana_daily/features/loans/loan.dart';
import 'package:mana_daily/features/medicine/medicine.dart';
import 'package:mana_daily/features/notes/note.dart';
import 'package:mana_daily/features/payments/due_payment.dart';
import 'package:mana_daily/features/savings/savings_goal.dart';
import 'package:mana_daily/features/shopping/shopping_item.dart';
import 'package:mana_daily/features/todo/todo_task.dart';
import 'package:mana_daily/features/weight/weight_log.dart';
import 'package:mana_daily/shared/services/app_services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  final s = AppServices(database: AppDatabase(), prefs: prefs);
  await s.loadAll();
  String message;
  try {
    if (s.transactions.items.isNotEmpty || s.notes.items.isNotEmpty) {
      message = 'The app already has data. Clear it first.';
    } else {
      await _fill(s);
      message = 'Sample data ready';
    }
  } catch (e) {
    message = 'Failed: $e';
  }
  runApp(
    MaterialApp(
      home: Scaffold(body: Center(child: Text(message))),
    ),
  );
}

Future<void> _fill(AppServices s) async {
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

  for (final (bank, digits, balance) in const [('Sample Bank One', '1234', 2450000), ('Sample Bank Two', '5678', 812550)]) {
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
  await s.birthdays.save(Birthday(name: 'Sample Friend', date: DateTime(1996, day(5).month, day(5).day)));
  await s.birthdays.save(Birthday(name: 'Sample Cousin', date: DateTime(2002, day(21).month, day(21).day)));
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
