import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/logo.dart';
import '../../core/widgets/motion_widgets.dart';

/// Keep in step with pubspec.yaml; a test compares the two.
const appVersion = '1.0.3';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const points = [
      (Icons.phone_android_rounded, 'Stored on your phone', 'Notes, money, health and all other data are kept only in this app on this phone.'),
      (Icons.shield_outlined, 'No account, no ads, no tracking', 'The app uses the internet only for walk maps and place names. Everything else works without it.'),
      (Icons.directions_walk_rounded, 'Steps', 'Physical activity access is used only to count your steps. If you turn on Health Connect, the app reads only your step count and never writes to it.'),
      (
        Icons.location_on_rounded,
        'Location of walks',
        'Asked for the first time you tap Start walk. From then until you pause or end the walk, the app records your route, also with the screen off, while a notification shows it. The route is kept on this phone. To show the map, the area you look at is requested from OpenStreetMap. To find place names, the start and end points are sent to the address service of your phone, usually Google. You can refuse and still count walks.',
      ),
      (Icons.notifications_rounded, 'Notifications', 'Used only for the reminders you set, your budget alerts and to show that a walk is being recorded.'),
      (
        Icons.sms_rounded,
        'Bank messages',
        'Off until you turn it on. Then the app looks at notifications from your SMS app, and from payment and email apps if you add them. It keeps only bank transactions, balances and EMI notices, and never one-time passwords or personal messages. It does not have SMS permission. A message is deleted once it is read; only one that needs your review is kept until you decide.',
      ),
      (Icons.ios_share_rounded, 'Sharing is your choice', 'Apart from walk maps, data leaves the app only when you save or share a backup, an export or a report.'),
      (Icons.delete_outline_rounded, 'Deleting your data', 'You can delete entries in the app. Uninstalling the app removes everything, including quick copies.'),
    ];
    return AppPage(
      title: context.t('Privacy'),
      body: ListView(
        padding: pagePadding,
        children: staggered([
          for (final (icon, title, body) in points)
            AppCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconBadge(icon, size: 40),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.t(title), style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 4),
                        Text(context.t(body)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ]),
      ),
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppPage(
      title: context.t('About App'),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Center(child: PopIn(child: AppLogo(size: 110))),
          const SizedBox(height: 20),
          Text(context.t('MAVIQ'), textAlign: TextAlign.center, style: text.headlineMedium),
          Text(context.t('Version {v}', {'v': appVersion}), textAlign: TextAlign.center),
          const SizedBox(height: 20),
          Text(context.t('Notes, money, health and calculators in one free app. Only walk maps need the internet.'), textAlign: TextAlign.center, style: text.bodyLarge),
          const SizedBox(height: 24),
          const HealthDisclaimer(),
          OutlinedButton(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'MAVIQ',
              applicationVersion: appVersion,
              applicationIcon: const Padding(padding: EdgeInsets.all(12), child: AppLogo(size: 56)),
            ),
            child: Text(context.t('Open-source licences')),
          ),
        ],
      ),
    );
  }
}
