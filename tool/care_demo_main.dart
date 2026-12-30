// Test data only. Never part of the real app, whose entry point is lib/main.dart.
// Shows within five minutes how missed water and medicine are handled. Close the
// app after it has opened, and wait:
//   flutter run -t tool/care_demo_main.dart
//   1 min: a task   2 min: a missed medicine   3 min: missed water   5 min: a medicine
// Does nothing to an app that already has water or medicines. Options:
//   --dart-define=PAGE=medicine opens that page, --dart-define=ASK=false asks for nothing.
import 'package:intl/date_symbol_data_local.dart';
import 'package:maviq/app.dart';
import 'package:maviq/core/database/app_database.dart';
import 'package:maviq/core/utils/dates.dart';
import 'package:maviq/features/medicine/medicine.dart';
import 'package:maviq/features/todo/todo_task.dart';
import 'package:maviq/features/water/water_log.dart';
import 'package:maviq/shared/providers/settings_provider.dart';
import 'package:maviq/shared/services/app_services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _page = String.fromEnvironment('PAGE', defaultValue: 'water');
const _ask = bool.fromEnvironment('ASK', defaultValue: true);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  final s = AppServices(database: AppDatabase(), prefs: prefs);
  await s.loadAll();
  if (s.water.items.isEmpty && s.medicines.items.isEmpty) {
    await fillCare(s, DateTime.now());
    await prefs.setBool('welcomed', true);
  } else {
    debugPrint('The app already has data, so no samples were added.');
  }
  runApp(MaviqApp(services: s));
  await s.notifications.init(onOpen: (id) => openToolFromNotification(s, id), onDone: s.reminderDone);
  openToolFromNotification(s, await s.notifications.launchTool() ?? _page);
  if (_ask) {
    if (!await s.notifications.allowed()) await s.notifications.requestPermission();
    if (!await s.notifications.exactAllowed()) await s.notifications.requestBattery();
  }
  await s.scheduler.refresh();
}

Future<void> fillCare(AppServices s, DateTime now) async {
  final today = dateOnly(now), minute = now.hour * 60 + now.minute;
  int ago(int n) => (minute - n).clamp(0, 1439);
  await s.settings.setUserName('Ravi');

  // Water every hour. The first two were drunk, the last two missed.
  final missed = ago(17), before = (missed ~/ 60).clamp(0, 3), start = missed - before * 60;
  await s.profile.update({'water_goal_ml': 2500, 'water_start': start, 'water_end': (start + 720).clamp(0, 1439), 'water_interval': 60});
  await s.settings.setNotify(ReminderKind.water, true);
  for (var i = 0; i < before - 1; i++) {
    await s.water.save(WaterLog(ml: s.profile.profile.waterPlan.first.ml, at: atMinute(today, start + i * 60 + 2)));
  }

  await s.medicines.save(Medicine(name: 'BP tablet', dosage: '1 tablet after food', times: [ago(13)], start: today));
  await s.medicines.save(Medicine(name: 'Vitamin D', dosage: '1 tablet', times: [ago(-5)], start: today));
  await s.todos.save(TodoTask(title: 'Call the plumber', dueAt: atMinute(today, minute + 1), remind: true, createdAt: now));
}
