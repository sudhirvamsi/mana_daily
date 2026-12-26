import '../../core/utils/dates.dart';
import '../../shared/models/entity.dart';

class HealthNote extends Entity {
  const HealthNote({this.id, required this.date, required this.title, this.symptoms = '', this.observations = '', this.severity = 0});
  static const severities = ['Not set', 'Mild', 'Moderate', 'Severe'];
  @override
  final int? id;
  final DateTime date;
  final String title, symptoms, observations;
  final int severity;

  factory HealthNote.fromMap(Map<String, Object?> m) => HealthNote(
    id: m['id'] as int,
    date: DateTime.parse(m['date']! as String),
    title: m['title']! as String,
    symptoms: m['symptoms']! as String,
    observations: m['observations']! as String,
    severity: (m['severity']! as int).clamp(0, 3),
  );

  @override
  Map<String, Object?> toMap() => {'id': id, 'date': dateKey(date), 'title': title, 'symptoms': symptoms, 'observations': observations, 'severity': severity};
}
