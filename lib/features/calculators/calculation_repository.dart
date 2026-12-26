import '../../core/database/crud_repository.dart';
import 'calculation.dart';

class CalculationRepository extends CrudRepository<Calculation> {
  CalculationRepository(super.database) : super(table: 'calculation_history', fromMap: Calculation.fromMap, orderBy: 'created_at DESC');

  Future<void> clear(String type) async => (await database.db).delete(table, where: 'type = ?', whereArgs: [type]);
}
