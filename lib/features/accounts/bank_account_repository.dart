import '../../core/database/crud_repository.dart';
import 'bank_account.dart';

class BankAccountRepository extends CrudRepository<BankAccount> {
  BankAccountRepository(super.database) : super(table: 'bank_accounts', fromMap: BankAccount.fromMap, orderBy: 'created_at, id');
}
