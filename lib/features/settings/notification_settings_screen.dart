import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/common.dart';
import '../../shared/providers/settings_provider.dart';
import '../../shared/services/alarm_plan.dart';
import '../../shared/services/notification_service.dart';
import '../../shared/services/permission_prompts.dart';
import '../../shared/services/reminder_planner.dart';
import '../../shared/services/reminder_scheduler.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> with WidgetsBindingObserver {
  bool? _allowed, _exact;
  bool _saved = false, _autostart = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The user may change these in system settings and come back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final n = context.read<NotificationService>();
    final scheduler = context.read<ReminderScheduler>();
    final allowed = await n.allowed(), exact = await n.exactAllowed(), saved = await n.batterySaved(), autostart = await n.hasAutostart();
    if (!mounted) return;
    if ((_allowed != null && allowed != _allowed) || (_exact != null && exact != _exact)) scheduler.refresh();
    setState(() {
      _allowed = allowed;
      _exact = exact;
      _saved = saved;
      _autostart = autostart;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final n = context.read<NotificationService>();
    const kinds = {
      ReminderKind.todo: ('Task reminders', Icons.task_alt_rounded),
      ReminderKind.payment: ('Payment reminders', Icons.event_note_rounded),
      ReminderKind.birthday: ('Birthday reminders', Icons.cake_rounded),
      ReminderKind.medicine: ('Medicine reminders', Icons.medication_rounded),
      ReminderKind.water: ('Water reminders', Icons.water_drop_rounded),
      ReminderKind.budget: ('Budget alerts', Icons.pie_chart_rounded),
    };
    return AppPage(
      title: context.t('Notifications'),
      body: ListView(
        padding: pagePadding,
        children: [
          if (_allowed == false)
            NoticeCard(
              context.t('Reminders cannot appear until you allow notifications for MAVIQ.'),
              icon: Icons.notifications_off_outlined,
              action: context.t('Allow'),
              onAction: () async {
                if (!await n.requestPermission()) await openAppSettings();
                await _check();
              },
            ),
          if (_saved)
            NoticeCard(
              context.t('Reminders may be late or silent while the app is closed.'),
              icon: Icons.battery_alert_rounded,
              action: context.t('Allow'),
              onAction: () async {
                await allowRinging(n, context.read<ReminderScheduler>());
                await _check();
              },
            ),
          // Stays, as whether Autostart is on cannot be read.
          if (_autostart) NoticeCard(context.t(autostartHint), icon: Icons.restart_alt_rounded, action: context.t('Open settings'), onAction: n.openAutostart),
          NoticeCard(
            context.t(
              AlarmPlan.available
                  ? 'Task, payment, birthday, medicine and water reminders repeat your notification sound until you press OK, also while the app is closed.'
                  : 'Task, payment, birthday, medicine and water reminders ring for about half a minute. Tap one to open it.',
            ),
            icon: Icons.notifications_active_outlined,
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final e in kinds.entries)
                  SwitchListTile(
                    secondary: Icon(e.value.$2),
                    title: Text(context.t(e.value.$1)),
                    value: s.notify(e.key),
                    onChanged: (v) async {
                      final scheduler = context.read<ReminderScheduler>();
                      await s.setNotify(e.key, v);
                      await scheduler.refresh();
                    },
                  ),
              ],
            ),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text(context.t('Test the reminder sound')),
            onPressed: _allowed != true
                ? null
                : () => n.showNow(
                    PlannedReminder(
                      id: 9,
                      kind: ReminderKind.todo,
                      title: context.t('MAVIQ'),
                      body: context.t(AlarmPlan.available ? 'Press OK to end the sound.' : 'This is how a reminder sounds.'),
                      at: DateTime.now(),
                    ),
                    context.l10n,
                  ),
          ),
        ],
      ),
    );
  }
}
