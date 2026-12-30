import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:maviq/core/utils/dates.dart';
import 'package:maviq/features/accounts/bank_account.dart';
import 'package:maviq/features/detection/detection_repository.dart';
import 'package:maviq/features/detection/inbox.dart';
import 'package:maviq/features/expenses/money_transaction.dart';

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

  Future<Outcome> sms(String text, {String sender = 'VM-HDFCBK-S', DateTime? at, MessageOrigin origin = MessageOrigin.sms, bool chat = false}) =>
      repo.process(IncomingMessage(text: text, sender: sender, time: at ?? now, origin: origin, chat: chat));
  Future<Outcome> app(String text, {String package = 'com.phonepe.app', DateTime? at, bool chat = false}) =>
      repo.process(IncomingMessage(text: text, time: at ?? now, origin: MessageOrigin.app, app: package, chat: chat));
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
    expect((rows.single['transaction_id'], rows.single['kind'], rows.single['amount'], rows.single['source']), (t.id, 'debit', 50000, 'sms'));
    expect((await repo.messagesOf(t.id!)).single.text, startsWith('Rs 500.00 debited'));
  });

  test('SMS apps show every message as a chat: the sender decides', () async {
    const text = 'Rs 955.00 credited to A/c XX1234 from VPA ravi@ybl. UPI Ref 436099998888. Avl Bal Rs 5,000.00';
    expect(await sms(text, chat: true, sender: '+91 98765 43210'), Outcome.review);
    expect(await sms(text.replaceAll('8888', '7777').replaceAll('955', '956'), chat: true), Outcome.added);
    await reload();
    expect((all().single.isIncome, all().single.amount), (true, 95600));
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

  test('an SBI credit goes straight into its account', () async {
    expect(await sms('Your A/C XXXXX121234 Credited INR 500.00 on ${dateKey(now)} -Deposit by transfer from RAVI. Avl Bal INR 60,000.00-SBI', sender: 'AD-CBSSBI-S'), Outcome.added);
    await reload();
    expect((all().single.isIncome, all().single.amount, all().single.accountId), (true, 50000, banks().single.id));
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

  group('payment apps', () {
    const received = 'RAVI KUMAR\nhas sent ₹500 to your bank account', bank = 'Rs 500 credited to A/c XX1234 from VPA ravi@ybl. UPI Ref 436011112222. Avl Bal Rs 900.00';
    test('money received in PhonePe is added by itself', () async {
      expect(await app(received), Outcome.added);
      await reload();
      final t = all().single;
      expect((t.isIncome, t.amount, t.note, t.sourceApp, t.detected, t.accountId), (true, 50000, 'RAVI KUMAR', 'com.phonepe.app', true, null));
    });
    test('the app and the bank SMS are one payment, whichever comes first', () async {
      for (final appFirst in [true, false]) {
        final at = now.subtract(Duration(days: appFirst ? 0 : 5)), later = at.add(const Duration(minutes: 1));
        final ref = appFirst ? bank : bank.replaceAll('436011112222', '436099998888');
        expect(await (appFirst ? app(received, at: at) : sms(ref, at: at)), Outcome.added);
        expect(await (appFirst ? sms(ref, at: later) : app(received, at: later)), Outcome.repeated);
      }
      await reload();
      expect(all(), hasLength(2));
      for (final t in all()) {
        expect((t.sourceApp, t.reference.length, t.accountId), ('com.phonepe.app', 12, banks().single.id));
        expect(await repo.messagesOf(t.id!), hasLength(2));
      }
      expect(banks().single.balance, 90000);
    });
    test('a second payment of the same amount is not swallowed', () async {
      await app(received);
      await sms(bank, at: now.add(const Duration(seconds: 20)));
      expect(await sms(bank.replaceAll('436011112222', '436099998888'), at: now.add(const Duration(minutes: 2))), Outcome.added);
      expect(await app(received, at: now.add(const Duration(hours: 1))), Outcome.review);
      expect(await app(received.replaceAll('RAVI', 'SITA'), package: 'net.one97.paytm', at: now.add(const Duration(hours: 2))), Outcome.added);
      await reload();
      expect(all(), hasLength(3));
    });
    test('the same person sending the same amount another day is a new payment', () async {
      expect(await app(received, at: now.subtract(const Duration(days: 1))), Outcome.added);
      expect(await app(received), Outcome.added);
    });
    test('two apps with the same amount are asked about, not merged', () async {
      await app(received);
      expect(await app('Google Pay\nSITA paid you ₹500', package: 'com.google.android.apps.nbu.paisa.user', at: now.add(const Duration(minutes: 1))), Outcome.review);
    });
    test('a chat message, or an app not on the list, is never added by itself', () async {
      expect(await app('RAVI KUMAR sent you ₹500', chat: true), Outcome.review);
      expect(await app('RAVI KUMAR sent you ₹900', package: 'com.example.fake'), Outcome.review);
    });
    test('money received in a chat-like alert waits for review as a credit, with its sender', () async {
      expect(await app('RAVI KUMAR\nhas sent ₹500 to your State Bank of India account', chat: true), Outcome.review);
      final p = (await repo.pending()).single.parsed!;
      expect((p.isIncome, p.amount, p.party), (true, 50000, 'RAVI KUMAR'));
    });
    test('a failed payment is listed once and never counted', () async {
      expect(await app('Payment failed\nPayment of ₹500 to RAVI KUMAR failed'), Outcome.added);
      expect(await sms('Your UPI payment of Rs 500 from A/c XX1234 failed', at: now.add(const Duration(minutes: 1))), Outcome.repeated);
      expect(await sms('Your payment of Rs 700 failed', sender: '+91 98765 43210'), Outcome.ignored);
      await reload();
      expect(all(), isEmpty);
      expect((await repo.failed()).single.amount, 50000);
    });
    test('a refund is kept apart from income', () async {
      await sms('Refund of Rs 500 from AMAZON has been credited to your A/c XX1234');
      await reload();
      expect((all().single.isRefund, all().single.isIncome), (true, true));
    });
    test('deleting a payment, the texts or everything leaves no text, and nothing comes back', () async {
      await app(received);
      await reload();
      await env.services.transactions.save(MoneyTransaction(isIncome: false, amount: 100, category: 'Food', method: 'Cash', date: dateOnly(now), createdAt: now));
      await env.services.transactions.remove(all().firstWhere((t) => t.detected).id!);
      Future<bool> anyText() async => (await (await env.services.database.db).query('bank_messages')).any((r) => r['body'] != '' || r['party'] != '');
      expect(await anyText(), isFalse);
      expect(await app(received), Outcome.repeated);
      await app('Paid ₹20 to SITA');
      expect(await anyText(), isTrue);
      await env.services.detection.forgetTexts();
      expect(await anyText(), isFalse);
      expect(all(), hasLength(1));
      await env.services.detection.deleteTracked();
      expect(all().single.detected, isFalse, reason: 'what the user typed stays');
    });
    test('texts are not in a backup or an export', () async {
      await app(received);
      final files = await env.services.backup.exportCsv();
      expect(utf8.decode(await env.services.backup.create()), isNot(contains('has sent')));
      expect([for (final f in files.values) utf8.decode(f)].join(), isNot(contains('has sent')));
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
