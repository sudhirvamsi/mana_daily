import '../../shared/models/entity.dart';

class WaterLog extends Entity {
  const WaterLog({this.id, required this.ml, required this.at});
  @override
  final int? id;
  final int ml;
  final DateTime at;

  factory WaterLog.fromMap(Map<String, Object?> m) => WaterLog(id: m['id'] as int, ml: m['amount_ml']! as int, at: DateTime.parse(m['logged_at']! as String));

  @override
  Map<String, Object?> toMap() => {'id': id, 'amount_ml': ml, 'logged_at': at.toIso8601String()};
}
