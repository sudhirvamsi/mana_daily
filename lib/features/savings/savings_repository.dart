import '../../core/database/crud_repository.dart';
import 'savings_goal.dart';

class SavingsRepository extends CrudRepository<SavingsGoal> {
  SavingsRepository(super.database)
    : contributions = CrudRepository(database, table: 'savings_contributions', fromMap: Contribution.fromMap, orderBy: 'date DESC, id DESC'),
      super(table: 'savings_goals', fromMap: SavingsGoal.fromMap, orderBy: 'created_at DESC');
  final CrudRepository<Contribution> contributions;
}
