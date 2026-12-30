import 'dart:math' as math;

import '../../core/l10n/l10n.dart';
import '../../core/utils/dates.dart';
import '../../features/birthdays/birthday.dart';
import '../../features/health/health_profile.dart';
import '../../features/medicine/medicine.dart';
import '../../features/payments/due_payment.dart';
import '../../features/todo/todo_task.dart';
import '../../features/water/water_log.dart';
import '../../features/water/water_reminder.dart';
import '../providers/settings_provider.dart';

enum RepeatRule { none, daily, yearly }

class PlannedReminder {
  const PlannedReminder({required this.id, required this.kind, required this.title, required this.body, required this.at, this.repeat = RepeatRule.none, this.done});
  final int id;
  final ReminderKind kind;
  final String title, body;
  final DateTime at;
  final RepeatRule repeat;

  /// What to log when its "I drank it" or "I took it" button is pressed: the ml,
  /// or the medicine and time of the dose. See AppServices.reminderDone.
  final String? done;

  /// Handed back by the notification.
  String get payload => done == null ? toolId : '$toolId:$done';

  /// Tool opened when the notification is tapped.
  String get toolId => switch (kind) {
    ReminderKind.todo => 'todo',
    ReminderKind.birthday => 'birthdays',
    ReminderKind.medicine => 'medicine',
    ReminderKind.water => 'water',
    ReminderKind.budget => 'budgets',
    ReminderKind.payment => 'payments',
  };
}

/// Medicine doses are planned individually this far ahead, because each course
/// has its own days and end date. The plan is rebuilt on every app start, every
/// change, and by the twice-daily background task.
const medicineHorizonDays = 30;

/// A dose that is not marked as taken or skipped is asked about after these times.
const doseChecks = [Duration(minutes: 15), Duration(minutes: 45)];

/// The reminder of a dose, and the ones that ask about it later.
List<int> doseReminderIds(int medicineId, DateTime at) {
  final slot = daysBetween(DateTime(2020), at) % 60 * 1440 + at.hour * 60 + at.minute;
  return [for (var k = 0; k <= doseChecks.length; k++) (k + 1) * 100000000 + medicineId % 1000 * 100000 + slot];
}

/// Whether a notification is about water.
bool isWaterId(int id) => id >= 5000000 && id < 5000000 + 60 * 1440;

/// Android allows 500 pending alarms per app; stay well below it.
const maxReminders = 400;

/// Works out every notification that should be pending. Pure, so it is testable.
List<PlannedReminder> planReminders({
  required DateTime now,
  required L10n l10n,
  required bool Function(ReminderKind) enabled,
  List<TodoTask> tasks = const [],
  List<Birthday> birthdays = const [],
  List<Medicine> medicines = const [],
  List<DoseLog> doseLogs = const [],
  List<DuePayment> payments = const [],
  String Function(int amount)? formatAmount,
  HealthProfile? profile,
  List<WaterLog> waterLogs = const [],
  String userName = '',
}) {
  final out = <PlannedReminder>[];

  if (enabled(ReminderKind.todo)) {
    for (final t in tasks) {
      if (!t.remind || t.done || t.dueAt == null || !t.dueAt!.isAfter(now)) continue;
      out.add(PlannedReminder(id: 1000000 + t.id!, kind: ReminderKind.todo, title: l10n.t('Task reminder'), body: t.title, at: t.dueAt!));
    }
  }

  if (enabled(ReminderKind.payment)) {
    for (final p in payments) {
      if (!p.remind || p.isPaid) continue;
      // Later due dates are planned too, in case the app is not opened for a while.
      DateTime? due = p.dueDate;
      for (var n = 0; n < 3 && due != null; n++) {
        final date = l10n.dayMonth(due);
        final amount = formatAmount?.call(p.amount) ?? '';
        final slots = [
          for (final d in p.remindDays) (d, d == 1 ? 'Payment due tomorrow' : 'Payment due in {n} days', '{amount} is due on {date}'),
          (0, 'Payment due today', '{amount} is due today'),
          if (n == 0) (-1, 'Payment overdue', '{amount} was due on {date}'),
        ];
        for (final (before, title, body) in slots) {
          final at = atMinute(addDays(due, -before), p.remindMinute);
          if (!at.isAfter(now)) continue;
          out.add(
            PlannedReminder(
              // Slot numbers: 0 = the day after, 1 = the day itself, up to 8 = a week before.
              id: 3000000 + p.id! % 25000 * 40 + n * 10 + before + 1,
              kind: ReminderKind.payment,
              title: '${p.title}: ${l10n.t(title, {'n': before})}',
              body: l10n.t(body, {'amount': amount, 'date': date}),
              at: at,
            ),
          );
        }
        due = p.nextAfter(due);
      }
    }
  }

  if (enabled(ReminderKind.birthday)) {
    for (final b in birthdays) {
      if (!b.remind) continue;
      var next = b.next(now);
      var at = atMinute(addDays(next, -b.daysBefore), b.remindMinute);
      if (!at.isAfter(now)) {
        next = b.next(addDays(next, 1));
        at = atMinute(addDays(next, -b.daysBefore), b.remindMinute);
      }
      out.add(
        PlannedReminder(
          id: 2000000 + b.id!,
          kind: ReminderKind.birthday,
          title: l10n.t('Birthday reminder'),
          body: b.daysBefore == 0 ? l10n.t("Today is {name}'s birthday!", {'name': b.name}) : l10n.t("{name}'s birthday is on {date}", {'name': b.name, 'date': l10n.dayMonth(next)}),
          at: at,
          // A 29 February date cannot repeat by calendar day, so it is planned one year at a time.
          repeat: b.date.month == 2 && b.date.day == 29 ? RepeatRule.none : RepeatRule.yearly,
        ),
      );
    }
  }

  if (enabled(ReminderKind.water) && profile != null) {
    for (final w in waterReminders(profile, now, logs: waterLogs)) {
      final (title, body) = waterText(w, profile.waterGoalMl, l10n, name: userName.trim(), first: w.at.hour * 60 + w.at.minute == profile.waterStart);
      final slot = daysBetween(DateTime(2020), w.at) % 60 * 1440 + w.at.hour * 60 + w.at.minute;
      out.add(PlannedReminder(id: 5000000 + slot, kind: ReminderKind.water, title: title, body: body, at: w.at, done: '${w.ml}'));
    }
  }

  if (enabled(ReminderKind.medicine)) {
    final logged = {for (final l in doseLogs) (l.medicineId, l.scheduledAt)};
    final doses = <PlannedReminder>[];
    for (final m in medicines) {
      // From yesterday, as a late dose is asked about after midnight.
      for (var i = -1; i < medicineHorizonDays; i++) {
        final day = addDays(now, i), times = m.dosesOn(day);
        for (final (n, at) in times.indexed) {
          if (logged.contains((m.id, at))) continue;
          final ids = doseReminderIds(m.id!, at), arg = '${m.id}@${at.toIso8601String()}';
          if (at.isAfter(now)) doses.add(PlannedReminder(id: ids.first, kind: ReminderKind.medicine, title: l10n.t('Medicine: {name}', {'name': m.name}), body: m.dosage, at: at, done: arg));
          if (i > 1) continue;
          for (final (k, wait) in doseChecks.indexed) {
            final again = at.add(wait);
            // Never in the second half of the way to the next dose.
            if (!again.isAfter(now) || (n + 1 < times.length && wait * 2 > times[n + 1].difference(at))) continue;
            doses.add(
              PlannedReminder(
                id: ids[k + 1],
                kind: ReminderKind.medicine,
                title: l10n.t(userName.trim().isEmpty ? 'Did you take {medicine}?' : '{name}, did you take {medicine}?', {'name': userName.trim(), 'medicine': m.name}),
                body: l10n.t(
                  k == 0
                      ? '{dosage}, due at {time}. If you took it, mark it as taken. If you forgot, it is okay, I am here to remind you.'
                      : '{dosage}, due at {time}, is still not marked. Never take two doses together. If you are unsure, ask your doctor or pharmacist.',
                  {'dosage': m.dosage, 'time': l10n.time(at)},
                ),
                at: again,
                done: arg,
              ),
            );
          }
        }
      }
    }
    doses.sort((a, b) => a.at.compareTo(b.at));
    out.addAll(doses);
  }
  // Repeating and one-off reminders come first, so a cap only trims far-off doses.
  return out.take(maxReminders).toList();
}

