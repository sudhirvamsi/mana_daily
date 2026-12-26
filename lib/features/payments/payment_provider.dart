import '../../core/utils/dates.dart';
import '../../shared/providers/crud_provider.dart';
import '../expenses/money_transaction.dart';
import '../expenses/transaction_provider.dart';
import 'due_payment.dart';
import 'payment_repository.dart';

/// A due date shown on the calendar.
class CalendarDue {
  const CalendarDue(this.payment, this.date, this.amount, this.state);
  final DuePayment payment;
  final DateTime date;
  final int amount;
  final DueState state;
}

class PaymentProvider extends CrudProvider<DuePayment> {
  PaymentProvider(PaymentRepository super.repository, this._transactions, {super.onChanged}) : _repo = repository;
  final PaymentRepository _repo;
  final TransactionProvider _transactions;
  List<PaymentRecord> records = const [];

  @override
  Future<void> fetch() async {
    await super.fetch();
    records = await _repo.records();
  }

  DuePayment? byId(int id) => items.where((p) => p.id == id).firstOrNull;

  /// Unpaid, soonest first.
  List<DuePayment> get pending => [
    for (final p in items)
      if (!p.isPaid) p,
  ];
  List<DuePayment> inState(DateTime today, Set<DueState> states) => [
    for (final p in pending)
      if (states.contains(p.state(today))) p,
  ];

  static int total(Iterable<DuePayment> list) => list.fold(0, (a, p) => a + p.amount);

  /// Only the latest record of a payment can go back to pending; reopening an
  /// older one would leave a gap in the sequence of due dates.
  bool isLatest(PaymentRecord r) => !records.any((o) => o.paymentId == r.paymentId && o.dueDate.isAfter(r.dueDate));

  Map<String, List<CalendarDue>> calendar(DateTime month, DateTime today) {
    final first = DateTime(month.year, month.month), last = DateTime(month.year, month.month + 1, 0);
    final out = <String, List<CalendarDue>>{};
    void add(CalendarDue d) => out.putIfAbsent(dateKey(d.date), () => []).add(d);
    for (final p in pending) {
      for (final d in p.occurrencesUntil(last)) {
        if (!d.isBefore(first)) add(CalendarDue(p, d, p.amount, DuePayment.stateFor(d, today)));
      }
    }
    for (final r in records) {
      final p = byId(r.paymentId);
      if (p != null && r.dueDate.year == month.year && r.dueDate.month == month.month) add(CalendarDue(p, r.dueDate, r.amount, DueState.paid));
    }
    return out;
  }

  Future<void> markPaid(DuePayment p, {required int amount, required DateTime paidOn, MoneyTransaction? expense}) async {
    await _repo.markPaid(p, amount: amount, paidOn: paidOn, expense: expense);
    await changed();
    if (expense != null) await _transactions.load();
  }

  Future<void> markPending(PaymentRecord r) async {
    await _repo.markPending(r);
    await changed();
    if (r.transactionId != null) await _transactions.load();
  }
}
