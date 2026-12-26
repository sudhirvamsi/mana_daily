import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../core/l10n/l10n.dart';
import '../providers/settings_provider.dart';
import 'reminder_planner.dart';

/// Where planned reminders go. Tests use an in-memory implementation.
abstract interface class ReminderSink {
  Future<void> replaceAll(List<PlannedReminder> reminders, L10n l10n);
  Future<void> showNow(PlannedReminder reminder, L10n l10n);
}

class NotificationService implements ReminderSink {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init({void Function(String toolId)? onOpen}) async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (e) {
      debugPrint('Time zone lookup failed, using UTC instants: $e');
    }
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload != null) onOpen?.call(r.payload!);
      },
    );
    _ready = true;
  }

  /// The tool to open if a notification launched the app.
  Future<String?> launchTool() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp ?? false ? d!.notificationResponse?.payload : null;
  }

  Future<bool> allowed() async => await _android?.areNotificationsEnabled() ?? false;
  Future<bool> exactAllowed() async => await _android?.canScheduleExactNotifications() ?? false;
  Future<bool> requestPermission() async => await _android?.requestNotificationsPermission() ?? false;
  Future<void> requestExact() async => _android?.requestExactAlarmsPermission();
  Future<int> pendingCount() async => (await _plugin.pendingNotificationRequests()).length;

  NotificationDetails _details(ReminderKind kind, L10n l10n) {
    final name = switch (kind) {
      ReminderKind.todo => 'Task reminders',
      ReminderKind.birthday => 'Birthday reminders',
      ReminderKind.medicine => 'Medicine reminders',
      ReminderKind.water => 'Water reminders',
      ReminderKind.budget => 'Budget alerts',
      ReminderKind.payment => 'Payment reminders',
    };
    final high = const {ReminderKind.medicine, ReminderKind.todo, ReminderKind.payment}.contains(kind);
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'mana_${kind.name}',
        l10n.t(name),
        importance: high ? Importance.high : Importance.defaultImportance,
        priority: high ? Priority.high : Priority.defaultPriority,
        category: high ? AndroidNotificationCategory.reminder : null,
      ),
    );
  }

  @override
  Future<void> replaceAll(List<PlannedReminder> reminders, L10n l10n) async {
    await init();
    // Leaves notifications that are already on screen alone.
    await _plugin.cancelAllPendingNotifications();
    if (!await allowed()) return;
    final mode = await exactAllowed() ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
    for (final r in reminders) {
      try {
        await _plugin.zonedSchedule(
          id: r.id,
          title: r.title,
          body: r.body,
          payload: r.toolId,
          scheduledDate: tz.TZDateTime.from(r.at, tz.local),
          notificationDetails: _details(r.kind, l10n),
          androidScheduleMode: r.kind == ReminderKind.water ? AndroidScheduleMode.inexactAllowWhileIdle : mode,
          matchDateTimeComponents: switch (r.repeat) {
            RepeatRule.none => null,
            RepeatRule.daily => DateTimeComponents.time,
            RepeatRule.yearly => DateTimeComponents.dateAndTime,
          },
        );
      } catch (e) {
        // One bad entry (e.g. its time just passed) must not drop the rest.
        debugPrint('Could not schedule ${r.id}: $e');
      }
    }
  }

  @override
  Future<void> showNow(PlannedReminder r, L10n l10n) async {
    await init();
    if (await allowed()) {
      await _plugin.show(id: r.id, title: r.title, body: r.body, payload: r.toolId, notificationDetails: _details(r.kind, l10n));
    }
  }
}
