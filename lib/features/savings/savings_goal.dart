import '../../core/utils/dates.dart';
import '../../shared/models/entity.dart';

class SavingsGoal extends Entity {
  const SavingsGoal({this.id, required this.name, required this.target, this.targetDate, required this.createdAt});
  @override
  final int? id;
  final String name;
  final int target;
  final DateTime? targetDate;
  final DateTime createdAt;

  factory SavingsGoal.fromMap(Map<String, Object?> m) => SavingsGoal(
    id: m['id'] as int,
    name: m['name']! as String,
    target: m['target']! as int,
    targetDate: m['target_date'] == null ? null : DateTime.parse(m['target_date']! as String),
    createdAt: DateTime.parse(m['created_at']! as String),
  );

  @override
  Map<String, Object?> toMap() => {'id': id, 'name': name, 'target': target, 'target_date': targetDate == null ? null : dateKey(targetDate!), 'created_at': createdAt.toIso8601String()};
}

/// Money put into (positive) or taken out of (negative) a goal.
class Contribution extends Entity {
  const Contribution({this.id, required this.goalId, required this.amount, required this.date, this.note = ''});
  @override
  final int? id;
  final int goalId, amount;
  final DateTime date;
  final String note;

  factory Contribution.fromMap(Map<String, Object?> m) =>
      Contribution(id: m['id'] as int, goalId: m['goal_id']! as int, amount: m['amount']! as int, date: DateTime.parse(m['date']! as String), note: m['note']! as String);

  @override
  Map<String, Object?> toMap() => {'id': id, 'goal_id': goalId, 'amount': amount, 'date': dateKey(date), 'note': note};
}
