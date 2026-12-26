import 'package:flutter_test/flutter_test.dart';
import 'package:mana_daily/features/detection/message_parser.dart';

/// Made-up messages in the shapes banks commonly use. No real accounts or people.
void main() {
  final now = DateTime(2026, 12, 26, 14, 30);
  ParsedMessage? parse(String t, [String sender = '']) => parseBankMessage(t, sender: sender, received: now);

  test('the three examples from the specification', () {
    final credit = parse('Your account XX1234 is credited with Rs. 25,000.', 'VM-HDFCBK-S')!;
    expect((credit.kind, credit.amount, credit.digits, credit.bank, credit.date), (MessageKind.credit, 2500000, '1234', 'HDFC Bank', DateTime(2026, 12, 26)));
    final debit = parse('Your account XX1234 is debited with Rs. 5,000.')!;
    expect((debit.kind, debit.amount, debit.digits, debit.bank, debit.balance, debit.clear), (MessageKind.debit, 500000, '1234', null, null, false));
    final balance = parse('Available balance is Rs. 75,000.')!;
    expect((balance.kind, balance.amount, balance.balance, balance.clear), (MessageKind.balance, null, 7500000, false));
  });

  for (final (name, sender, text, kind, amount, digits, balance, ref, party) in [
    (
      'SBI UPI without a currency sign',
      'JD-SBIUPI-S',
      'Dear UPI user A/C X1234 debited by 500.0 on date 26Dec26 trf to RAVI KUMAR Refno 412345678901. If not u? call 1800111109. -SBI',
      MessageKind.debit,
      50000,
      '1234',
      null,
      '412345678901',
      'RAVI KUMAR',
    ),
    (
      'HDFC sent',
      'VM-HDFCBK-S',
      'Sent Rs.250.00\nFrom HDFC Bank A/C *5678\nTo SWIGGY\nOn 26/12/26\nRef 436012345678\nNot You? Call 18002586161',
      MessageKind.debit,
      25000,
      '5678',
      null,
      '436012345678',
      'SWIGGY',
    ),
    (
      'HDFC credit with balance',
      'AD-HDFCBK',
      'Update! INR 45,000.00 deposited in HDFC Bank A/c XX5678 on 25-DEC-26 for NEFT Cr-SALARY DEC. Avl bal INR 61,234.50. Cheque deposits in A/C are subject to clearing',
      MessageKind.credit,
      4500000,
      '5678',
      6123450,
      '',
      '',
    ),
    (
      'ICICI debit naming the receiver',
      'JM-ICICIT-S',
      'ICICI Bank Acct XX123 debited for Rs 1,250.00 on 26-Dec-26; MEDPLUS credited. UPI:436098765432. Call 18002662 for dispute.',
      MessageKind.debit,
      125000,
      '123',
      null,
      '436098765432',
      'MEDPLUS',
    ),
    (
      'Axis lines',
      'AX-AXISBK-S',
      'INR 90.00 debited\nA/c no. XX4321\n26-12-26, 10:15:20\nUPI/P2M/436011112222/IRCTC\nNot you? SMS BLOCKUPI',
      MessageKind.debit,
      9000,
      '4321',
      null,
      '436011112222',
      'IRCTC',
    ),
    (
      'Kotak received',
      'VM-KOTAKB-S',
      'Received Rs.700.00 in your Kotak Bank AC X9999 from ravi@upi on 26-12-26.UPI Ref:436033334444.',
      MessageKind.credit,
      70000,
      null,
      null,
      '436033334444',
      'ravi@upi',
    ),
    ('balance before the amount', 'VK-CANBNK-S', 'Available balance Rs. 9,500.00 in A/c XX7777 after Rs. 500.00 withdrawn at ATM on 26/12/2026', MessageKind.debit, 50000, '7777', 950000, '', 'ATM'),
  ]) {
    test(name, () {
      final m = parse(text, sender)!;
      expect((m.kind, m.amount, m.digits, m.balance, m.reference, m.party), (kind, amount, digits ?? m.digits, balance, ref, party));
    });
  }

  test('a one-rupee payment is read in every bank format we know', () {
    final wrong = <String>[];
    for (final (sender, text) in [
      ('JD-SBIUPI-S', 'Dear UPI user A/C X1234 debited by 1.0 on date 26Dec26 trf to RAVI KUMAR Refno 436012345678. If not u? call 1800111109. -SBI'),
      ('JD-SBIUPI-S', 'Dear UPI user A/C X1234 debited by 1 on date 26Dec26 trf to RAVI Refno 436012345678 If not u? call-1800111109 for other services-18001234-SBI'),
      ('VM-HDFCBK-S', 'Sent Rs.1.00\nFrom HDFC Bank A/C *5678\nTo RAVI KUMAR\nOn 26/12/26\nRef 436012345678\nNot You?\nCall 18002586161/SMS BLOCK UPI to 7308080808'),
      ('JM-ICICIT-S', 'ICICI Bank Acct XX123 debited for Rs 1.00 on 26-Dec-26; RAVI KUMAR credited. UPI:436098765432. Call 18002662 for dispute. SMS BLOCK 123 to 9215676766.'),
      ('AX-AXISBK-S', 'INR 1.00 debited\nA/c no. XX4321\n26-12-26, 10:15:20\nUPI/P2A/436011112222/RAVI KUMAR\nNot you? SMS BLOCKUPI Cust ID to 919951860002\nAxis Bank'),
      ('VM-KOTAKB-S', 'Sent Rs.1.00 from Kotak Bank AC X9999 to ravi@okaxis on 26-12-26.UPI Ref 436033334444. Not you, https://kotak.com/KBANKT/Fraud'),
      ('VM-UNIONB-S', 'A/c *7777 Debited for Rs:1.00 on 26-12-2026 10:15:20 by Mob Bk ref no 436033334444 Avl Bal Rs:500.10.If not you, Call 1800222243 -Union Bank of India'),
      ('VK-CANBNK-S', 'An amount of INR 1.00 has been DEBITED to your account XXX777 on 26/12/2026. Total Avail.bal INR 500.10. - Canara Bank'),
      ('VK-CANBNK-S', 'Rs.1.00 paid thru A/C XX7777 on 26-12-26 10:15:20 to RAVI KUMAR, UPI Ref 436033334444. If not done, SMS BLOCKUPI to 9901771222.-Canara Bank'),
      ('VM-BOBTXN-S', 'Rs.1.00 Dr. from A/C XXXXXX7777 and Cr. to ravi@ybl. Ref:436033334444. AvlBal:Rs500.10(2026:12:26 10:15:20). Not you? Call 18005700 -BOB'),
      ('VM-PNBSMS-S', 'A/c XX7777 debited INR 1.00 Dt 26-12-26 10:15 thru UPI:436033334444.Bal INR 500.10 Not u?Fwd this SMS to 9264092640 to block UPI.-PNB'),
      ('VM-INDBNK-S', 'A/c *7777 debited Rs. 1.00 on 26-12-26 to RAVI KUMAR. UPI:436033334444. Not you? SMS BLOCK to 9289592895, Dial 1930 for Cyber Fraud - Indian Bank'),
      ('VM-BOIIND-S', 'Rs.1.00 debited A/cXX7777 and credited to RAVI KUMAR via UPI Ref No 436033334444 on 26Dec26. Call 18001031906, if not done by you. -BOI'),
      ('VM-CENTBK-S', 'A/c XX7777 debited by Rs. 1.00 Total Bal: Rs. 500.10 CR Clr Bal: Rs. 500.10 CR. 26-12-2026 10:15. Never Share OTP/PIN/CVV-Central Bank of India'),
      ('VM-IDFCFB-S', 'Your A/C XXXXXXX7777 is debited by INR 1.00 on 26/12/26 10:15. New Bal :INR 500.10. RRN 436033334444 IDFC FIRST Bank'),
      ('VM-INDUSB-S', 'A/C *XX7777 debited by Rs 1.00 towards ravi@ybl. RRN:436033334444. Avl Bal:500.10. Not you? call 18602677777 - IndusInd Bank'),
      ('VM-IOBCHN-S', 'Your a/c no. XXXXX77 debited for Rs.1.00 on 2026-12-26 and credited to a/c RAVI (UPI Ref no 436033334444)-IOB'),
      ('VM-FEDBNK-S', 'Rs 1.00 debited via UPI on 26-12-2026 10:15:20 to VPA ravi@ybl.Ref No 436033334444.Small txns?Use UPI Lite!-Federal Bank'),
      ('VM-IPBMSG-S', 'A/C X7777 Debit Rs.1.00 for UPI to ravi kumar on 26-12-26 Ref 436033334444. Avl Bal Rs.500.10. If not you? SMS FREEZE "full a/c no" to 7738062873-IPPB'),
      ('VM-APGVBK-S', 'Your A/c XXXX7777 has been debited with Rs.1.00 on 26-12-2026 by UPI. Avl Bal Rs.500.10 -APGVB'),
      ('VM-TGBANK-S', 'Dear Customer, Your a/c no. XXXX7777 is debited for Rs.1.00 on 26-12-26 and a/c XXXX9999 credited (IMPS Ref no 436033334444)-TGB'),
      ('VM-HDFCBK-S', 'Money Transfer:Rs 1.00 from HDFC Bank A/c **5678 on 26-12-26 to RAVI UPI: 436033334444 Not you? Call 18002586161'),
      ('AD-YESBNK-S', 'Rs.1.00 debited from YES BANK A/c X7777 for UPI/436033334444/To:ravi@ybl on 26-12-26'),
      ('VM-KVBANK-S', 'Your account no. XX7777 is debited for INR 1.00 on 26-12-26 10:15:20 (UPI/436033334444) Avail Bal INR 500.10 -KVB'),
    ]) {
      final m = parse(text, sender);
      if (m?.kind != MessageKind.debit || m?.amount != 100 || (m!.balance != null && m.balance != 50010) || (!m.clear && !text.contains('Federal'))) {
        wrong.add('$sender ${m?.kind} ${m?.amount} ${m?.balance} ${m?.digits} ${m?.clear}');
      }
    }
    expect(wrong, isEmpty);
  });

  test('a card payment never points at a bank account, and a limit is not a balance', () {
    final m = parse('Rs 2,499.00 spent on your SBI Credit Card ending 4455 at AMAZON on 26/12/26. Avl limit Rs 50,000.00', 'VM-SBICRD-S')!;
    expect((m.kind, m.amount, m.isCard, m.digits, m.balance, m.category, m.clear), (MessageKind.debit, 249900, true, null, null, 'Shopping', true));
  });

  test('balance only', () {
    final m = parse('Dear Customer, Avl Bal in A/c XX1234 as on 26-12-26 is INR 1,02,345.67', 'VM-SBIINB')!;
    expect((m.kind, m.balance, m.digits, m.clear), (MessageKind.balance, 10234567, '1234', true));
  });

  test('EMI notices give amount, date and lender', () {
    final a = parse('Your EMI of Rs. 3,150 for Loan A/c XX8899 is due on 05/01/2027. Please keep sufficient funds.', 'VM-BAJAJF-S')!;
    expect((a.kind, a.amount, a.dueDate, a.lender, a.clear), (MessageKind.emiDue, 315000, DateTime(2027, 1, 5), 'Bajaj Finance', true));
    final b = parse('HDFC Bank: EMI of INR 12,000.00 will be debited from A/c XX5678 on 5th Jan. Maintain balance.')!;
    expect((b.kind, b.amount, b.dueDate, b.lender), (MessageKind.emiDue, 1200000, DateTime(2027, 1, 5), 'HDFC Bank'));
    final paid = parse('Rs 3,150 debited from A/c XX1234 on 05-12-26 towards EMI', 'VM-HDFCBK')!;
    expect((paid.kind, paid.category), (MessageKind.debit, 'Loan / EMI'));
  });

  for (final (why, text) in [
    ('OTP', '123456 is your OTP for a transaction of Rs 500 debited at AMAZON. Do not share.'),
    ('OTP at the end', 'OTP for payment of INR 500.00 at Flipkart is 987654'),
    ('failed', 'Your UPI payment of Rs 500 from A/c XX1234 failed. Amount if debited will be refunded.'),
    ('declined', 'Transaction of Rs 900 on A/c XX1234 declined due to insufficient balance'),
    ('money request', 'RAVI has requested Rs 500 from you. Once approved it will be debited from A/c XX1234'),
    ('advert', 'You are eligible for a pre-approved loan of Rs 5,00,000! Apply now'),
    ('plain future debit', 'Rs 199 will be debited from A/c XX1234 on 28-12-26 for your subscription'),
    ('shop receipt', 'We have received your payment of Rs 4,500 towards your loan. Thank you'),
    ('card bill', 'Payment of Rs 5,000 credited to your Credit Card ending 4455'),
    ('minimum balance', 'Maintain minimum balance of Rs 1,000 in your account'),
    ('chat', 'Bring milk, I will give you Rs 50'),
  ]) {
    test('ignores: $why', () => expect(parse(text), isNull));
  }

  test('a warning about OTP does not hide a real debit', () {
    expect(parse('Rs 500 debited from A/c XX1234 on 26-12-26. Never share OTP. Call 18001234', 'VM-HDFCBK')?.amount, 50000);
  });

  test('categories', () {
    String c(String party) => parse('Rs 100 debited from A/c XX1234 on 26-12-26 to $party', 'VM-HDFCBK')!.category;
    expect(
      [
        for (final p in ['ZOMATO', 'HPCL PUMP', 'Apollo Pharmacy', 'Flipkart', 'Vidya School', 'House Rent', 'Someone']) c(p),
      ],
      ['Food', 'Fuel', 'Health', 'Shopping', 'Education', 'Rent', 'Other'],
    );
    expect(parse('A/c XX1234 credited with Rs 45,000 SALARY DEC', 'VM-HDFCBK')!.category, 'Salary');
  });
}
