import '../../core/utils/dates.dart';
import '../../shared/providers/crud_provider.dart';
import 'water_log.dart';

class WaterProvider extends CrudProvider<WaterLog> {
  WaterProvider(super.repository, {super.onChanged});
  Map<String, int> _byDay = const {};

  @override
  Future<void> fetch() async {
    await super.fetch();
    final m = <String, int>{};
    for (final l in items) {
      m.update(dateKey(l.at), (v) => v + l.ml, ifAbsent: () => l.ml);
    }
    _byDay = m;
  }

  int totalOn(DateTime day) => _byDay[dateKey(day)] ?? 0;
  List<WaterLog> logsOn(DateTime day) => [
    for (final l in items)
      if (sameDay(l.at, day)) l,
  ];
  Future<void> add(int ml) => save(WaterLog(ml: ml, at: DateTime.now()));
}
