import '../../core/database/crud_repository.dart';
import 'budget.dart';

class BudgetRepository extends CrudRepository<Budget> {
  BudgetRepository(super.database) : super(table: 'budgets', fromMap: Budget.fromMap, orderBy: 'month DESC, category');
}
