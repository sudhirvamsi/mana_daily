import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/glass.dart';
import '../../core/l10n/l10n.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/adaptive.dart';
import '../../core/theme/worlds.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/providers/settings_provider.dart';
import '../../shared/services/app_lock.dart';
import '../lock/app_lock_screen.dart';
import 'about_screens.dart';
import 'backup_screen.dart';
import 'notification_settings_screen.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final text = Theme.of(context).textTheme;
    void open(WidgetBuilder b) => openPage(context, b);
    Widget tile(IconData icon, String title, String subtitle, VoidCallback onTap) => ListTile(
      leading: IconBadge(icon, size: 40),
      title: Text(context.t(title)),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
    return WorldBackdrop(
      child: SafeArea(
        bottom: false,
        child: MaxWidth(
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 20, 16, 28 + MediaQuery.paddingOf(context).bottom),
            children: staggered([
              Text(context.t('Settings'), style: text.headlineMedium),
              const SizedBox(height: 18),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    tile(Icons.person_rounded, 'Your name', s.userName.isEmpty ? context.t('Shown on the Home screen') : s.userName, () {
                      showFormSheet(
                        context,
                        title: context.t('Your name'),
                        fields: (context, f) => [AppTextField(f, 'name', label: context.t('Name'), initial: s.userName, maxLength: 40)],
                        onSave: (f) async {
                          await s.setUserName(f.text('name'));
                          return null;
                        },
                      );
                    }),
                    tile(Icons.currency_rupee_rounded, 'Currency', '${s.currency.code} · ${context.t(s.currency.name)}', () => _pickCurrency(context)),
                    tile(Icons.notifications_rounded, 'Notifications', context.t('Choose which reminders you get'), () => open((_) => const NotificationSettingsScreen())),
                  ],
                ),
              ),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    tile(
                      Icons.fingerprint_rounded,
                      'App lock',
                      context.t(context.watch<AppLock>().enabled ? 'On' : 'Protect the app with a PIN or fingerprint'),
                      () => open((_) => const AppLockScreen()),
                    ),
                    tile(Icons.save_rounded, 'Backup and restore', context.t('Keep a copy of your data'), () => open((_) => const BackupScreen())),
                    tile(Icons.lock_rounded, 'Privacy', context.t('Your data stays on this phone'), () => open((_) => const PrivacyScreen())),
                    tile(Icons.info_rounded, 'About App', context.t('Version {v}', {'v': appVersion}), () => open((_) => const AboutScreen())),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  void _pickCurrency(BuildContext context) => showGlassSheet<void>(
    context: context,
    builder: (context) {
      final s = context.watch<SettingsProvider>();
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.t('Currency'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 10),
            NoticeCard(context.t('This changes only the symbol. Saved amounts are not converted.')),
            for (final c in Currency.all)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(width: 44, child: Text(c.symbol.trim(), style: Theme.of(context).textTheme.titleMedium)),
                title: Text(context.t(c.name)),
                selected: c.code == s.currency.code,
                trailing: c.code == s.currency.code ? const Icon(Icons.check_rounded) : null,
                onTap: () {
                  s.setCurrency(c.code);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      );
    },
  );
}
