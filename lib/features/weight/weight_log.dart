import '../../core/utils/dates.dart';
import '../../shared/models/entity.dart';

class WeightLog extends Entity {
  const WeightLog({this.id, required this.date, required this.kg, this.note = ''});
  @override
  final int? id;
  final DateTime date;
  final double kg;
  final String note;

  factory WeightLog.fromMap(Map<String, Object?> m) => WeightLog(id: m['id'] as int, date: DateTime.parse(m['date']! as String), kg: (m['weight_kg']! as num).toDouble(), note: m['note']! as String);

  @override
  Map<String, Object?> toMap() => {'id': id, 'date': dateKey(date), 'weight_kg': kg, 'note': note};
}
