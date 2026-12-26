import '../../core/database/crud_repository.dart';
import 'todo_task.dart';

class TodoRepository extends CrudRepository<TodoTask> {
  TodoRepository(super.database) : super(table: 'todo_tasks', fromMap: TodoTask.fromMap, orderBy: 'is_done, due_at IS NULL, due_at, priority DESC, created_at DESC');
}
