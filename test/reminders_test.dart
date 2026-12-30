import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:maviq/core/l10n/l10n.dart';
import 'package:maviq/core/utils/dates.dart';
import 'package:maviq/features/birthdays/birthday.dart';
import 'package:maviq/features/health/health_profile.dart';
import 'package:maviq/features/medicine/medicine.dart';
import 'package:maviq/features/todo/todo_task.dart';
import 'package:maviq/features/water/water_log.dart';
import 'package:maviq/shared/providers/settings_provider.dart';
import 'package:maviq/shared/services/notification_service.dart';
import 'package:maviq/shared/services/reminder_planner.dart';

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
    Iterable<PlannedReminder> first(List<PlannedReminder> r) => r.where((e) => e.id < 200000000);
    expect(first(plan(medicines: [m])).map((e) => e.at), [
      DateTime(2024, 3, 10, 20),
      DateTime(2024, 3, 11, 8),
      DateTime(2024, 3, 11, 20),
      DateTime(2024, 3, 17, 8),
      DateTime(2024, 3, 17, 20),
      DateTime(2024, 3, 18, 8),
      DateTime(2024, 3, 18, 20),
    ]);
    final log = DoseLog(medicineId: 1, scheduledAt: DateTime(2024, 3, 10, 20), status: DoseStatus.taken, loggedAt: now);
    expect(first(plan(medicines: [m], logs: [log])), hasLength(6));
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

  const profile = HealthProfile(waterGoalMl: 4000, waterStart: 360, waterEnd: 1080, waterInterval: 60);
  DateTime at(int hour, [int minute = 0]) => DateTime(2024, 3, 10, hour, minute);
  List<PlannedReminder> water(DateTime now, [List<WaterLog> logs = const []]) => planReminders(now: now, l10n: const L10n(), enabled: (_) => true, profile: profile, waterLogs: logs);

  test('water shares the goal over the day', () {
    final day = water(at(5)).where((r) => sameDay(r.at, at(5)) && r.at.minute == 0).toList();
    expect(day.map((r) => r.at.hour), [for (var h = 6; h <= 18; h++) h]);
    expect(day.first.title, 'Drink 310 ml of water');
    expect(day.first.body, startsWith('Good morning!'));
    expect(const HealthProfile(waterInterval: 60).servingMl(reminders: true), 180);
    expect(const HealthProfile(waterInterval: 60).servingMl(reminders: false), 250);
    for (final (goal, every) in [(4000, 60), (250, 60), (370, 60), (2505, 90), (10000, 180)]) {
      final plan = planWater(goalMl: goal, start: 0, end: 1439, every: every);
      expect(plan.fold(0, (s, e) => s + e.ml), goal);
      expect(plan.every((e) => e.ml > 0), isTrue);
    }
  });

  test('missed water is moved, then shared over the rest of the day', () {
    final r = water(at(9, 5), [WaterLog(ml: 310, at: at(6)), WaterLog(ml: 310, at: at(7)), WaterLog(ml: 310, at: at(8))]);
    expect(r.first.at, at(9, 20));
    expect(r.first.title, 'Your 9:00 AM water is still waiting');
    expect(r.first.body, contains('moved it to 9:20 AM'));
    expect((r[1].at, r[1].done), (at(10), '340'));
    expect(r[1].body, contains('930 of 4000 ml'));
    expect(r.every((e) => int.parse(e.done!) <= 460), isTrue, reason: 'never much at once');
    expect(r.first.payload, 'water:310');
    expect(r.map((e) => e.id).toSet(), hasLength(r.length));
  });

  test('a glass answers its reminder, and the goal ends the day', () {
    expect(water(at(6, 5), [WaterLog(ml: 310, at: at(6, 2))]).first.at, at(7));
    expect(water(at(6, 5), [WaterLog(ml: 310, at: at(5, 45))]).first.at, at(7), reason: 'a little early');
    expect(water(at(9), [WaterLog(ml: 4000, at: at(8))]).first.at, DateTime(2024, 3, 11, 6));
  });

  test('a dose that is not marked is asked about, but not near the next one', () {
    Medicine m(List<int> times) => Medicine(id: 1, name: 'BP tablet', dosage: '1 tablet', times: times, start: DateTime(2024, 3, 10), end: DateTime(2024, 3, 10));
    final due = at(11, 50); // Ten minutes ago.
    final r = plan(
      medicines: [
        m([710]),
      ],
    );
    expect(r.map((e) => e.at), [at(12, 5), at(12, 35)]);
    expect(r.first.title, 'Did you take BP tablet?');
    expect(r.last.body, contains('Never take two doses together'));
    expect(r.first.payload, 'medicine:1@${due.toIso8601String()}');
    for (final status in DoseStatus.values) {
      expect(
        plan(
          medicines: [
            m([710]),
          ],
          logs: [DoseLog(medicineId: 1, scheduledAt: due, status: status, loggedAt: now)],
        ),
        isEmpty,
      );
    }
    // The next dose is an hour later: only the first question fits.
    expect(
      plan(
        medicines: [
          m([710, 770]),
        ],
      ).map((e) => e.at),
      [at(12, 5), at(12, 50), at(13, 5), at(13, 35)],
    );
  });

  test('a tap that starts the app counts once', () {
    final taps = TapFilter();
    expect(taps.isNew('1 water:310 drank', at(9)), isTrue);
    expect(taps.isNew('1 water:310 drank', at(9).add(const Duration(seconds: 2))), isFalse);
    expect(taps.isNew('2 water:310 drank', at(9).add(const Duration(seconds: 3))), isTrue);
    expect(taps.isNew('2 water:310 drank', at(10)), isTrue);
  });

  test('water leaves room for other reminders on iOS', () {
    final all = [
      ...water(at(5)),
      ...plan(
        medicines: [
          Medicine(id: 1, name: 'M', dosage: '1', times: const [480, 1200], start: DateTime(2024)),
        ],
      ),
    ];
    final r = fitForIos(all, const L10n());
    expect(r, hasLength(60));
    expect(r.where((e) => e.kind == ReminderKind.medicine), hasLength(32));
    expect(r.lastWhere((e) => e.kind == ReminderKind.water).body, contains('Open MAVIQ'));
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
