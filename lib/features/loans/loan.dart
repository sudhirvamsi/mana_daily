import '../../core/utils/dates.dart';
import '../../shared/models/entity.dart';

class Loan extends Entity {
  const Loan({this.id, required this.name, required this.lender, required this.principal, required this.rate, required this.months, required this.emi, required this.start, this.notes = ''});
  @override
  final int? id;
  final String name, lender, notes;
  final int principal, emi, months;

  /// Yearly interest rate in percent.
  final double rate;
  final DateTime start;

  factory Loan.fromMap(Map<String, Object?> m) => Loan(
    id: m['id'] as int,
    name: m['name']! as String,
    lender: m['lender']! as String,
    principal: m['principal']! as int,
    rate: (m['annual_rate']! as num).toDouble(),
    months: m['months']! as int,
    emi: m['emi']! as int,
    start: DateTime.parse(m['start_date']! as String),
    notes: m['notes']! as String,
  );

  @override
  Map<String, Object?> toMap() => {'id': id, 'name': name, 'lender': lender, 'principal': principal, 'annual_rate': rate, 'months': months, 'emi': emi, 'start_date': dateKey(start), 'notes': notes};
}

class LoanPayment extends Entity {
  const LoanPayment({this.id, required this.loanId, required this.amount, required this.date, this.note = ''});
  @override
  final int? id;
  final int loanId, amount;
  final DateTime date;
  final String note;

  factory LoanPayment.fromMap(Map<String, Object?> m) =>
      LoanPayment(id: m['id'] as int, loanId: m['loan_id']! as int, amount: m['amount']! as int, date: DateTime.parse(m['date']! as String), note: m['note']! as String);

  @override
  Map<String, Object?> toMap() => {'id': id, 'loan_id': loanId, 'amount': amount, 'date': dateKey(date), 'note': note};
}

/// Splits payments into interest and principal on a monthly reducing balance.
/// Interest is charged once per calendar month after the start month, and each
/// payment clears interest due before it reduces the principal.
class LoanLedger {
  LoanLedger(Loan loan, Iterable<LoanPayment> payments) {
    final sorted = [...payments]..sort((a, b) => a.date.compareTo(b.date));
    var balance = loan.principal.toDouble(), due = 0.0;
    var charged = 0;
    for (final p in sorted) {
      final month = (p.date.year - loan.start.year) * 12 + p.date.month - loan.start.month;
      if (month > charged) {
        due += balance * loan.rate / 1200 * (month - charged);
        charged = month;
      }
      final toInterest = p.amount < due ? p.amount.toDouble() : due;
      due -= toInterest;
      final toPrincipal = p.amount - toInterest;
      balance = balance > toPrincipal ? balance - toPrincipal : 0;
      paid += p.amount;
      interestPaid += toInterest;
    }
    remaining = (balance + due).round();
    // Rounded EMIs leave a few paise; treat under one rupee as settled.
    if (remaining < 100) remaining = 0;
  }
  int paid = 0;
  double interestPaid = 0;

  /// Outstanding principal plus unpaid interest, as of the last payment.
  late int remaining;
  int get principalPaid => paid - interestPaid.round();
}
