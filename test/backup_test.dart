import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:maviq/core/utils/dates.dart';
import 'package:maviq/features/expenses/money_transaction.dart';
import 'package:maviq/features/notes/note.dart';
import 'package:maviq/features/savings/savings_goal.dart';
import 'package:maviq/features/walking/step_repository.dart';
import 'package:maviq/shared/services/backup_service.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  final now = DateTime.now();
  setUp(() async => env = await createEnv());
  tearDown(() => env.close());

  Note note(String title) => Note(title: title, body: 'బాడీ, "quoted"', category: 'Other', createdAt: now, updatedAt: now);
  Matcher fails(String part) => throwsA(isA<BackupException>().having((e) => e.message, 'message', contains(part)));

  test('round trip restores data, links and settings', () async {
    final s = env.services;
    await s.notes.save(note('Original'));
    final goal = await s.savings.save(SavingsGoal(name: 'G', target: 100, createdAt: now));
    await s.savings.contribute(Contribution(goalId: goal, amount: 50, date: dateOnly(now)));
    await s.settings.setCurrency('USD');
    final file = await s.backup.create();
    expect(s.backup.inspect(file).records, 3);

    await s.notes.remove(s.notes.items.single.id!);
    await s.notes.save(note('Later'));
    await s.savings.remove(goal);
    await s.settings.setCurrency('EUR');
    await s.backup.restore(file);
    await s.reloadAfterRestore();

    expect(s.notes.items.single.title, 'Original');
    expect(s.savings.saved(goal), 50);
    expect(s.settings.currency.code, 'USD');

    final safety = (await s.backup.localBackups()).single;
    await s.backup.restore(await safety.readAsBytes());
    await s.reloadAfterRestore();
    expect(s.notes.items.single.title, 'Later', reason: 'the safety copy brings the replaced data back');
  });

  test('a backup from before payment sources can still be restored', () async {
    final s = env.services;
    await s.transactions.save(MoneyTransaction(isIncome: true, amount: 500, category: 'Salary', method: 'UPI', date: dateOnly(now), createdAt: now));
    final json = jsonDecode(utf8.decode(await s.backup.create())) as Map<String, Object?>;
    json['database_version'] = 5;
    for (final r in (json['tables']! as Map)['transactions'] as List) {
      (r as Map).remove('source_app');
    }
    await s.backup.restore(utf8.encode(jsonEncode(json)));
    await s.reloadAfterRestore();
    expect((s.transactions.items.single.amount, s.transactions.items.single.sourceApp), (500, ''));
  });

  test('bad files are refused and change nothing', () async {
    final s = env.services;
    await s.notes.save(note('Safe'));
    final good = jsonDecode(utf8.decode(await s.backup.create())) as Map<String, Object?>;
    Uint8List file(Map<String, Object?> changes) => utf8.encode(jsonEncode({...good, ...changes}));

    await expectLater(s.backup.restore(utf8.encode('hello')), fails('not a MAVIQ'));
    await expectLater(s.backup.restore(Uint8List.fromList([0xff, 0xfe, 0x00])), fails('not a MAVIQ'));
    await expectLater(s.backup.restore(file({'app': 'x'})), fails('not a MAVIQ'));
    await expectLater(s.backup.restore(file({'database_version': 99})), fails('newer version'));
    await expectLater(s.backup.restore(file({'tables': <String, Object?>{}})), fails('damaged'));
    final tables = {...good['tables']! as Map<String, Object?>};
    // Valid shape, but the parent goal is missing.
    tables['savings_contributions'] = [
      {'id': 1, 'goal_id': 77, 'amount': 5, 'date': '2024-01-01', 'note': ''},
    ];
    await expectLater(s.backup.restore(file({'tables': tables})), fails('damaged'));
    await s.notes.load();
    expect(s.notes.items.single.title, 'Safe');
  });

  test("the phone's step sensor state is not backed up", () async {
    final r = StepRepository(env.services.database);
    await r.applyReading(500, now);
    final json = jsonDecode(utf8.decode(await env.services.backup.create())) as Map<String, Object?>;
    expect((json['tables']! as Map)['user_settings'], isEmpty);
    await env.services.backup.restore(await env.services.backup.create());
    await r.applyReading(520, now.add(const Duration(seconds: 1)));
    expect((await r.all()).fold<int>(0, (a, l) => a + l.steps), 20);
  });

  test('CSV export escapes text and writes money in rupees', () async {
    final s = env.services;
    await s.notes.save(note('=SUM(A1)'));
    await s.transactions.save(MoneyTransaction(isIncome: false, amount: 12345, category: 'Food', method: 'UPI', date: dateOnly(now), createdAt: now));
    final files = await s.backup.exportCsv();
    expect(files.keys, unorderedEquals(['notes.csv', 'transactions.csv']));
    expect(utf8.decode(files['transactions.csv']!), contains('123.45'));
    expect(utf8.decode(files['notes.csv']!), allOf(contains("'=SUM(A1)"), contains('"బాడీ, ""quoted"""')));
  });
}
