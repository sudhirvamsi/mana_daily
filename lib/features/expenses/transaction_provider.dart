import '../../core/utils/dates.dart';
import '../../shared/providers/crud_provider.dart';
import 'money_transaction.dart';

class TransactionProvider extends CrudProvider<MoneyTransaction> {
  TransactionProvider(super.repository, {super.onChanged});
  Map<String, List<MoneyTransaction>> _byMonth = const {};
  final Map<String, MonthSummary> _summaries = {};

  @override
  Future<void> fetch() async {
    await super.fetch();
    final m = <String, List<MoneyTransaction>>{};
    for (final t in items) {
      m.putIfAbsent(monthKey(t.date), () => []).add(t);
    }
    _byMonth = m;
    _summaries.clear();
  }

  List<MoneyTransaction> inMonth(DateTime month) => _byMonth[monthKey(month)] ?? const [];
  MonthSummary summary(DateTime month) => _summaries.putIfAbsent(monthKey(month), () => MonthSummary(inMonth(month)));
}
