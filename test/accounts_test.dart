import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mana_daily/core/database/app_database.dart';
import 'package:mana_daily/core/database/schema.dart';
import 'package:mana_daily/core/utils/dates.dart';
import 'package:mana_daily/features/accounts/bank_account.dart';
import 'package:mana_daily/features/accounts/bank_account_repository.dart';
import 'package:mana_daily/features/expenses/money_transaction.dart';
import 'package:mana_daily/features/expenses/transaction_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  final now = DateTime.now(), today = dateOnly(now);
  setUp(() async => env = await createEnv());
  tearDown(() => env.close());

  BankAccount account(String bank, int? balance, {String digits = '', DateTime? at}) =>
      BankAccount(bank: bank, lastDigits: digits, balance: balance, balanceAt: balance == null ? null : at ?? now, createdAt: now);
  MoneyTransaction tx(int amount, {int? account, DateTime? created}) =>
      MoneyTransaction(isIncome: false, amount: amount, category: 'Other', method: 'UPI', date: today, accountId: account, createdAt: created ?? now);

  test('a transaction never changes a balance; it is only counted as newer', () async {
    final s = env.services, p = s.accounts;
    await p.save(account('SBI', 100000, digits: '1234'));
    await p.save(account('HDFC', null));
    final [a, b] = p.items;
    expect((p.total, p.known.length), (100000, 1));
    await s.transactions.save(tx(3000, account: a.id, created: now.subtract(const Duration(hours: 1))));
    await s.transactions.save(tx(4000, account: a.id, created: now.add(const Duration(minutes: 1))));
    await s.transactions.save(tx(5000, account: b.id));
    expect((p.items.first.balance, p.since(p.items.first), p.transactionsOf(a.id!).length, p.transactionsOf(b.id!).length), (100000, 1, 2, 1));
  });

  test('the total tells how old its oldest part is', () async {
    final old = now.subtract(const Duration(days: 9));
    await env.services.accounts.save(account('SBI', 100, at: now));
    await env.services.accounts.save(account('HDFC', 200, at: old));
    expect((env.services.accounts.total, env.services.accounts.totalSince), (300, old));
  });

  test('deleting an account keeps its transactions', () async {
    final s = env.services, p = s.accounts;
    await p.save(account('SBI', 0));
    await s.transactions.save(tx(100, account: p.items.single.id));
    await p.remove(p.items.single.id!);
    expect(s.transactions.items.single.accountId, isNull);
  });

  test('updating from versions 1 and 2 keeps entries, and only balances that were typed', () async {
    final path = '${env.dir.path}/old.db';
    Future<AppDatabase> at(int version) async => AppDatabase(path: path, factory: databaseFactoryFfi, migrations: {for (var v = 1; v <= version; v++) v: appMigrations[v]!});
    Map<String, Object?> row([Map<String, Object?> more = const {}]) => {
      'type': 'expense',
      'amount': 4200,
      'category': 'Food',
      'payment_method': 'UPI',
      'date': dateKey(today),
      'note': '',
      'created_at': now.toIso8601String(),
      ...more,
    };
    final v1 = await at(1);
    await (await v1.db).insert('transactions', row());
    await v1.close();
    final v2 = await at(2);
    for (final bank in ['Untouched', 'Linked']) {
      await (await v2.db).insert('bank_accounts', {'bank': bank, 'opening_balance': 5000, 'created_at': now.toIso8601String()});
    }
    await (await v2.db).insert('transactions', row({'account_id': 2}));
    await v2.close();
    final current = AppDatabase(path: path, factory: databaseFactoryFfi);
    final all = await TransactionRepository(current).all();
    expect((all.length, all.any((t) => t.detected)), (2, false));
    expect([for (final a in await BankAccountRepository(current).all()) (a.bank, a.balance)], [('Untouched', 5000), ('Linked', null)]);
    await current.close();
  });

  test('backup keeps accounts and links; a backup from version 1 still restores', () async {
    final s = env.services, p = s.accounts;
    await p.save(account('SBI', 99900, digits: '1234'));
    await s.transactions.save(tx(100, account: p.items.single.id));
    await s.detection.paste('Your account XX1234 is debited with Rs. 5,000.');
    final file = await s.backup.create();
    expect(utf8.decode(file), isNot(contains('is debited with')), reason: 'message text never leaves in a backup');
    await p.remove(p.items.single.id!);
    await s.backup.restore(file);
    await s.reloadAfterRestore();
    expect((p.items.single.balance, s.transactions.items.single.accountId), (99900, p.items.single.id));

    final v1 = jsonDecode(utf8.decode(file)) as Map<String, Object?>;
    v1['database_version'] = 1;
    final tables = v1['tables']! as Map<String, Object?>..remove('bank_accounts');
    for (final row in tables['transactions']! as List) {
      (row as Map)
        ..remove('account_id')
        ..remove('source')
        ..remove('reference');
    }
    await s.backup.restore(utf8.encode(jsonEncode(v1)));
    await s.reloadAfterRestore();
    expect((p.items.length, s.transactions.items.single.amount), (0, 100));
  });
}
