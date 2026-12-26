/// 'yyyy-MM-dd', the format of every date-only column.
String dateKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 'yyyy-MM', used by budgets and reports.
String monthKey(DateTime d) => dateKey(d).substring(0, 7);

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Calendar days from [a] to [b], unaffected by daylight-saving changes.
int daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Adds months, clamping to the last day (31 Jan + 1 month = 28/29 Feb).
DateTime addMonths(DateTime d, int months) {
  final lastDay = DateTime(d.year, d.month + months + 1, 0).day;
  return DateTime(d.year, d.month + months, d.day > lastDay ? lastDay : d.day);
}

DateTime atMinute(DateTime day, int minute) => DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);

class CalendarSpan {
  const CalendarSpan(this.years, this.months, this.days);
  final int years, months, days;
}

/// Whole years, months and days from [from] to [to] ([from] must not be later).
CalendarSpan calendarSpan(DateTime from, DateTime to) {
  final a = dateOnly(from), b = dateOnly(to);
  var months = (b.year - a.year) * 12 + b.month - a.month;
  if (addMonths(a, months).isAfter(b)) months--;
  return CalendarSpan(months ~/ 12, months % 12, daysBetween(addMonths(a, months), b));
}

/// Next anniversary of [date] on or after [today]. 29 Feb falls back to 28 Feb.
DateTime nextAnniversary(DateTime date, DateTime today) {
  final t = dateOnly(today);
  DateTime inYear(int y) {
    final last = DateTime(y, date.month + 1, 0).day;
    return DateTime(y, date.month, date.day > last ? last : date.day);
  }

  final thisYear = inYear(t.year);
  return thisYear.isBefore(t) ? inYear(t.year + 1) : thisYear;
}
