import '../../core/database/crud_repository.dart';
import 'loan.dart';

class LoanRepository extends CrudRepository<Loan> {
  LoanRepository(super.database)
    : payments = CrudRepository(database, table: 'loan_payments', fromMap: LoanPayment.fromMap, orderBy: 'date DESC, id DESC'),
      super(table: 'loans', fromMap: Loan.fromMap, orderBy: 'start_date DESC');
  final CrudRepository<LoanPayment> payments;
}
