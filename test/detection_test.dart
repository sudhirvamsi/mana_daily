import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mana_daily/core/utils/dates.dart';
import 'package:mana_daily/features/accounts/bank_account.dart';
import 'package:mana_daily/features/detection/detection_repository.dart';
import 'package:mana_daily/features/detection/inbox.dart';
import 'package:mana_daily/features/expenses/money_transaction.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  late DetectionRepository repo;
  final now = DateTime.now();
  setUpAll(initializeDateFormatting);
  setUp(() async {
    env = await createEnv();
    repo = DetectionRepository(env.services.database);
  });
  tearDown(() => env.close());

  Future<Outcome> sms(String text, {String sender = 'VM-HDFCBK-S', DateTime? at, MessageOrigin origin = MessageOrigin.sms}) =>
      repo.process(IncomingMessage(text: text, sender: sender, time: at ?? now, origin: origin));
  Future<void> reload() => env.services.loadAll();
  List<MoneyTransaction> all() => env.services.transactions.items;
  List<BankAccount> banks() => env.services.accounts.items;
  Future<List<ReviewReason>> waiting() async => [for (final r in await repo.pending()) r.reason];

  test('a clear bank SMS makes the account, the entry and the balance', () async {
    expect(await sms('Rs 500.00 debited from A/c XX1234 on ${dateKey(now)} to SWIGGY. UPI Ref 412345678901. Avl Bal Rs 9,500.00'), Outcome.added);
    await reload();
    final t = all().single, a = banks().single;
    expect((t.amount, t.isIncome, t.category, t.method, t.detected, t.reference, t.accountId), (50000, false, 'Food', 'UPI', true, '412345678901', a.id));
    expect((a.bank, a.lastDigits, a.balance, a.fromBank, a.balanceAt), ('HDFC Bank', '1234', 950000, true, now));
    final rows = await (await env.services.database.db).query('bank_messages');
    expect((rows.single['body'], rows.single['sender']), ('', ''), reason: 'the text is not kept once used');
  });

  test('without a stated balance the balance stays unknown', () async {
    await sms('Rs 500 debited from A/c XX1234');
    await reload();
    expect((banks().single.balance, banks().single.balanceAt), (null, null));
  });

  test('banks are kept apart, also with the same last digits', () async {
    await sms('Rs 500 debited from A/c XX1234. Avl Bal Rs 100.00');
    await sms('Rs 700 credited to A/c XX1234. Avl Bal Rs 200.00', sender: 'AX-AXISBK-S');
    await reload();
    expect({for (final a in banks()) a.bank: a.balance}, {'HDFC Bank': 10000, 'Axis Bank': 20000});
    expect({for (final t in all()) t.amount: env.services.accounts.byId(t.accountId)!.bank}, {50000: 'HDFC Bank', 70000: 'Axis Bank'});
  });

  test('an older message does not replace a newer balance', () async {
    await sms('Available balance in A/c XX1234 is Rs 5,000.00');
    await sms('Available balance in A/c XX1234 is Rs 9,000.00', at: now.subtract(const Duration(hours: 2)));
    await reload();
    expect(banks().single.balance, 500000);
  });

  group('duplicates', () {
    const text = 'Rs 90 debited from A/c XX1234 to IRCTC. UPI Ref 436011112222';
    test('the same message shown again, shared or pasted counts once', () async {
      expect(await sms(text), Outcome.added);
      expect(await sms(text), Outcome.repeated);
      expect(await sms(text, at: now.add(const Duration(hours: 5))), Outcome.repeated);
      expect(await sms(text, sender: '', origin: MessageOrigin.shared), Outcome.repeated);
      await reload();
      expect(all(), hasLength(1));
    });
    test('the bank and the UPI app reporting one payment count once', () async {
      await sms(text);
      expect(await sms('You paid Rs 90 to IRCTC. UPI transaction ID 436011112222', sender: 'Paytm', origin: MessageOrigin.app), Outcome.repeated);
      await reload();
      expect(all(), hasLength(1));
    });
    test('two payments of one amount with different references are both kept', () async {
      await sms(text);
      expect(await sms('Rs 90 debited from A/c XX1234 to IRCTC. UPI Ref 436099998888'), Outcome.added);
      await reload();
      expect(all(), hasLength(2));
    });
    test('identical text later, with nothing to tell them apart, is asked about', () async {
      await sms('Rs 20 debited from A/c XX1234');
      expect(await sms('Rs 20 debited from A/c XX1234', at: now.add(const Duration(hours: 1))), Outcome.review);
      expect(await waiting(), [ReviewReason.repeated]);
    });
    test('something already typed in by hand is asked about', () async {
      await env.services.transactions.save(MoneyTransaction(isIncome: false, amount: 9000, category: 'Travel', method: 'UPI', date: dateOnly(now), createdAt: now));
      expect(await sms(text), Outcome.review);
      expect(await waiting(), [ReviewReason.byHand]);
    });
  });

  group('never added without asking', () {
    const text = 'Rs 5,000 credited to A/c XX1234 HDFC Bank. Avl Bal Rs 99,999.00';
    for (final (name, sender, origin) in const [
      ('a phone number', '+91 98765 43210', MessageOrigin.sms),
      ('a contact', 'Ravi', MessageOrigin.sms),
      ('an email', 'HDFC Bank InstaAlerts', MessageOrigin.email),
      ('a shared text', '', MessageOrigin.shared),
    ]) {
      test(name, () async {
        expect(await sms(text, sender: sender, origin: origin), Outcome.review);
        await reload();
        expect((all().length, banks().length), (0, 0));
        expect(await waiting(), [ReviewReason.sender]);
      });
    }
    test('an account the user added without its number', () async {
      await env.services.accounts.save(BankAccount(bank: 'hdfc', createdAt: now));
      expect(await sms(text), Outcome.review);
      expect(await waiting(), [ReviewReason.account]);
    });
  });

  test('one-time passwords and chat leave no trace', () async {
    expect(await sms('123456 is your OTP for Rs 500 debited at AMAZON'), Outcome.ignored);
    expect(await sms('Bring milk, I paid nothing'), Outcome.ignored);
    expect(await (await env.services.database.db).query('bank_messages'), isEmpty);
  });

  test('an EMI notice becomes one due date with reminders', () async {
    final due = addDays(dateOnly(now), 10);
    final on = '${due.day}/${due.month}/${due.year}';
    expect(await sms('EMI of Rs 3,150 for your loan is due on $on', sender: 'VM-BAJAJF-S'), Outcome.added);
    expect(await sms('Reminder: your EMI of Rs 3,150 is due on $on', sender: 'VM-BAJAJF-S', at: now.add(const Duration(days: 1))), Outcome.repeated);
    await reload();
    final p = env.services.payments.items.single;
    expect((p.title, p.amount, p.dueDate, p.category, p.remind), ('Bajaj Finance EMI', 315000, due, 'Loan / EMI', true));
    await env.services.scheduler.refresh();
    expect(env.sink.scheduled, isNotEmpty);
  });

  test('inbox files are read in order, then deleted; a damaged one is dropped', () async {
    void file(String name, String body) => File('${env.inbox.dir.path}/$name').writeAsStringSync(body);
    file('1.json', jsonEncode({'text': 'Rs 500 debited from A/c XX1234', 'sender': 'VM-HDFCBK-S', 'time': now.millisecondsSinceEpoch, 'origin': 'sms'}));
    file('2.json', '{broken');
    file('3.part', 'still being written');
    env.inbox.now = const InboxStatus(allowed: true, on: true);
    await env.services.detection.check();
    expect((all().length, env.services.detection.status.working), (1, true));
    expect(env.inbox.dir.listSync().map((f) => f.path.split('/').last), ['3.part']);
  });

  test('settling a review forgets the text', () async {
    await env.services.detection.paste('Your account XX1234 is debited with Rs. 5,000.');
    await env.services.detection.resolve(env.services.detection.review.single);
    expect(env.services.detection.review, isEmpty);
    expect((await (await env.services.database.db).query('bank_messages')).single['body'], '');
  });
}
