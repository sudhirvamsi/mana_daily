import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../core/database/app_database.dart';
import '../../features/detection/detection_repository.dart';
import '../../features/detection/inbox.dart';
import '../../features/health/health_profile_repository.dart';
import '../../features/walking/step_repository.dart';
import 'notification_service.dart';
import 'reminder_scheduler.dart';
import 'step_source.dart';

const _steps = 'mana.steps', _reminders = 'mana.reminders';

/// Hourly step reading and bank message check, plus a twice-daily top-up of planned medicine doses.
/// Neither needs the network.
Future<void> registerBackgroundWork() async {
  await Workmanager().initialize(backgroundEntry);
  await Workmanager().registerPeriodicTask(_steps, _steps, frequency: const Duration(hours: 1), existingWorkPolicy: ExistingPeriodicWorkPolicy.keep);
  await Workmanager().registerPeriodicTask(_reminders, _reminders, frequency: const Duration(hours: 12), existingWorkPolicy: ExistingPeriodicWorkPolicy.keep);
}

@pragma('vm:entry-point')
void backgroundEntry() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    final database = AppDatabase(singleInstance: false);
    try {
      if (task == _steps) {
        // An EMI found while the app was closed still needs its reminders.
        final found = await BankInbox().drain(DetectionRepository(database));
        if (found.contains(Outcome.added)) {
          await initializeDateFormatting();
          await ReminderScheduler(database, await SharedPreferences.getInstance(), NotificationService()).refresh();
        }
        final source = StepSource();
        final profile = await HealthProfileRepository(database).get();
        if (!profile.useHealthConnect && await source.hasPermission()) {
          final reading = await source.readOnce();
          if (reading != null) await StepRepository(database).applyReading(reading, DateTime.now());
        }
      } else if (task == _reminders) {
        await initializeDateFormatting();
        final prefs = await SharedPreferences.getInstance();
        await ReminderScheduler(database, prefs, NotificationService()).refresh();
      }
    } catch (e, s) {
      debugPrint('Background $task failed: $e\n$s');
    } finally {
      await database.close();
    }
    return true;
  });
}
