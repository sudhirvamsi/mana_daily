import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/common.dart';
import 'notification_service.dart';
import 'reminder_scheduler.dart';

const autostartHint = 'This phone can stop reminders when the app is closed. On the next screen, allow Autostart or background battery use for MAVIQ.';

/// Asks for what reminders need, at the moment the user first sets one: to show
/// notifications, and once, after saying why, to ring while the app is closed.
/// Whoever refuses is not asked again; a [RingCheck] stays on the page instead.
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
        message: context.t('Reminders cannot appear until you allow notifications for MAVIQ.'),
        action: context.t('Open settings'),
        destructive: false,
      );
      if (open) await openAppSettings();
      return;
    }
    await scheduler.refresh();
  }
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('asked_battery') == true || !await service.batterySaved() || !context.mounted) return;
  await prefs.setBool('asked_battery', true);
  if (!context.mounted) return;
  final ok = await confirm(
    context,
    title: context.t('Ring on time?'),
    message: context.t('Your phone may hold back reminders while MAVIQ is closed. To let them ring on time, tap Continue and then Allow. This gives no access to your personal data.'),
    action: context.t('Continue'),
    destructive: false,
  );
  if (ok) await allowRinging(service, scheduler);
}

Future<void> allowRinging(NotificationService service, ReminderScheduler scheduler) async {
  await service.requestBattery();
  await scheduler.refresh();
}

/// Shown on a page with reminders for as long as something keeps them from ringing.
class RingCheck extends StatefulWidget {
  const RingCheck({super.key});
  @override
  State<RingCheck> createState() => _RingCheckState();
}

class _RingCheckState extends State<RingCheck> with WidgetsBindingObserver {
  bool _off = false, _saved = false;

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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final n = context.read<NotificationService>();
    final off = !await n.allowed(), saved = await n.batterySaved();
    if (mounted) {
      setState(() {
        _off = off;
        _saved = saved;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_off && !_saved) return const SizedBox.shrink();
    final n = context.read<NotificationService>();
    final scheduler = context.read<ReminderScheduler>();
    return NoticeCard(
      context.t(_off ? 'Reminders cannot appear until you allow notifications for MAVIQ.' : 'Reminders may be late or silent while the app is closed.'),
      icon: _off ? Icons.notifications_off_outlined : Icons.alarm_rounded,
      action: context.t('Allow'),
      onAction: () async {
        if (_off) {
          await n.requestPermission() ? await scheduler.refresh() : await openAppSettings();
        } else {
          await allowRinging(n, scheduler);
        }
        await _check();
      },
    );
  }
}
