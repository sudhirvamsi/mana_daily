import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/l10n.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../shared/providers/crud_provider.dart';
import '../../shared/providers/settings_provider.dart';
import '../../shared/services/notification_service.dart';
import '../../shared/services/reminder_planner.dart';
import '../expenses/transaction_provider.dart';
import 'budget.dart';

class BudgetProvider extends CrudProvider<Budget> {
  BudgetProvider(super.repository, this._transactions, this._prefs, this._sink) {
    _transactions.addListener(checkLimits);
  }
  final TransactionProvider _transactions;
  final SharedPreferences _prefs;
  final ReminderSink _sink;
  bool _checking = false;

  @override
  void dispose() {
    _transactions.removeListener(checkLimits);
    super.dispose();
  }

  List<Budget> inMonth(DateTime m) => [
    for (final b in items)
      if (b.month == monthKey(m)) b,
  ];

  int spent(Budget b) {
    final s = _transactions.summary(DateTime.parse('${b.month}-01'));
    return b.isTotal ? s.expense : s.byCategory[b.category] ?? 0;
  }

  @override
  Future<int> save(Budget item) async {
    final id = await super.save(item);
    await checkLimits();
    return id;
  }

  /// Notifies once when this month's spending crosses 80% and 100%. The level
  /// drops again if spending or the budget changes, so a later crossing alerts.
  Future<void> checkLimits() async {
    if (_checking || !loaded || !_transactions.loaded) return;
    _checking = true;
    try {
      var dirty = false;
      final l10n = const L10n();
      final cur = Currency.of(_prefs.getString('currency') ?? 'INR');
      for (final b in inMonth(DateTime.now())) {
        final used = spent(b), level = budgetLevel(used, b.amount);
        if (level == b.alertLevel) continue;
        await repository.save(Budget(id: b.id, month: b.month, category: b.category, amount: b.amount, alertLevel: level));
        dirty = true;
        if (level < b.alertLevel || !SettingsProvider.notifyOn(_prefs, ReminderKind.budget)) continue;
        final name = l10n.t(b.isTotal ? 'Monthly budget' : b.category);
        await _sink.showNow(
          PlannedReminder(
            id: 4000000 + b.id!,
            kind: ReminderKind.budget,
            title: l10n.t(level == 100 ? '{name}: budget used up' : '{name}: 80% of budget used', {'name': name}),
            body: l10n.t('{spent} of {total} spent', {'spent': cur.minor(used), 'total': cur.minor(b.amount)}),
            at: DateTime.now(),
          ),
          l10n,
        );
      }
      if (dirty) await load();
    } finally {
      _checking = false;
    }
  }
}
