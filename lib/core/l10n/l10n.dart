import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The app's text and date formats. English only for now; every text goes through
/// [t], so a language can be added here later without touching the screens.
class L10n {
  const L10n();

  String t(String key, [Map<String, Object?> args = const {}]) {
    var s = key;
    args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  String date(DateTime d) => DateFormat('d MMM y', 'en').format(d);
  String dayMonth(DateTime d) => DateFormat('d MMM', 'en').format(d);
  String weekday(DateTime d) => DateFormat('EEE', 'en').format(d);
  String longDate(DateTime d) => DateFormat('EEEE, d MMMM', 'en').format(d);
  String month(DateTime d) => DateFormat('MMMM y', 'en').format(d);
  String time(DateTime d) => DateFormat('h:mm a', 'en').format(d);
  String minute(int m) => time(DateTime(2000, 1, 1, m ~/ 60, m % 60));
  String dateTime(DateTime d) => '${date(d)}, ${time(d)}';

  /// "Today", "Tomorrow", "Yesterday" or the date.
  String relative(DateTime d) {
    final now = DateTime.now();
    final diff = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return switch (diff) {
      0 => t('Today'),
      1 => t('Tomorrow'),
      -1 => t('Yesterday'),
      _ => date(d),
    };
  }
}

extension L10nContext on BuildContext {
  L10n get l10n => const L10n();
  String t(String key, [Map<String, Object?> args = const {}]) => l10n.t(key, args);
}

/// Trims trailing zeros: 2.50 -> 2.5, 3.0 -> 3.
String trimNum(num v, [int decimals = 2]) {
  final s = v.toStringAsFixed(decimals);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}
