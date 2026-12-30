import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/app_database.dart';
import '../../core/l10n/l10n.dart';
import '../../core/utils/money.dart';
import '../../features/birthdays/birthday_repository.dart';
import '../../features/health/health_profile_repository.dart';
import '../../features/medicine/medicine_repository.dart';
import '../../features/payments/payment_repository.dart';
import '../../features/todo/todo_repository.dart';
import '../../features/water/water_repository.dart';
import '../../core/utils/dates.dart';
import '../providers/settings_provider.dart';
import 'notification_service.dart';
import 'reminder_planner.dart';

/// Rebuilds all pending reminders from the database. Calls that arrive while a
/// rebuild is running are merged into one follow-up run.
class ReminderScheduler {
  ReminderScheduler(this._database, this._prefs, this._sink);
  final AppDatabase _database;
  final SharedPreferences _prefs;
  final ReminderSink _sink;
  Future<void>? _running;
  bool _again = false;

  Future<void> refresh() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      try {
        await _run();
      } catch (e, s) {
        debugPrint('Reminder refresh failed: $e\n$s');
      }
    } while (_again);
  }

  Future<void> _run() async {
    final l10n = const L10n();
    final medicines = MedicineRepository(_database);
    final now = DateTime.now();
    final plan = planReminders(
      now: now,
      l10n: l10n,
      enabled: (k) => SettingsProvider.notifyOn(_prefs, k),
      tasks: await TodoRepository(_database).all(where: 'is_done = 0 AND remind = 1'),
      birthdays: await BirthdayRepository(_database).all(),
      medicines: await medicines.all(where: 'is_active = 1'),
      doseLogs: await medicines.logs(),
      payments: await PaymentRepository(_database).all(where: 'is_paid = 0 AND remind = 1'),
      formatAmount: Currency.of(_prefs.getString('currency') ?? 'INR').minor,
      profile: await HealthProfileRepository(_database).get(),
      userName: _prefs.getString('user_name') ?? '',
      waterLogs: await WaterRepository(_database).all(where: 'logged_at >= ?', args: [atMinute(now, 0).toIso8601String()]),
    );
    await _sink.replaceAll(plan, l10n);
  }
}
