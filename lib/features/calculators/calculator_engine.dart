import 'dart:math' as math;

import '../../core/utils/dates.dart';

/// Pure calculator logic. No Flutter, no storage.

class EmiResult {
  const EmiResult(this.emi, this.principal, this.months);
  final double emi, principal;
  final int months;
  double get total => emi * months;
  double get interest => total - principal;
}

EmiResult calculateEmi(double principal, double annualRate, int months) {
  final r = annualRate / 1200;
  if (r == 0) return EmiResult(principal / months, principal, months);
  final growth = math.pow(1 + r, months).toDouble();
  return EmiResult(principal * r * growth / (growth - 1), principal, months);
}

class GstResult {
  const GstResult(this.net, this.tax);
  final double net, tax;
  double get total => net + tax;
  double get half => tax / 2;
}

GstResult calculateGst(double amount, double rate, {required bool inclusive}) {
  if (!inclusive) return GstResult(amount, amount * rate / 100);
  final net = amount * 100 / (100 + rate);
  return GstResult(net, amount - net);
}

class AgeResult {
  const AgeResult(this.span, this.totalDays, this.nextBirthday, this.daysToBirthday);
  final CalendarSpan span;
  final int totalDays, daysToBirthday;
  final DateTime nextBirthday;
}

AgeResult calculateAge(DateTime birth, DateTime on) {
  final next = nextAnniversary(birth, on);
  return AgeResult(calendarSpan(birth, on), daysBetween(birth, on), next, daysBetween(on, next));
}

double percentOf(double percent, double value) => value * percent / 100;
double whatPercent(double part, double whole) => part / whole * 100;
double percentChange(double from, double to) => (to - from) / from.abs() * 100;

class DiscountResult {
  const DiscountResult(this.price, this.finalPrice);
  final double price, finalPrice;
  double get saved => price - finalPrice;
  double get effectivePercent => saved / price * 100;
}

/// The extra discount applies to the already reduced price, as shops do.
DiscountResult calculateDiscount(double price, double percent, [double extraPercent = 0]) => DiscountResult(price, price * (1 - percent / 100) * (1 - extraPercent / 100));

class InterestResult {
  const InterestResult(this.principal, this.interest);
  final double principal, interest;
  double get total => principal + interest;
}

InterestResult simpleInterest(double principal, double annualRate, double years) => InterestResult(principal, principal * annualRate * years / 100);

InterestResult compoundInterest(double principal, double annualRate, double years, int timesPerYear) =>
    InterestResult(principal, principal * (math.pow(1 + annualRate / 100 / timesPerYear, timesPerYear * years) - 1));

class DateDifference {
  const DateDifference(this.span, this.days);
  final CalendarSpan span;
  final int days;
  int get weeks => days ~/ 7;
  int get weekRemainder => days % 7;
}

/// Works in either order. [includeEnd] counts both the first and last day.
DateDifference dateDifference(DateTime a, DateTime b, {bool includeEnd = false}) {
  final from = a.isAfter(b) ? b : a;
  final to = addDays(a.isAfter(b) ? a : b, includeEnd ? 1 : 0);
  return DateDifference(calendarSpan(from, to), daysBetween(from, to));
}
