import '../../core/utils/dates.dart';
import '../../shared/models/entity.dart';

class Birthday extends Entity {
  const Birthday({this.id, required this.name, required this.date, this.notes = '', this.remind = true, this.daysBefore = 0, this.remindMinute = 540});

  @override
  final int? id;
  final String name, notes;
  final DateTime date;
  final bool remind;
  final int daysBefore, remindMinute;

  int age(DateTime today) => calendarSpan(date, today).years;
  DateTime next(DateTime today) => nextAnniversary(date, today);
  int daysLeft(DateTime today) => daysBetween(today, next(today));
  int turning(DateTime today) => next(today).year - date.year;

  factory Birthday.fromMap(Map<String, Object?> m) => Birthday(
    id: m['id'] as int,
    name: m['name']! as String,
    date: DateTime.parse(m['birth_date']! as String),
    notes: m['notes']! as String,
    remind: m['remind'] == 1,
    daysBefore: m['remind_days_before']! as int,
    remindMinute: m['remind_minute']! as int,
  );

  @override
  Map<String, Object?> toMap() => {'id': id, 'name': name, 'birth_date': dateKey(date), 'notes': notes, 'remind': remind ? 1 : 0, 'remind_days_before': daysBefore, 'remind_minute': remindMinute};
}
