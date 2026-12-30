import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../core/l10n/l10n.dart';
import '../providers/settings_provider.dart';
import 'alarm_plan.dart';
import 'ios_reminder.dart';
import 'reminder_planner.dart';

/// Where planned reminders go. Tests use an in-memory implementation.
abstract interface class ReminderSink {
  Future<void> replaceAll(List<PlannedReminder> reminders, L10n l10n);
  Future<void> showNow(PlannedReminder reminder, L10n l10n);

  /// Takes answered reminders off the screen and ends their sound.
  Future<void> dismiss(bool Function(int id) answered);
}

/// A tap that starts the app is reported twice: as a tap, and as what launched it.
class TapFilter {
  static const _same = Duration(seconds: 15);
  String? _last;
  DateTime? _at;

  bool isNew(String tap, DateTime now) {
    if (tap == _last && now.difference(_at!) < _same) return false;
    _last = tap;
    _at = now;
    return true;
  }
}

class NotificationService implements ReminderSink {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _alarms = AlarmPlan();
  bool _ready = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  static const _done = 'done', _doneLabels = {ReminderKind.water: 'I drank it', ReminderKind.medicine: 'I took it'};
  void Function(String toolId, String what)? _onDone;
  void Function(String toolId)? _onOpen;

  final _taps = TapFilter();

  /// Logs the water or dose if its button was pressed. Returns the tool to open.
  String? _answer(NotificationResponse? r) {
    final payload = r?.payload;
    if (payload == null || !_taps.isNew('${r!.id} ${r.payload} ${r.actionId}', DateTime.now())) return null;
    return _open(payload, done: r.actionId == _done);
  }

  String _open(String payload, {required bool done}) {
    final cut = payload.indexOf(':');
    if (cut < 0) return payload;
    final tool = payload.substring(0, cut);
    if (done) _onDone?.call(tool, payload.substring(cut + 1));
    return tool;
  }

