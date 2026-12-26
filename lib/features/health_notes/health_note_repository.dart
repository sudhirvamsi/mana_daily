import '../../core/database/crud_repository.dart';
import 'health_note.dart';

class HealthNoteRepository extends CrudRepository<HealthNote> {
  HealthNoteRepository(super.database) : super(table: 'health_notes', fromMap: HealthNote.fromMap, orderBy: 'date DESC, id DESC');
}
