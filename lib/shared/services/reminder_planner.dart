import '../../core/l10n/l10n.dart';
import '../../core/utils/dates.dart';
import '../../features/birthdays/birthday.dart';
import '../../features/health/health_profile.dart';
import '../../features/medicine/medicine.dart';
import '../../features/payments/due_payment.dart';
import '../../features/todo/todo_task.dart';
import '../providers/settings_provider.dart';

enum RepeatRule { none, daily, yearly }

class PlannedReminder {
  const PlannedReminder({required this.id, required this.kind, required this.title, required this.body, required this.at, this.repeat = RepeatRule.none});
  final int id;
  final ReminderKind kind;
  final String title, body;
  final DateTime at;
  final RepeatRule repeat;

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
    for (var m = profile.waterStart; m <= profile.waterEnd; m += profile.waterInterval) {
      var at = atMinute(now, m);
      if (!at.isAfter(now)) at = atMinute(addDays(now, 1), m);
      out.add(
        PlannedReminder(id: 5000000 + m, kind: ReminderKind.water, title: l10n.t('Time to drink water'), body: l10n.t('A glass now keeps you on track for today.'), at: at, repeat: RepeatRule.daily),
      );
    }
  }

  if (enabled(ReminderKind.medicine)) {
    final logged = {for (final l in doseLogs) (l.medicineId, l.scheduledAt)};
    final doses = <PlannedReminder>[];
    for (final m in medicines) {
      for (var i = 0; i < medicineHorizonDays; i++) {
        final day = addDays(now, i);
        for (final at in m.dosesOn(day)) {
          if (!at.isAfter(now) || logged.contains((m.id, at))) continue;
          final slot = daysBetween(DateTime(2020), day) % 60 * 1440 + at.hour * 60 + at.minute;
          doses.add(PlannedReminder(id: 100000000 + m.id! % 1000 * 100000 + slot, kind: ReminderKind.medicine, title: l10n.t('Medicine: {name}', {'name': m.name}), body: m.dosage, at: at));
        }
      }
    }
    doses.sort((a, b) => a.at.compareTo(b.at));
    out.addAll(doses);
  }
  // Repeating and one-off reminders come first, so a cap only trims far-off doses.
  return out.take(maxReminders).toList();
}
