import '../../core/database/crud_repository.dart';
import 'weight_log.dart';

class WeightRepository extends CrudRepository<WeightLog> {
  WeightRepository(super.database) : super(table: 'weight_logs', fromMap: WeightLog.fromMap, orderBy: 'date DESC');
}
