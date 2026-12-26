import '../../core/database/crud_repository.dart';
import 'note.dart';

class NoteRepository extends CrudRepository<Note> {
  NoteRepository(super.database) : super(table: 'notes', fromMap: Note.fromMap, orderBy: 'is_pinned DESC, updated_at DESC');
}