/// What a water reminder says. It is kind about missed water, and never blames.
(String title, String body) waterText(WaterReminder w, int goalMl, L10n l10n, {String name = '', bool first = false}) {
  final drink = l10n.t('Drink {n} ml of water', {'n': w.ml});
  if (w.movedFrom != null) {
    return (
      name.isEmpty
          ? l10n.t('Your {time} water is still waiting', {'time': l10n.time(w.movedFrom!)})
          : l10n.t('{name}, your {time} water is still waiting', {'time': l10n.time(w.movedFrom!), 'name': name}),
      l10n.t('I did not see it, so I moved it to {time} for you. Please drink {n} ml now and take care.', {'time': l10n.time(w.at), 'n': w.ml}),
    );
  }
  if (first && !w.behind) {
    final hello = l10n.t(w.at.hour < 12 ? 'Good morning' : 'Hello');
    return (drink, l10n.t('{hello}! Let us start the day gently. I will be with you until {goal} ml.', {'hello': name.isEmpty ? hello : '$hello, $name', 'goal': goalMl}));
  }
  if (!w.behind) return (drink, l10n.t('This brings you to {n} of {goal} ml for today.', {'n': w.had + w.ml, 'goal': goalMl}));
  if (w.last) return (drink, l10n.t('The last one for today. Every glass you had counts, and we start fresh tomorrow.'));
  return (
    drink,
    w.had == 0
        ? l10n.t('I have not seen any water from you today, so I shared it over the rest of the day. Small sips, no hurry.')
        : l10n.t('I saw {n} of {goal} ml so far, so I shared the missed water over the rest of the day. Small sips, no hurry.', {'n': w.had, 'goal': goalMl}),
  );
}

/// iOS keeps only the 64 soonest notifications of an app, and plans no more until
/// the app is opened. Water comes so often that it must leave room for the rest.
List<PlannedReminder> fitForIos(List<PlannedReminder> plan, L10n l10n, {int max = 60, int maxWater = 28}) {
  final sorted = [...plan]..sort((a, b) => a.at.compareTo(b.at));
  final water = [
    for (final r in sorted)
      if (r.kind == ReminderKind.water) r,
  ];
  final rest = [
    for (final r in sorted)
      if (r.kind != ReminderKind.water) r,
  ].take(max - math.min(water.length, maxWater)).toList();
  final kept = water.take(max - rest.length).toList();
  if (kept.isNotEmpty) {
    final r = kept.removeLast();
    kept.add(PlannedReminder(id: r.id, kind: r.kind, title: r.title, body: l10n.t('I miss you! Open MAVIQ so that I can keep reminding you.'), at: r.at, done: r.done));
  }
  return [...rest, ...kept]..sort((a, b) => a.at.compareTo(b.at));
}
