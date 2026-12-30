import 'package:flutter_test/flutter_test.dart';
import 'package:maviq/core/database/app_database.dart';
import 'package:maviq/core/database/crud_repository.dart';
import 'package:maviq/core/database/schema.dart';
import 'package:maviq/core/utils/dates.dart';
import 'package:maviq/features/birthdays/birthday.dart';
import 'package:maviq/features/budgets/budget.dart';
import 'package:maviq/features/calculators/calculation.dart';
import 'package:maviq/features/expenses/money_transaction.dart';
import 'package:maviq/features/health_notes/health_note.dart';
import 'package:maviq/features/loans/loan.dart';
import 'package:maviq/features/medicine/medicine.dart';
import 'package:maviq/features/notes/note.dart';
import 'package:maviq/features/savings/savings_goal.dart';
import 'package:maviq/features/shopping/shopping_item.dart';
import 'package:maviq/features/todo/todo_task.dart';
import 'package:maviq/features/walking/step_repository.dart';
import 'package:maviq/features/weight/weight_log.dart';
import 'package:maviq/shared/services/reminder_planner.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  final now = DateTime.now(), today = dateOnly(DateTime.now());
  setUp(() async => env = await createEnv());
  tearDown(() => env.close());

  test('every planned table exists', () async {
    final rows = await (await env.services.database.db).query('sqlite_master', where: "type = 'table'");
    expect(rows.map((r) => r['name']), containsAll(dataTables));
  });

  test('notes: create, edit, search, pin, delete', () async {
    final p = env.services.notes;
    await p.save(Note(title: 'Milk', body: 'పాలు', category: 'Family', createdAt: now, updatedAt: now));
    await p.save(Note(title: 'Plan', body: '', category: 'Work', createdAt: now, updatedAt: now.add(const Duration(seconds: 1))));
    expect(p.items.first.title, 'Plan');
    await p.togglePin(p.items.last);
    expect(p.items.first.title, 'Milk', reason: 'pinned notes come first');
    await p.toggleFavorite(p.items.first);
    expect(p.search('పాలు', null).single.title, 'Milk');
    expect(p.search('', 'favorites').single.title, 'Milk');
    expect(p.search('', 'Work').single.title, 'Plan');
    await p.remove(p.items.first.id!);
    expect(p.items.single.title, 'Plan');
  });

  test('shopping: totals, duplicates, history', () async {
    final p = env.services.shopping;
    await p.save(ShoppingItem(name: 'Rice', quantity: 2.5, unit: 'kg', price: 6000, createdAt: now));
    expect(p.total, 15000);
    await expectLater(p.save(ShoppingItem(name: 'rice', createdAt: now)), throwsA(isA<DuplicateRecordException>()));
    await p.setPurchased(p.active.single, true);
    expect(p.spent, 15000);
    await p.finish();
    expect(p.active, isEmpty);
    expect(p.history[today]!.single.name, 'Rice');
    await p.addAgain(p.history[today]!.single);
    expect(p.active.single.purchased, isFalse);
  });

  test('tasks: completing cancels the reminder', () async {
    final p = env.services.todos;
    await p.save(TodoTask(title: 'Pay bill', dueAt: now.add(const Duration(days: 1)), remind: true, createdAt: now));
    await env.services.scheduler.refresh();
    expect(env.sink.scheduled.single.body, 'Pay bill');
    await p.setDone(p.items.single, true);
    await env.services.scheduler.refresh();
    expect(env.sink.scheduled, isEmpty);
    expect(p.completed.single.doneAt, isNotNull);
  });

  test('birthdays reject an exact duplicate', () async {
    final p = env.services.birthdays;
    await p.save(Birthday(name: 'Ravi', date: DateTime(1990, 5, 1)));
    await expectLater(p.save(Birthday(name: 'ravi', date: DateTime(1990, 5, 1))), throwsA(isA<DuplicateRecordException>()));
    await p.save(Birthday(name: 'Ravi', date: DateTime(1991, 5, 1)));
    expect(p.items, hasLength(2));
  });

  test('medicine: log doses, then delete cascades', () async {
    final p = env.services.medicines;
    await p.save(Medicine(name: 'A', dosage: '1', times: const [480, 1200], start: today));
    var doses = p.dosesOn(today);
    expect(doses, hasLength(2));
    await p.mark(doses.first, DoseStatus.taken);
    await p.mark(p.dosesOn(today).first, DoseStatus.skipped);
    expect(p.logs.single.status, DoseStatus.skipped, reason: 'one mark per dose');
    await p.mark(p.dosesOn(today).first, null);
    expect(p.logs, isEmpty);
    doses = p.dosesOn(today);
    await p.mark(doses.first, DoseStatus.taken);
    await p.remove(p.items.single.id!);
    expect(p.logs, isEmpty);
  });

  MoneyTransaction tx(int amount, {bool income = false, String category = 'Food'}) =>
      MoneyTransaction(isIncome: income, amount: amount, category: category, method: 'Cash', date: today, createdAt: now);

  test('transactions and monthly summary', () async {
    final p = env.services.transactions;
    await p.save(tx(5000000, income: true, category: 'Salary'));
    await p.save(tx(10010));
    await p.save(tx(20020));
    await p.save(tx(50000, category: 'Rent'));
    final s = p.summary(now);
    expect((s.income, s.expense, s.balance), (5000000, 80030, 4919970));
    expect(s.byCategory.entries.map((e) => (e.key, e.value)), [('Rent', 50000), ('Food', 30030)]);
  });

  test('budget alerts fire once at 80% and once at 100%', () async {
    final b = env.services.budgets, t = env.services.transactions;
    Future<void> spend(int amount) async {
      await t.save(tx(amount));
      await pumpEventQueue(times: 200);
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }

    await b.save(Budget(month: monthKey(now), amount: 100000));
    await expectLater(b.save(Budget(month: monthKey(now), amount: 5)), throwsA(isA<DuplicateRecordException>()));
    await spend(79900);
    expect(env.sink.shown, isEmpty);
    await spend(100);
    expect(env.sink.shown, hasLength(1));
    await spend(100);
    expect(env.sink.shown, hasLength(1));
    await spend(30000);
    expect(env.sink.shown, hasLength(2));
    expect(env.sink.shown.last.title, contains('used up'));
  });

  test('savings goal totals and cascade', () async {
    final p = env.services.savings;
    final id = await p.save(SavingsGoal(name: 'Bike', target: 100000, createdAt: now));
    await p.contribute(Contribution(goalId: id, amount: 40000, date: today));
    await p.contribute(Contribution(goalId: id, amount: -10000, date: today));
    expect(p.saved(id), 30000);
    await p.remove(id);
    expect(p.contributions, isEmpty);
  });

  test('loan payments change the balance and cascade', () async {
    final p = env.services.loans;
    final id = await p.save(Loan(name: 'Car', lender: 'Bank', principal: 1000000, rate: 0, months: 10, emi: 100000, start: today));
    await p.pay(LoanPayment(loanId: id, amount: 100000, date: today));
    expect(p.totalRemaining, 900000);
    await p.remove(id);
    expect(p.payments, isEmpty);
  });

  test('the button of a reminder logs its water or dose', () async {
    final s = env.services;
    final day = dateOnly(DateTime.now()), at = atMinute(day, 480);
    await s.medicines.save(Medicine(name: 'M', dosage: '1', times: const [480], start: day));
    await s.reminderDone('medicine', '${s.medicines.items.single.id}@${at.toIso8601String()}');
    expect(s.medicines.dosesOn(day).single.log?.status, DoseStatus.taken);
    for (final id in doseReminderIds(s.medicines.items.single.id!, at)) {
      expect(env.sink.answered!(id), isTrue);
    }
    expect(env.sink.answered!(doseReminderIds(s.medicines.items.single.id!, addDays(at, 1)).first), isFalse);
    await s.reminderDone('medicine', '99@${at.toIso8601String()}'); // Deleted since.
    await s.reminderDone('medicine', '');
    await s.reminderDone('water', '310');
    expect(s.medicines.logs, hasLength(1));
    expect(s.water.totalOn(day), 310);
  });

  test('water, weight, health notes, calculations, favourites, profile', () async {
    final s = env.services;
    await s.water.add(250);
    await s.water.add(500);
    expect(s.water.totalOn(now), 750);
    await s.weights.save(WeightLog(date: today, kg: 70.5));
    await expectLater(s.weights.save(WeightLog(date: today, kg: 71)), throwsA(isA<DuplicateRecordException>()));
    await s.healthNotes.save(HealthNote(date: today, title: 'Fever', symptoms: 'Headache'));
    expect(s.healthNotes.search('head').single.title, 'Fever');
    final c = Calculation(type: 'gst', inputs: const {'Amount': '1'}, result: const {'Total': '2'}, createdAt: now);
    await s.calculations.record(c);
    await s.calculations.record(c);
    expect(s.calculations.of('gst'), hasLength(1));
    await s.favorites.toggle('emi');
    expect(s.favorites.has('emi'), isTrue);
    await s.favorites.toggle('emi');
    expect(s.favorites.has('emi'), isFalse);
    await s.profile.update({'height_cm': 170.0});
    await s.profile.update({'step_goal': 8000});
    expect((s.profile.profile.heightCm, s.profile.profile.stepGoal), (170, 8000));
  });

  test('step readings: baseline, walking, restart, Health Connect', () async {
    final r = StepRepository(env.services.database);
    final t = DateTime(2024, 5, 1, 10);
    Future<int> steps() async => (await r.all()).fold<int>(0, (a, l) => a + l.steps);
    await r.applyReading(5000, t);
    expect(await steps(), 0, reason: 'the first reading is only a baseline');
    await r.applyReading(5100, t.add(const Duration(hours: 1)));
    expect(await steps(), 100);
    await r.applyReading(40, t.add(const Duration(hours: 2)));
    expect(await steps(), 140);
    await r.applyReading(90, t.add(const Duration(hours: 3)), count: false);
    await r.applyReading(100, t.add(const Duration(hours: 4)));
    expect(await steps(), 150);
    await r.setFromHealthConnect(t, 900);
    expect(await steps(), 900);
  });

  test('data survives closing and reopening', () async {
    await env.services.notes.save(Note(title: 'Keep', body: '', category: 'Other', createdAt: now, updatedAt: now));
    await env.services.database.close();
    await env.services.notes.load();
    expect(env.services.notes.items.single.title, 'Keep');
  });

  group('migrations', () {
    test('version 5 keeps its transactions and messages in version 6', () async {
      final path = '${env.dir.path}/five.db';
      final five = AppDatabase(path: path, factory: databaseFactoryFfi, migrations: {for (var v = 1; v <= 5; v++) v: appMigrations[v]!});
      final old = await five.db;
      await old.insert('transactions', {
        'type': 'income',
        'amount': 500,
        'category': 'Transfers',
        'payment_method': 'UPI',
        'date': '2026-12-01',
        'created_at': '2026-12-01T10:00:00',
        'source': 'message',
      });
      await old.insert('bank_messages', {'hash': 'h', 'received_at': '2026-12-01T10:00:00', 'sender': 'S', 'body': 'B', 'status': 'review'});
      await five.close();
      final six = AppDatabase(path: path, factory: databaseFactoryFfi);
      final db = await six.db;
      final t = MoneyTransaction.fromMap((await db.query('transactions')).single);
      expect((t.amount, t.detected, t.sourceApp, t.isRefund), (500, true, '', false));
      final m = (await db.query('bank_messages')).single;
      expect((m['body'], m['status'], m['transaction_id'], m['source']), ('B', 'review', null, ''));
      await six.close();
    });
    final newer = appMigrations.length + 1;
    Future<void> nextStep(DatabaseExecutor db) => db.execute('ALTER TABLE notes ADD COLUMN colour TEXT');

    test('upgrade keeps existing rows', () async {
      await env.services.notes.save(Note(title: 'Old', body: '', category: 'Other', createdAt: now, updatedAt: now));
      await env.services.database.close();
      final next = AppDatabase(path: '${env.dir.path}/test.db', factory: databaseFactoryFfi, migrations: {...appMigrations, newer: nextStep});
      final row = (await (await next.db).query('notes')).single;
      expect((row['title'], row.containsKey('colour')), ('Old', true));
      await next.close();
    });

    test('a failed upgrade leaves the old database usable', () async {
      await env.services.notes.save(Note(title: 'Old', body: '', category: 'Other', createdAt: now, updatedAt: now));
      await env.services.database.close();
      final bad = AppDatabase(
        path: '${env.dir.path}/test.db',
        factory: databaseFactoryFfi,
        migrations: {
          ...appMigrations,
          newer: (db) async {
            await nextStep(db);
            await db.execute('NOT SQL');
          },
        },
      );
      await expectLater(bad.db, throwsA(anything));
      await env.services.notes.load();
      expect(env.services.notes.error, isNull);
      expect(env.services.notes.items.single.title, 'Old');
      final columns = await (await env.services.database.db).rawQuery('PRAGMA table_info(notes)');
      expect(columns.map((c) => c['name']), isNot(contains('colour')));
    });
  });
}
