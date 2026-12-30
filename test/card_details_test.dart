import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:maviq/features/accounts/bank_account.dart';
import 'package:maviq/features/accounts/card_details.dart';

import 'helpers.dart';

// Well-known test numbers, not real cards.
const visa = '4111111111111111';

void main() {
  test('the company is known from the first digits', () {
    for (final (number, network) in const [
      ('4', CardNetwork.visa),
      ('5555 5555 5555 4444', CardNetwork.mastercard),
      ('2223003122003222', CardNetwork.mastercard),
      ('2220', null),
      ('378282246310005', CardNetwork.amex),
      ('6073 84', CardNetwork.rupay),
      ('6521', CardNetwork.rupay),
      ('8172', CardNetwork.rupay),
      ('5085', CardNetwork.rupay),
      ('6011111111111117', CardNetwork.discover),
      ('3530111333300000', CardNetwork.jcb),
      ('30569309025904', CardNetwork.diners),
      ('5018', CardNetwork.maestro),
      ('', null),
      ('60', null),
      ('9', null),
    ]) {
      expect(CardNetwork.of(number), network, reason: number);
    }
  });

  test('numbers are checked and laid out', () {
    expect((validCardNumber(visa), validCardNumber('4111111111111112'), validCardNumber('4111')), (true, false, false));
    expect(groupCardNumber(visa), '4111 1111 1111 1111');
    expect(groupCardNumber('378282246310005'), '3782 822463 10005');
    expect([for (final s in ['8', '08', '082', '08/28', '1', '12305']) formatExpiry(s)], ['08', '08', '08/2', '08/28', '1', '12/30']);
    expect((validExpiry('12/30'), validExpiry('13/30'), validExpiry('12/3')), (true, false, false));
  });

  group('storage', () {
    late TestEnv env;
    setUp(() async => env = await createEnv());
    tearDown(() => env.close());

    BankAccount account(String bank, [int day = 1]) => BankAccount(bank: bank, lastDigits: '9012', createdAt: DateTime(2026, 1, day));
    const details = CardDetails(accountNumber: '123456789012', cardNumber: visa, expiry: '08/28', cvc: '737');

    test('full numbers are never in a backup or an export', () async {
      final s = env.services;
      await s.accounts.saveWith(account('SBI'), details);
      expect(env.secrets.values, hasLength(1));
      final out = [utf8.decode(await s.backup.create()), for (final f in (await s.backup.exportCsv()).values) utf8.decode(f)].join();
      expect(out, contains('SBI'));
      for (final secret in ['123456789012', visa, '08/28', '737"', '1111']) {
        expect(out, isNot(contains(secret)));
      }
    });

    test('they go with their account, and survive restoring a backup that has it', () async {
      final s = env.services, p = s.accounts;
      await p.saveWith(account('SBI'), details);
      final file = await s.backup.create();
      await p.saveWith(account('HDFC', 2), details);
      await s.backup.restore(file);
      await s.reloadAfterRestore();
      expect(env.secrets.values, hasLength(1), reason: 'HDFC is gone');
      expect((await p.details(p.items.single))?.cvc, '737');
      expect(p.faceOf(p.items.single)?.lastDigits, '1111');
      await p.remove(p.items.single.id!);
      expect(env.secrets.values, isEmpty);
    });

    test('banks created at the same moment keep their own card', () async {
      final p = env.services.accounts;
      await p.saveWith(account('SBI'), details);
      await p.saveWith(account('HDFC'), const CardDetails(cardNumber: '5555555555554444'));
      await p.save(account('Axis'));
      expect([for (final a in p.items) p.faceOf(a)?.lastDigits], ['1111', '4444', null]);
      await p.remove(p.items[1].id!);
      expect([for (final a in p.items) p.faceOf(a)?.lastDigits], ['1111', null]);
    });

    test('emptying the fields deletes the entry', () async {
      final p = env.services.accounts;
      await p.saveWith(account('SBI'), details);
      await p.saveWith(p.items.single, const CardDetails());
      expect((env.secrets.values.isEmpty, p.faceOf(p.items.single), p.items.length), (true, null, 1));
    });
  });
}
