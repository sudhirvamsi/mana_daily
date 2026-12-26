import '../../shared/models/entity.dart';

enum Priority { low, medium, high }

class TodoTask extends Entity {
  const TodoTask({this.id, required this.title, this.details = '', this.dueAt, this.priority = Priority.medium, this.remind = false, this.done = false, this.doneAt, required this.createdAt});

  @override
  final int? id;
  final String title, details;
  final DateTime? dueAt, doneAt;
  final Priority priority;
  final bool remind, done;
  final DateTime createdAt;

  bool overdue(DateTime now) => !done && dueAt != null && dueAt!.isBefore(now);

  factory TodoTask.fromMap(Map<String, Object?> m) => TodoTask(
    id: m['id'] as int,
    title: m['title']! as String,
    details: m['details']! as String,
    dueAt: m['due_at'] == null ? null : DateTime.parse(m['due_at']! as String),
    priority: Priority.values[(m['priority']! as int).clamp(0, 2)],
    remind: m['remind'] == 1,
    done: m['is_done'] == 1,
    doneAt: m['done_at'] == null ? null : DateTime.parse(m['done_at']! as String),
    createdAt: DateTime.parse(m['created_at']! as String),
  );

  @override
  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'details': details,
    'due_at': dueAt?.toIso8601String(),
    'priority': priority.index,
    'remind': remind ? 1 : 0,
    'is_done': done ? 1 : 0,
    'done_at': doneAt?.toIso8601String(),
    'created_at': createdAt.toIso8601String(),
  };
}
