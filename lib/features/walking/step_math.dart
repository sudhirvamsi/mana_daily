import '../../core/utils/dates.dart';

/// Steps taken between two readings of the phone's since-boot counter. A lower
/// reading means the phone restarted, so everything on the counter is new.
int stepsBetween(int previous, int current) => current >= previous ? current - previous : current;

/// Shares [steps] out over the days between two readings in proportion to the
/// time each day covers, so a reading just after midnight is not all "today".
Map<String, int> splitSteps(int steps, DateTime from, DateTime to) {
  if (steps <= 0) return const {};
  if (sameDay(from, to) || !from.isBefore(to)) return {dateKey(to): steps};
  final total = to.difference(from).inSeconds;
  final out = <String, int>{};
  var given = 0;
  for (var day = dateOnly(from); !sameDay(day, to); day = addDays(day, 1)) {
    final start = day.isBefore(from) ? from : day;
    final share = steps * addDays(day, 1).difference(start).inSeconds ~/ total;
    if (share > 0) out[dateKey(day)] = share;
    given += share;
  }
  out[dateKey(to)] = steps - given;
  return out;
}
