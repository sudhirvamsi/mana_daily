import '../../core/utils/dates.dart';
import 'walk.dart';

enum ReportSpan { day, week, month }

/// Steps and walks of one day, one week from Monday, or one calendar month.
class WalkReport {
  WalkReport._(this.days, this.steps, this.counted, this.goal, this.walks);

  factory WalkReport(ReportSpan span, DateTime day, {required DateTime now, required int goal, required int Function(DateTime) stepsOn, required DateTime? firstDay, required List<Walk> walks}) {
    final start = startOf(span, day), end = move(span, start, 1), today = dateOnly(now);
    final days = [for (var d = start; d.isBefore(end); d = addDays(d, 1)) d];
    return WalkReport._(
      days,
      [for (final d in days) stepsOn(d)],
      // Days still to come, or before the first count, must not lower the average.
      days.where((d) => !d.isAfter(today) && firstDay != null && !d.isBefore(firstDay)).length,
      goal,
      [
        for (final w in walks)
          if (!w.startedAt.isBefore(start) && w.startedAt.isBefore(end)) w,
      ],
    );
  }

  final List<DateTime> days;

  /// One number for each of [days].
  final List<int> steps;

  /// How many of [days] could have been counted.
  final int counted;
  final int goal;
  final List<Walk> walks;

  int get total => steps.fold(0, (a, b) => a + b);
  int get average => counted == 0 ? 0 : (total / counted).round();
  int get goalDays => steps.where((s) => s >= goal).length;
  Duration get walkingTime => walks.fold(Duration.zero, (a, w) => a + w.active);
  bool get isEmpty => total == 0 && walks.isEmpty;

  /// Index in [days] of the day with the most steps.
  int get best {
    var at = 0;
    for (var i = 1; i < steps.length; i++) {
      if (steps[i] > steps[at]) at = i;
    }
    return at;
  }

  /// Change of the daily average in percent, or null without anything to compare.
  int? changeFrom(WalkReport before) => before.average == 0 || counted == 0 ? null : ((average - before.average) * 100 / before.average).round();

  static DateTime startOf(ReportSpan span, DateTime d) => switch (span) {
    ReportSpan.day => dateOnly(d),
    ReportSpan.week => addDays(d, 1 - d.weekday),
    ReportSpan.month => DateTime(d.year, d.month),
  };

  /// The start of the period [by] places after the one starting at [start].
  static DateTime move(ReportSpan span, DateTime start, int by) => switch (span) {
    ReportSpan.day => addDays(start, by),
    ReportSpan.week => addDays(start, by * 7),
    ReportSpan.month => DateTime(start.year, start.month + by),
  };
}
