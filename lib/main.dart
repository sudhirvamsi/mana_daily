import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/database/app_database.dart';
import 'core/widgets/live_blur.dart';
import 'shared/services/app_services.dart';
import 'shared/services/background.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Google Sans Flex'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  LiveBlur.instance.start(prefs);
  final services = AppServices(database: AppDatabase(), prefs: prefs);
  runApp(ManaDailyApp(services: services));

  // The app is usable without any of the following, so nothing here blocks it.
  await services.loadAll();
  services.detection.start();
  try {
    await services.notifications.init(onOpen: (id) => openToolFromNotification(services, id));
    final launched = await services.notifications.launchTool();
    if (launched != null) openToolFromNotification(services, launched);
    await services.scheduler.refresh();
  } catch (e, s) {
    debugPrint('Notifications unavailable: $e\n$s');
  }
  await services.walking.start();
  try {
    await registerBackgroundWork();
  } catch (e, s) {
    debugPrint('Background work unavailable: $e\n$s');
  }
}
