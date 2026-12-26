import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mana_daily/core/l10n/l10n.dart';
import 'package:mana_daily/core/utils/dates.dart';
import 'package:mana_daily/features/expenses/money_transaction.dart';
import 'package:mana_daily/features/payments/due_payment.dart';
import 'package:mana_daily/features/payments/payment_provider.dart';
import 'package:mana_daily/shared/providers/settings_provider.dart';
import 'package:mana_daily/shared/services/reminder_planner.dart';

import 'helpers.dart';

DuePayment due(DateTime date, {int? id, PaymentRepeat repeat = PaymentRepeat.once, int amount = 50000, String title = 'Bill', List<int> days = const [7, 3, 1], DateTime? anchor}) =>
    DuePayment(id: id, title: title, category: 'Electricity', amount: amount, dueDate: date, anchor: anchor, repeat: repeat, remindDays: days, createdAt: DateTime(2024));

void main() {
  setUpAll(initializeDateFormatting);

  test('remaining days and states', () {
    final today = DateTime(2024, 5, 10);
    DueState s(int d) => due(addDays(today, d)).state(today);
    expect([s(-1), s(0), s(1), s(7), s(8)], [DueState.overdue, DueState.today, DueState.soon, DueState.soon, DueState.later]);
    expect(due(DateTime(2024, 5, 25)).daysLeft(today), 15);
    expect(due(DateTime(2024, 5, 7)).daysLeft(today), -3);
  });

  test('repeats: monthly keeps the 31st, quarterly, yearly, one-time', () {
    final m = due(DateTime(2024, 1, 31), repeat: PaymentRepeat.monthly);
    expect(m.occurrencesUntil(DateTime(2024, 5, 1)), [DateTime(2024, 1, 31), DateTime(2024, 2, 29), DateTime(2024, 3, 31), DateTime(2024, 4, 30)]);
    expect(due(DateTime(2024, 1, 15), repeat: PaymentRepeat.quarterly).nextAfter(DateTime(2024, 1, 15)), DateTime(2024, 4, 15));
    expect(due(DateTime(2024, 2, 29), repeat: PaymentRepeat.yearly).nextAfter(DateTime(2024, 2, 29)), DateTime(2025, 2, 28));
    expect(due(DateTime(2024, 1, 15)).nextAfter(DateTime(2024, 1, 15)), isNull);
  });

  group('reminders', () {
    List<PlannedReminder> plan(DuePayment p, DateTime now, {bool on = true}) =>
        planReminders(now: now, l10n: const L10n(), enabled: (k) => on && k == ReminderKind.payment, payments: [p], formatAmount: (a) => '₹${a ~/ 100}');

    test('7, 3 and 1 day before, on the day, and once when overdue', () {
      final r = plan(due(DateTime(2024, 5, 20), id: 1), DateTime(2024, 5, 1));
      expect(r.map((e) => e.at), [DateTime(2024, 5, 13, 9), DateTime(2024, 5, 17, 9), DateTime(2024, 5, 19, 9), DateTime(2024, 5, 20, 9), DateTime(2024, 5, 21, 9)]);
      expect(r.first.title, 'Bill: Payment due in 7 days');
      expect(r.first.body, '₹500 is due on 20 May');
      expect(r.last.title, 'Bill: Payment overdue');
      expect(r.first.toolId, 'payments');
    });
    test('past reminder times are skipped', () => expect(plan(due(DateTime(2024, 5, 20), id: 1), DateTime(2024, 5, 18)), hasLength(3)));
    test('repeating payments plan later months with unique ids', () {
      final r = plan(due(DateTime(2024, 5, 20), id: 1, repeat: PaymentRepeat.monthly), DateTime(2024, 5, 1));
      expect(r, hasLength(13));
      expect(r.map((e) => e.id).toSet(), hasLength(13));
    });
    test('switched off', () => expect(plan(due(DateTime(2024, 5, 20), id: 1), DateTime(2024, 5, 1), on: false), isEmpty));
  });

  group('storage', () {
    late TestEnv env;
    final today = dateOnly(DateTime.now());
    setUp(() async => env = await createEnv());
    tearDown(() => env.close());

    MoneyTransaction expense() => MoneyTransaction(isIncome: false, amount: 50000, category: 'Bills', method: 'UPI', date: today, createdAt: today);

    test('paying a monthly bill records it, adds the expense and moves on; undo reverses all', () async {
      final p = env.services.payments;
      final first = addDays(today, -2);
      await p.save(due(first, repeat: PaymentRepeat.monthly));
      await p.markPaid(p.items.single, amount: 50000, paidOn: today, expense: expense());
      expect(p.items.single.dueDate, addMonths(first, 1));
      expect(p.records.single.dueDate, first);
      expect(env.services.transactions.items.single.amount, 50000);

      await p.markPending(p.records.single);
      expect(p.items.single.dueDate, first);
      expect(p.records, isEmpty);
      expect(env.services.transactions.items, isEmpty);
    });

    test('a one-time payment is finished once paid and stops reminding', () async {
      final p = env.services.payments;
      await p.save(due(addDays(today, 10)));
      await env.services.scheduler.refresh();
      expect(env.sink.scheduled, isNotEmpty);
      await p.markPaid(p.items.single, amount: 50000, paidOn: today);
      await env.services.scheduler.refresh();
      expect(env.sink.scheduled, isEmpty);
      expect(p.pending, isEmpty);
      expect(p.records, hasLength(1));
    });

    test('edit, group totals and delete', () async {
      final p = env.services.payments;
      await p.save(due(addDays(today, -1), amount: 100, title: 'late'));
      await p.save(due(today, amount: 200, title: 'today'));
      final id = await p.save(due(addDays(today, 5), amount: 400, title: 'next'));
      await p.save(due(addDays(today, 5), id: id, amount: 800, title: 'next'));
      int sum(Set<DueState> s) => PaymentProvider.total(p.inState(today, s));
      expect((sum({DueState.overdue}), sum({DueState.today}), sum({DueState.soon, DueState.later})), (100, 200, 800));
      await p.remove(id);
      expect(p.items, hasLength(2));
    });

    test('calendar shows repeats and paid dates', () async {
      final p = env.services.payments;
      await p.save(due(DateTime(2030, 1, 31), repeat: PaymentRepeat.monthly));
      await p.markPaid(p.items.single, amount: 700, paidOn: today);
      final now = DateTime(2030, 1, 1);
      expect(p.calendar(DateTime(2030), now)['2030-01-31']!.single.state, DueState.paid);
      expect(p.calendar(DateTime(2030, 2), now).keys, ['2030-02-28']);
      expect(p.calendar(DateTime(2030, 3), now).keys, ['2030-03-31']);
    });

    test('backup keeps payments and their history', () async {
      final p = env.services.payments;
      await p.save(due(today, repeat: PaymentRepeat.monthly));
      await p.markPaid(p.items.single, amount: 50000, paidOn: today, expense: expense());
      final file = await env.services.backup.create();
      await p.remove(p.items.single.id!);
      await env.services.backup.restore(file);
      await env.services.reloadAfterRestore();
      expect(p.records.single.transactionId, env.services.transactions.items.single.id);
    });
  });
}
