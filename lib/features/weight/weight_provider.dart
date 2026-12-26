import '../../core/utils/dates.dart';
import '../../shared/providers/crud_provider.dart';
import 'weight_log.dart';

class WeightProvider extends CrudProvider<WeightLog> {
  WeightProvider(super.repository);

  WeightLog? get latest => items.firstOrNull;
  WeightLog? on(DateTime day) => items.where((w) => sameDay(w.date, day)).firstOrNull;

  /// Oldest first, for charts.
  List<WeightLog> since(DateTime from) => [
    for (final w in items.reversed)
      if (!w.date.isBefore(dateOnly(from))) w,
  ];
}
