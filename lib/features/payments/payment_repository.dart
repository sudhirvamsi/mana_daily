import '../../core/database/crud_repository.dart';
import '../../core/utils/dates.dart';
import '../expenses/money_transaction.dart';
import 'due_payment.dart';

class PaymentRepository extends CrudRepository<DuePayment> {
  PaymentRepository(super.database) : super(table: 'due_payments', fromMap: DuePayment.fromMap, orderBy: 'is_paid, due_date, title COLLATE NOCASE');

  Future<List<PaymentRecord>> records() async => [for (final r in await (await database.db).query('payment_records', orderBy: 'paid_on DESC, id DESC')) PaymentRecord.fromMap(r)];

  /// Records the payment, optionally adds the expense, and moves a repeating
  /// payment to its next due date. All or nothing.
  Future<void> markPaid(DuePayment p, {required int amount, required DateTime paidOn, MoneyTransaction? expense}) async {
    await (await database.db).transaction((txn) async {
      final txId = expense == null ? null : await txn.insert('transactions', expense.toMap()..remove('id'));
      await txn.insert('payment_records', {'payment_id': p.id, 'due_date': dateKey(p.dueDate), 'paid_on': dateKey(paidOn), 'amount': amount, 'transaction_id': txId});
      final next = p.nextAfter(p.dueDate);
      await txn.update(table, next == null ? {'is_paid': 1} : {'due_date': dateKey(next)}, where: 'id = ?', whereArgs: [p.id]);
    });
  }

  /// Turns a payment's latest record back to pending, with the expense it made.
  Future<void> markPending(PaymentRecord r) async {
    await (await database.db).transaction((txn) async {
      if (r.transactionId != null) await txn.delete('transactions', where: 'id = ?', whereArgs: [r.transactionId]);
      await txn.delete('payment_records', where: 'id = ?', whereArgs: [r.id]);
      await txn.update(table, {'is_paid': 0, 'due_date': dateKey(r.dueDate)}, where: 'id = ?', whereArgs: [r.paymentId]);
    });
  }
}
