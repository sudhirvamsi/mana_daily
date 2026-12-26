import '../../shared/providers/crud_provider.dart';
import 'todo_task.dart';

class TodoProvider extends CrudProvider<TodoTask> {
  TodoProvider(super.repository, {super.onChanged});

  List<TodoTask> get pending => [
    for (final t in items)
      if (!t.done) t,
  ];
  List<TodoTask> get completed => [
    for (final t in items)
      if (t.done) t,
  ]..sort((a, b) => (b.doneAt ?? b.createdAt).compareTo(a.doneAt ?? a.createdAt));

  Future<void> setDone(TodoTask t, bool done) =>
      save(TodoTask(id: t.id, title: t.title, details: t.details, dueAt: t.dueAt, priority: t.priority, remind: t.remind, done: done, doneAt: done ? DateTime.now() : null, createdAt: t.createdAt));
}
