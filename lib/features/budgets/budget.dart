import '../../shared/models/entity.dart';

class Budget extends Entity {
  const Budget({this.id, required this.month, this.category = '', required this.amount, this.alertLevel = 0});

  @override
  final int? id;

  /// 'yyyy-MM'.
  final String month;

  /// Empty for the whole month's budget.
  final String category;
  final int amount;

  /// Highest alert already sent: 0, 80 or 100.
  final int alertLevel;

  bool get isTotal => category.isEmpty;

  factory Budget.fromMap(Map<String, Object?> m) =>
      Budget(id: m['id'] as int, month: m['month']! as String, category: m['category']! as String, amount: m['amount']! as int, alertLevel: m['alert_level']! as int);

  @override
  Map<String, Object?> toMap() => {'id': id, 'month': month, 'category': category, 'amount': amount, 'alert_level': alertLevel};
}

/// 0 below 80%, then 80, then 100 once the budget is used up.
int budgetLevel(int spent, int budget) => spent >= budget ? 100 : (spent * 100 >= budget * 80 ? 80 : 0);
