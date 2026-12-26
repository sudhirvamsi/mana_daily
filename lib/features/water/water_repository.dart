import '../../core/database/crud_repository.dart';
import 'water_log.dart';

class WaterRepository extends CrudRepository<WaterLog> {
  WaterRepository(super.database) : super(table: 'water_logs', fromMap: WaterLog.fromMap, orderBy: 'logged_at DESC');
}
