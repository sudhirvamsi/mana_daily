import '../../core/utils/dates.dart';
import '../../shared/models/entity.dart';

class Medicine extends Entity {
  const Medicine({
    this.id,
    required this.name,
    required this.dosage,
    required this.times,
    this.weekdays = const [1, 2, 3, 4, 5, 6, 7],
    required this.start,
    this.end,
    this.notes = '',
    this.active = true,
  });

  @override
  final int? id;
  final String name, dosage, notes;

  /// Minutes after midnight, sorted.
  final List<int> times;

  /// 1 = Monday ... 7 = Sunday.
  final List<int> weekdays;
  final DateTime start;
  final DateTime? end;
  final bool active;

  bool scheduledOn(DateTime day) {
    final d = dateOnly(day);
    return active && weekdays.contains(d.weekday) && !d.isBefore(start) && (end == null || !d.isAfter(end!));
  }

  List<DateTime> dosesOn(DateTime day) => scheduledOn(day) ? [for (final m in times) atMinute(day, m)] : const [];

  static List<int> _ints(Object? v) => [
    for (final s in (v! as String).split(','))
      if (s.isNotEmpty) int.parse(s),
  ];

  factory Medicine.fromMap(Map<String, Object?> m) => Medicine(
    id: m['id'] as int,
    name: m['name']! as String,
    dosage: m['dosage']! as String,
    times: _ints(m['times']),
    weekdays: _ints(m['weekdays']),
    start: DateTime.parse(m['start_date']! as String),
    end: m['end_date'] == null ? null : DateTime.parse(m['end_date']! as String),
    notes: m['notes']! as String,
    active: m['is_active'] == 1,
  );

  @override
  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'dosage': dosage,
    'times': times.join(','),
    'weekdays': weekdays.join(','),
    'start_date': dateKey(start),
    'end_date': end == null ? null : dateKey(end!),
    'notes': notes,
    'is_active': active ? 1 : 0,
  };
}

enum DoseStatus { taken, skipped }

class DoseLog {
  const DoseLog({required this.medicineId, required this.scheduledAt, required this.status, required this.loggedAt});
  final int medicineId;
  final DateTime scheduledAt, loggedAt;
  final DoseStatus status;

  factory DoseLog.fromMap(Map<String, Object?> m) => DoseLog(
    medicineId: m['medicine_id']! as int,
    scheduledAt: DateTime.parse(m['scheduled_at']! as String),
    status: DoseStatus.values.byName(m['status']! as String),
    loggedAt: DateTime.parse(m['logged_at']! as String),
  );
}

class Dose {
  const Dose(this.medicine, this.at, this.log);
  final Medicine medicine;
  final DateTime at;
  final DoseLog? log;
}
