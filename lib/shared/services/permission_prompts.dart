import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/common.dart';
import 'notification_service.dart';
import 'reminder_scheduler.dart';

/// Asks for what reminders need, at the moment the user first sets one.
/// The exact-time prompt is offered once; Settings can reopen it later.
Future<void> askForReminderPermissions(BuildContext context) async {
  final service = context.read<NotificationService>();
  final scheduler = context.read<ReminderScheduler>();
  if (!await service.allowed()) {
    final granted = await service.requestPermission();
    if (!granted) {
      if (!context.mounted) return;
      final open = await confirm(
        context,
        title: context.t('Notifications are off'),
        message: context.t('Reminders cannot appear until you allow notifications for Mana Daily.'),
        action: context.t('Open settings'),
        destructive: false,
      );
      if (open) await openAppSettings();
      return;
    }
    await scheduler.refresh();
  }
  final prefs = await SharedPreferences.getInstance();
  if (await service.exactAllowed() || prefs.getBool('asked_exact') == true || !context.mounted) return;
  await prefs.setBool('asked_exact', true);
  if (!context.mounted) return;
  final ok = await confirm(
    context,
    title: context.t('Get reminders on time?'),
    message: context.t('Android may delay reminders to save battery. Allow "Alarms & reminders" so they arrive at the exact time.'),
    action: context.t('Allow'),
    destructive: false,
  );
  if (ok) await service.requestExact();
}
