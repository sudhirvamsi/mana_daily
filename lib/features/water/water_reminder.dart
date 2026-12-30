import 'dart:math' as math;

import '../../core/utils/dates.dart';
import '../health/health_profile.dart';
import 'water_log.dart';

/// One planned water reminder. It assumes that nothing more is logged before it:
/// every logged glass makes a new plan.
class WaterReminder {
  const WaterReminder({required this.at, required this.ml, required this.had, this.movedFrom, this.behind = false, this.last = false});
  final DateTime at;

  /// The time that was missed, if this is its second try.
  final DateTime? movedFrom;

  /// What to drink now, and what was logged that day before it.
  final int ml, had;

  /// Whether earlier water of the day was missed, and whether it is the day's last one.
  final bool behind, last;
}

/// A missed reminder comes again after this time.
const secondTry = Duration(minutes: 20);

/// A glass this long before a reminder counts for it.
const _early = Duration(minutes: 30);

/// The coming water reminders. Missed water is shared over the rest of its day,
/// but never much at once, as that is not healthy. Once the goal is reached the
/// day is over. Second tries are planned for today and tomorrow only, to leave
/// room for other reminders.
List<WaterReminder> waterReminders(HealthProfile p, DateTime now, {List<WaterLog> logs = const [], int days = 7}) {
  final plan = p.waterPlan, goal = p.waterGoalMl;
  final out = <WaterReminder>[];
  if (plan.isEmpty) return out;
  final usual = plan.first.ml;
  final most = math.max(usual, math.min(500, usual * 3 ~/ 20 * 10));
  for (var d = 0; d < days; d++) {
    final day = addDays(now, d);
    final today = [
      for (final l in logs)
        if (sameDay(l.at, day)) l,
    ];
    final had = today.fold(0, (s, l) => s + l.ml), left = goal - had;
    if (left <= 0) continue;
    for (final (i, slot) in plan.indexed) {
      final expected = slot.total - slot.ml;
      final share = math.min(math.max((left / (plan.length - i) / 10).round() * 10, 100), most);
      final ml = had == expected ? slot.ml : math.min(share, left);
      final at = atMinute(day, slot.minute), again = at.add(secondTry);
      final behind = had < expected, last = i == plan.length - 1;
      if (at.isAfter(now)) out.add(WaterReminder(at: at, ml: ml, had: had, behind: behind, last: last));
      final drunk = !at.isAfter(now) && today.any((l) => !l.at.isBefore(at.subtract(_early)));
      if (d < 2 && again.isAfter(now) && sameDay(again, day) && !drunk) {
        out.add(WaterReminder(at: again, ml: ml, had: had, movedFrom: at, behind: behind, last: last));
      }
    }
  }
  return out;
}
