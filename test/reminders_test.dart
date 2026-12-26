import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mana_daily/core/l10n/l10n.dart';
import 'package:mana_daily/features/birthdays/birthday.dart';
import 'package:mana_daily/features/health/health_profile.dart';
import 'package:mana_daily/features/medicine/medicine.dart';
import 'package:mana_daily/features/todo/todo_task.dart';
import 'package:mana_daily/shared/providers/settings_provider.dart';
import 'package:mana_daily/shared/services/reminder_planner.dart';

void main() {
  setUpAll(initializeDateFormatting);
  final now = DateTime(2024, 3, 10, 12); // A Sunday.

  List<PlannedReminder> plan({
    List<TodoTask> tasks = const [],
    List<Birthday> birthdays = const [],
    List<Medicine> medicines = const [],
    List<DoseLog> logs = const [],
    bool water = false,
    bool on = true,
  }) => planReminders(
    now: now,
    l10n: const L10n(),
    enabled: (_) => on,
    tasks: tasks,
    birthdays: birthdays,
    medicines: medicines,
    doseLogs: logs,
    profile: water ? const HealthProfile(waterStart: 600, waterEnd: 840, waterInterval: 120) : null,
  );

  test('only future, unfinished tasks with a reminder', () {
    TodoTask task(int id, DateTime due, {bool remind = true, bool done = false}) => TodoTask(id: id, title: '$id', dueAt: due, remind: remind, done: done, createdAt: now);
    final later = now.add(const Duration(hours: 1));
    final r = plan(tasks: [task(1, later), task(2, now.subtract(const Duration(hours: 1))), task(3, later, remind: false), task(4, later, done: true)]);
    expect(r.single.body, '1');
  });

  test('birthday repeats yearly and moves to next year once passed', () {
    final r = plan(
      birthdays: [
        Birthday(id: 1, name: 'A', date: DateTime(1990, 3, 10)),
        Birthday(id: 2, name: 'B', date: DateTime(1990, 3, 20), daysBefore: 3),
      ],
    );
    expect(r[0].at, DateTime(2025, 3, 10, 9));
    expect(r[1].at, DateTime(2024, 3, 17, 9));
    expect(r[1].body, contains('20 Mar'));
    expect(r.every((e) => e.repeat == RepeatRule.yearly), isTrue);
  });

  test('a reminder set before a January birthday lands in December', () {
    final r = plan(
      birthdays: [Birthday(id: 1, name: 'A', date: DateTime(1990, 1, 2), daysBefore: 7)],
    );
    expect(r.single.at, DateTime(2024, 12, 26, 9));
  });

  test('medicine respects days, end date and logged doses', () {
    final m = Medicine(id: 1, name: 'M', dosage: '1', times: const [480, 1200], weekdays: const [1, 7], start: DateTime(2024, 3, 1), end: DateTime(2024, 3, 18));
    expect(plan(medicines: [m]).map((e) => e.at), [
      DateTime(2024, 3, 10, 20),
      DateTime(2024, 3, 11, 8),
      DateTime(2024, 3, 11, 20),
      DateTime(2024, 3, 17, 8),
      DateTime(2024, 3, 17, 20),
      DateTime(2024, 3, 18, 8),
      DateTime(2024, 3, 18, 20),
    ]);
    final log = DoseLog(medicineId: 1, scheduledAt: DateTime(2024, 3, 10, 20), status: DoseStatus.taken, loggedAt: now);
    expect(plan(medicines: [m], logs: [log]), hasLength(6));
  });

  test('stays under the Android alarm limit and keeps the nearest doses', () {
    final many = [
      for (var i = 1; i <= 10; i++) Medicine(id: i, name: '$i', dosage: '1', times: const [0, 180, 360, 540, 720, 900, 1080, 1260], start: DateTime(2024)),
    ];
    final r = plan(medicines: many);
    expect(r, hasLength(maxReminders));
    expect(r.map((e) => e.id).toSet(), hasLength(maxReminders), reason: 'ids must be unique');
    expect(r.first.at.isBefore(r.last.at), isTrue);
  });

  test('water repeats daily inside its hours', () {
    final r = plan(water: true);
    expect(r.map((e) => e.at), [DateTime(2024, 3, 11, 10), DateTime(2024, 3, 11, 12), DateTime(2024, 3, 10, 14)]);
    expect(r.every((e) => e.repeat == RepeatRule.daily && e.kind == ReminderKind.water), isTrue);
  });

  test(
    'switched off means nothing is planned',
    () => expect(
      plan(
        on: false,
        water: true,
        birthdays: [Birthday(id: 1, name: 'A', date: DateTime(1990))],
      ),
      isEmpty,
    ),
  );
}