  Future<void> init({void Function(String toolId)? onOpen, void Function(String toolId, String what)? onDone}) async {
    // Kept first: planning reminders may have started the plugin without them.
    _onOpen = onOpen ?? _onOpen;
    _onDone = onDone ?? _onDone;
    if (_ready) return _listen(onOpen);
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (e) {
      debugPrint('Time zone lookup failed, using UTC instants: $e');
    }
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('ic_notification'),
        // Permission is asked for when the user first sets a reminder.
        iOS: IOSInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
          notificationCategories: [
            for (final MapEntry(key: kind, value: label) in _doneLabels.entries)
              DarwinNotificationCategory(
                kind.name,
                actions: [
                  DarwinNotificationAction.plain(_done, const L10n().t(label), options: {DarwinNotificationActionOption.foreground}),
                ],
              ),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        final tool = _answer(r);
        if (tool != null) _onOpen?.call(tool);
      },
    );
    _ready = true;
    await _listen(onOpen);
  }

  Future<void> _listen(void Function(String toolId)? onOpen) async {
    if (onOpen != null && AlarmPlan.available) await _alarms.listen((payload, {required done}) => onOpen(_open(payload, done: done)));
  }

  /// The tool to open if a notification launched the app.
  Future<String?> launchTool() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp ?? false ? _answer(d!.notificationResponse) : null;
  }

  Future<bool> allowed() async => await _android?.areNotificationsEnabled() ?? (await _ios?.checkPermissions())?.isEnabled ?? false;

  /// iOS is always on time and has no permission for it.
  Future<bool> exactAllowed() async => _ios != null || (await _android?.canScheduleExactNotifications() ?? false);
  Future<bool> requestPermission() async => await _android?.requestNotificationsPermission() ?? await _ios?.requestPermissions(alert: true, sound: true) ?? false;

  /// Whether Android may hold this app back to save battery while it is closed.
  Future<bool> batterySaved() async => AlarmPlan.available && !await Permission.ignoreBatteryOptimizations.isGranted;

  /// Android's own question, answered with one tap. It also allows exact times, so
  /// that the separate "Alarms & reminders" settings page is not needed.
  Future<void> requestBattery() => Permission.ignoreBatteryOptimizations.request();
  Future<bool> hasAutostart() async => AlarmPlan.available && await _alarms.hasAutostart();
  Future<void> openAutostart() => _alarms.openAutostart();
  Future<int> pendingCount() async => (await _plugin.pendingNotificationRequests()).length;

  Future<DarwinNotificationDetails?> _iosDetails(PlannedReminder r) async {
    if (_ios == null) return null;
    String? picture, sound;
    try {
      picture = await IosReminder.picture(r.toolId, r.id);
      if (AlarmPlan.rings(r.kind)) sound = await IosReminder.sound();
    } catch (e) {
      // The reminder matters more than its picture.
      debugPrint('No files for reminder ${r.id}: $e');
    }
    return DarwinNotificationDetails(
      sound: sound,
      threadIdentifier: r.kind.name,
      categoryIdentifier: _doneLabels.containsKey(r.kind) ? r.kind.name : null,
      attachments: [if (picture != null) DarwinNotificationAttachment(picture)],
    );
  }

  Future<NotificationDetails> _details(PlannedReminder r, L10n l10n) async {
    final kind = r.kind;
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
      iOS: await _iosDetails(r),
      android: AndroidNotificationDetails(
        'mana_${kind.name}',
        l10n.t(name),
        importance: high ? Importance.high : Importance.defaultImportance,
        priority: high ? Priority.high : Priority.defaultPriority,
        // Shows what the reminder is for, beside its text.
        largeIcon: DrawableResourceAndroidBitmap('reminder_${r.toolId}'),
        styleInformation: BigTextStyleInformation(r.body),
        // An old one makes way for the next, so that they do not pile up.
        timeoutAfter: kind == ReminderKind.water ? const Duration(hours: 1).inMilliseconds : null,
        actions: [if (r.done != null) AndroidNotificationAction(_done, l10n.t(_doneLabels[kind]!), showsUserInterface: true)],
        category: high ? AndroidNotificationCategory.reminder : null,
      ),
    );
  }

  @override
  Future<void> replaceAll(List<PlannedReminder> reminders, L10n l10n) async {
    await init();
    // Leaves notifications that are already on screen alone.
    await _plugin.cancelAllPendingNotifications();
    final ok = await allowed();
    bool rings(PlannedReminder r) => AlarmPlan.available && AlarmPlan.rings(r.kind);
    if (AlarmPlan.available) await _alarms.save([if (ok) ...reminders.where(rings)]);
    if (!ok) return;
    final mode = await exactAllowed() ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
    final plan = _ios == null ? reminders.whereNot(rings) : fitForIos(reminders, l10n);
    for (final r in plan) {
      try {
        await _plugin.zonedSchedule(
          id: r.id,
          title: r.title,
          body: r.body,
          payload: r.payload,
          scheduledDate: tz.TZDateTime.from(r.at, tz.local),
          notificationDetails: await _details(r, l10n),
          androidScheduleMode: mode,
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
  Future<void> dismiss(bool Function(int id) answered) async {
    try {
      await init();
      for (final n in await _plugin.getActiveNotifications()) {
        if (n.id != null && answered(n.id!)) await _plugin.cancel(id: n.id!);
      }
      if (AlarmPlan.available) await _alarms.answered(answered);
    } catch (e) {
      debugPrint('Could not dismiss: $e');
    }
  }

  @override
  Future<void> showNow(PlannedReminder r, L10n l10n) async {
    await init();
    if (await allowed()) {
      if (AlarmPlan.available && AlarmPlan.rings(r.kind)) return _alarms.ring(r);
      await _plugin.show(id: r.id, title: r.title, body: r.body, payload: r.payload, notificationDetails: await _details(r, l10n));
    }
  }
}
