import '../../core/database/crud_repository.dart';
import 'birthday.dart';

class BirthdayRepository extends CrudRepository<Birthday> {
  BirthdayRepository(super.database) : super(table: 'birthdays', fromMap: Birthday.fromMap, orderBy: 'name COLLATE NOCASE');
}
