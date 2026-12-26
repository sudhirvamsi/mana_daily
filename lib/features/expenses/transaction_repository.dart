import '../../core/database/crud_repository.dart';
import 'money_transaction.dart';

class TransactionRepository extends CrudRepository<MoneyTransaction> {
  TransactionRepository(super.database) : super(table: 'transactions', fromMap: MoneyTransaction.fromMap, orderBy: 'date DESC, created_at DESC');
}
