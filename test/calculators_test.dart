import 'package:flutter_test/flutter_test.dart';
import 'package:mana_daily/core/utils/dates.dart';
import 'package:mana_daily/core/utils/money.dart';
import 'package:mana_daily/core/widgets/form_kit.dart';
import 'package:mana_daily/features/bmi/bmi.dart';
import 'package:mana_daily/features/calculators/calculator_engine.dart';
import 'package:mana_daily/features/loans/loan.dart';
import 'package:mana_daily/features/walking/step_math.dart';

void main() {
  group('EMI', () {
    test('matches the standard published example', () {
      // 10 lakh at 8.5% for 20 years is 8,678.23 a month.
      final r = calculateEmi(1000000, 8.5, 240);
      expect(r.emi, closeTo(8678.23, 0.01));
      expect(r.interest, closeTo(1082775.6, 2));
    });
    test('zero interest divides evenly', () {
      final r = calculateEmi(12000, 0, 12);
      expect(r.emi, 1000);
      expect(r.interest, 0);
    });
  });

  group('GST', () {
    test('adds tax', () {
      final r = calculateGst(1000, 18, inclusive: false);
      expect((r.net, r.tax, r.total, r.half), (1000, 180, 1180, 90));
    });
    test('extracts tax', () {
      final r = calculateGst(1180, 18, inclusive: true);
      expect(r.net, closeTo(1000, 1e-9));
      expect(r.tax, closeTo(180, 1e-9));
    });
  });

  group('Age and dates', () {
    CalendarSpan span(DateTime a, DateTime b) => calendarSpan(a, b);
    void expectSpan(CalendarSpan s, int y, int m, int d) => expect((s.years, s.months, s.days), (y, m, d));

    test('ordinary age', () => expectSpan(span(DateTime(1990, 5, 15), DateTime(2024, 8, 20)), 34, 3, 5));
    test('day before the birthday', () => expectSpan(span(DateTime(2000, 6, 10), DateTime(2024, 6, 9)), 23, 11, 30));
    test('month ends clamp', () => expectSpan(span(DateTime(2024, 1, 31), DateTime(2024, 3, 1)), 0, 1, 1));
    test('leap-day birthday', () {
      final r = calculateAge(DateTime(2004, 2, 29), DateTime(2023, 2, 28));
      expect(r.nextBirthday, DateTime(2023, 2, 28));
      expect(nextAnniversary(DateTime(2004, 2, 29), DateTime(2024, 1, 1)), DateTime(2024, 2, 29));
    });
    test('same day is zero', () => expect(calculateAge(DateTime(2020, 1, 1), DateTime(2020, 1, 1)).totalDays, 0));
    test('total days cross a leap year', () => expect(daysBetween(DateTime(2024, 1, 1), DateTime(2025, 1, 1)), 366));
    test('difference works in either order and can include the end', () {
      final a = DateTime(2024, 1, 1), b = DateTime(2024, 1, 31);
      expect(dateDifference(a, b).days, 30);
      expect(dateDifference(b, a).days, 30);
      expect(dateDifference(a, b, includeEnd: true).days, 31);
      expect((dateDifference(a, b).weeks, dateDifference(a, b).weekRemainder), (4, 2));
    });
  });

  test('Percentage', () {
    expect(percentOf(15, 200), 30);
    expect(whatPercent(45, 60), 75);
    expect(percentChange(80, 100), 25);
    expect(percentChange(100, 80), -20);
    expect(percentChange(-50, -25), 50);
  });

  test('Discount applies the extra percentage to the reduced price', () {
    final r = calculateDiscount(1000, 20, 10);
    expect(r.finalPrice, closeTo(720, 1e-9));
    expect(r.saved, closeTo(280, 1e-9));
    expect(r.effectivePercent, closeTo(28, 1e-9));
  });

  test('Interest', () {
    expect(simpleInterest(10000, 12, 2).interest, 2400);
    expect(compoundInterest(10000, 10, 2, 1).interest, closeTo(2100, 1e-6));
    expect(compoundInterest(10000, 12, 1, 12).interest, closeTo(1268.25, 0.01));
  });

  test('BMI and categories', () {
    expect(calculateBmi(170, 65).value, closeTo(22.49, 0.01));
    BmiCategory cat(double v) => BmiResult(v, 0, 0).category;
    expect(
      [cat(18.4), cat(18.5), cat(24.9), cat(25), cat(29.9), cat(30)],
      [BmiCategory.underweight, BmiCategory.normal, BmiCategory.normal, BmiCategory.overweight, BmiCategory.overweight, BmiCategory.obese],
    );
    // Shown as 25.0, so it must not be labelled Normal.
    expect(cat(24.96), BmiCategory.overweight);
    expect(feetToCm(5, 7), closeTo(170.18, 0.001));
  });

  group('Loan ledger', () {
    final loan = Loan(id: 1, name: 'a', lender: 'b', principal: 10000000, rate: 12, months: 12, emi: toMinor(calculateEmi(100000, 12, 12).emi), start: DateTime(2024));
    LoanPayment pay(int month, int amount) => LoanPayment(loanId: 1, amount: amount, date: DateTime(2024, 1 + month, 5));

    test('first month splits into interest and principal', () {
      final l = LoanLedger(loan, [pay(1, loan.emi)]);
      expect(l.interestPaid, 100000); // 1% of 1,00,000 rupees, in paise.
      expect(l.remaining, 10000000 + 100000 - loan.emi);
    });
    test('all EMIs close the loan', () => expect(LoanLedger(loan, [for (var i = 1; i <= 12; i++) pay(i, loan.emi)]).remaining, 0));
    test('two payments in a month are charged interest once', () {
      expect(LoanLedger(loan, [pay(1, 500000), pay(1, 500000)]).interestPaid, 100000);
    });
    test('a missed month is still charged', () => expect(LoanLedger(loan, [pay(2, loan.emi)]).interestPaid, 200000));
  });

  test('Steps', () {
    expect(stepsBetween(100, 150), 50);
    expect(stepsBetween(5000, 30), 30, reason: 'the phone restarted');
    expect(splitSteps(100, DateTime(2024, 1, 1, 10), DateTime(2024, 1, 1, 11)), {'2024-01-01': 100});
    expect(splitSteps(100, DateTime(2024, 1, 1, 23), DateTime(2024, 1, 2, 1)), {'2024-01-01': 50, '2024-01-02': 50});
    expect(splitSteps(101, DateTime(2024, 1, 1, 12), DateTime(2024, 1, 4, 12)).values.reduce((a, b) => a + b), 101);
    expect(splitSteps(0, DateTime(2024), DateTime(2024, 1, 2)), isEmpty);
  });

  test('Numbers and money', () {
    expect(parseNumber('1,25,000.50'), 125000.5);
    expect(parseNumber('1.2.3'), isNull);
    expect(parseNumber(''), isNull);
    expect(toMinor(19.99), 1999);
    expect(Currency.of('INR').minor(12500050), '₹1,25,000.50');
    expect(Currency.of('INR').minor(12500000), '₹1,25,000');
  });
}
