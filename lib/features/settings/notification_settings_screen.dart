import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/common.dart';
import '../../shared/providers/settings_provider.dart';
import '../../shared/services/alarm_plan.dart';
import '../../shared/services/notification_service.dart';
import '../../shared/services/reminder_planner.dart';
import '../../shared/services/reminder_scheduler.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> with WidgetsBindingObserver {
  bool? _allowed, _exact;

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
    final allowed = await n.allowed(), exact = await n.exactAllowed();
    if (!mounted) return;
    if ((_allowed != null && allowed != _allowed) || (_exact != null && exact != _exact)) scheduler.refresh();
    setState(() {
      _allowed = allowed;
      _exact = exact;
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
          if (_exact == false)
            NoticeCard(
              context.t('Android may delay reminders to save battery. Allow "Alarms & reminders" so they arrive at the exact time and ring until you press Stop.'),
              icon: Icons.alarm_rounded,
              action: context.t('Allow'),
              onAction: n.requestExact,
            ),
          NoticeCard(
            context.t(
              AlarmPlan.available
                  ? 'Task, payment, birthday and medicine reminders ring until you press Stop. Stop also opens that reminder.'
                  : 'Task, payment, birthday and medicine reminders ring for about half a minute. Tap one to open it.',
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
                      body: context.t(AlarmPlan.available ? 'Press Stop to end the sound.' : 'This is how a reminder sounds.'),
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
