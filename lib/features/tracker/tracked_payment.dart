import '../../core/utils/dates.dart';
import '../detection/detection_repository.dart';
import '../detection/message_parser.dart';
import '../expenses/money_transaction.dart';

enum PaymentKind {
  income('Income'),
  expense('Expenses'),
  refund('Refunds'),
  failed('Failed'),
  pending('Pending review');

  const PaymentKind(this.label);
  final String label;

  /// Only finished payments are part of a total.
  bool get counts => this == income || this == expense || this == refund;
}

/// One line of the tracker: an entry read from a message, a failed payment, or
/// a message that still waits for review.
class TrackedPayment {
  TrackedPayment.of(MoneyTransaction t)
    : transaction = t,
      failure = null,
      review = null,
      kind = t.isRefund ? PaymentKind.refund : (t.isIncome ? PaymentKind.income : PaymentKind.expense),
      amount = t.amount,
      party = t.note,
      reference = t.reference,
      source = t.sourceApp,
      // A date the user corrected, or one the bank reported late, has no time.
      hasTime = sameDay(t.createdAt, t.date),
      at = sameDay(t.createdAt, t.date) ? t.createdAt : t.date;

  TrackedPayment.failed(FailedPayment f)
    : transaction = null,
      failure = f,
      review = null,
      kind = PaymentKind.failed,
      amount = f.amount,
      party = f.party,
      reference = f.reference,
      source = f.source,
      hasTime = true,
      at = f.time;

  TrackedPayment.waiting(ReviewItem r, ParsedMessage m)
    : transaction = null,
      failure = null,
      review = r,
      kind = PaymentKind.pending,
      amount = m.amount!,
      party = m.party,
      reference = m.reference,
      source = r.source,
      hasTime = true,
      at = r.time;

  final PaymentKind kind;
  final int amount;
  final String party, reference, source;
  final DateTime at;
  final bool hasTime;
  final MoneyTransaction? transaction;
  final FailedPayment? failure;
  final ReviewItem? review;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final digits = q.replaceAll(RegExp(r'[₹,\s]'), '');
    return party.toLowerCase().contains(q) ||
        reference.toLowerCase().contains(q) ||
        (transaction?.category.toLowerCase().contains(q) ?? false) ||
        (digits.isNotEmpty && (amount / 100).toStringAsFixed(2).startsWith(digits));
  }
}

/// The entries that came from messages. What was typed in is not tracked.
Iterable<TrackedPayment> trackedIn(Iterable<MoneyTransaction> all) => all.where((t) => t.detected).map(TrackedPayment.of);

/// Everything the tracker lists, newest first.
List<TrackedPayment> trackedPayments(Iterable<MoneyTransaction> all, Iterable<FailedPayment> failed, Iterable<ReviewItem> review) => [
  ...trackedIn(all),
  ...failed.map(TrackedPayment.failed),
  for (final r in review)
    if (r.parsed case final m? when m.kind == MessageKind.credit || m.kind == MessageKind.debit) TrackedPayment.waiting(r, m),
]..sort((a, b) => b.at.compareTo(a.at));

class TrackedTotals {
  TrackedTotals(Iterable<TrackedPayment> payments) {
    for (final p in payments) {
      sum.update(p.kind, (v) => v + p.amount, ifAbsent: () => p.amount);
      count.update(p.kind, (v) => v + 1, ifAbsent: () => 1);
    }
  }
  final sum = <PaymentKind, int>{}, count = <PaymentKind, int>{};
  int of(PaymentKind k) => sum[k] ?? 0;
  int get net => of(PaymentKind.income) + of(PaymentKind.refund) - of(PaymentKind.expense);
}
