import 'package:material_ui/material_ui.dart';

import '../../core/utils/dates.dart';
import '../../shared/models/entity.dart';

enum PaymentRepeat {
  once('One time', 0),
  monthly('Every month', 1),
  quarterly('Every 3 months', 3),
  yearly('Every year', 12);

  const PaymentRepeat(this.label, this.months);
  final String label;
  final int months;
}

enum DueState { paid, overdue, today, soon, later }

/// Payments due within this many days are highlighted as approaching.
const approachingDays = 7;

class DuePayment extends Entity {
  const DuePayment({
    this.id,
    required this.title,
    this.description = '',
    required this.category,
    required this.amount,
    required this.dueDate,
    DateTime? anchor,
    this.repeat = PaymentRepeat.once,
    this.remind = true,
    this.remindDays = defaultRemindDays,
    this.remindMinute = 540,
    this.isPaid = false,
    required this.createdAt,
  }) : anchor = anchor ?? dueDate;

  static const defaultRemindDays = [7, 3, 1];

  static const categories = {
    'Electricity': Icons.bolt_rounded,
    'Rent': Icons.home_rounded,
    'Loan / EMI': Icons.account_balance_rounded,
    'Credit card': Icons.credit_card_rounded,
    'Mobile / Internet': Icons.smartphone_rounded,
    'Gas / Water': Icons.local_fire_department_rounded,
    'Insurance': Icons.shield_rounded,
    'School fees': Icons.school_rounded,
    'Tax': Icons.receipt_long_rounded,
    'Subscription': Icons.subscriptions_rounded,
    'Other': Icons.more_horiz_rounded,
  };

  /// Expense category used when a payment is also added to expenses.
  static String expenseCategory(String category) => switch (category) {
    'Rent' || 'Loan / EMI' => category,
    'School fees' => 'Education',
    'Subscription' => 'Entertainment',
    'Insurance' || 'Tax' || 'Other' => 'Other',
    _ => 'Bills',
  };

  @override
  final int? id;
  final String title, description, category;

  /// In minor currency units.
  final int amount;

  /// The occurrence still to be paid (or the one paid, for a finished one-time payment).
  final DateTime dueDate;

  /// First due date. Later ones are counted from it, so a bill due on the 31st
  /// returns to the 31st after a short month.
  final DateTime anchor;
  final PaymentRepeat repeat;
  final bool remind, isPaid;
  final List<int> remindDays;
  final int remindMinute;
  final DateTime createdAt;

  /// Negative once overdue.
  int daysLeft(DateTime today) => daysBetween(today, dueDate);

  DueState state(DateTime today) => isPaid ? DueState.paid : stateFor(dueDate, today);

  static DueState stateFor(DateTime due, DateTime today) => switch (daysBetween(today, due)) {
    < 0 => DueState.overdue,
    0 => DueState.today,
    <= approachingDays => DueState.soon,
    _ => DueState.later,
  };

  /// The due date following [date], or null for a one-time payment.
  DateTime? nextAfter(DateTime date) {
    if (repeat == PaymentRepeat.once) return null;
    final elapsed = (date.year - anchor.year) * 12 + date.month - anchor.month;
    var step = elapsed ~/ repeat.months;
    if (step < 0) step = 0;
    var next = addMonths(anchor, step * repeat.months);
    while (!next.isAfter(date)) {
      step++;
      next = addMonths(anchor, step * repeat.months);
    }
    return next;
  }

  /// Unpaid due dates from the current one up to and including [last].
  Iterable<DateTime> occurrencesUntil(DateTime last) sync* {
    if (isPaid) return;
    DateTime? d = dueDate;
    while (d != null && !d.isAfter(last)) {
      yield d;
      d = nextAfter(d);
    }
  }

  factory DuePayment.fromMap(Map<String, Object?> m) => DuePayment(
    id: m['id'] as int,
    title: m['title']! as String,
    description: m['description']! as String,
    category: m['category']! as String,
    amount: m['amount']! as int,
    dueDate: DateTime.parse(m['due_date']! as String),
    anchor: DateTime.parse(m['anchor_date']! as String),
    repeat: PaymentRepeat.values.asNameMap()[m['repeat']] ?? PaymentRepeat.once,
    remind: m['remind'] == 1,
    remindDays: [
      for (final s in (m['remind_days']! as String).split(','))
        if (s.isNotEmpty) int.parse(s),
    ],
    remindMinute: m['remind_minute']! as int,
    isPaid: m['is_paid'] == 1,
    createdAt: DateTime.parse(m['created_at']! as String),
  );

  @override
  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'description': description,
    'category': category,
    'amount': amount,
    'due_date': dateKey(dueDate),
    'anchor_date': dateKey(anchor),
    'repeat': repeat.name,
    'remind': remind ? 1 : 0,
    'remind_days': remindDays.join(','),
    'remind_minute': remindMinute,
    'is_paid': isPaid ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
  };
}

/// One completed payment.
class PaymentRecord {
  const PaymentRecord({required this.id, required this.paymentId, required this.dueDate, required this.paidOn, required this.amount, this.transactionId});
  final int id, paymentId, amount;
  final DateTime dueDate, paidOn;

  /// The expense created with it, if any.
  final int? transactionId;

  factory PaymentRecord.fromMap(Map<String, Object?> m) => PaymentRecord(
    id: m['id']! as int,
    paymentId: m['payment_id']! as int,
    dueDate: DateTime.parse(m['due_date']! as String),
    paidOn: DateTime.parse(m['paid_on']! as String),
    amount: m['amount']! as int,
    transactionId: m['transaction_id'] as int?,
  );
}
