import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/motion.dart';
import '../../core/widgets/common.dart';
import '../../shared/services/app_lock.dart';
import 'lock_gate.dart';
import 'pin_pad.dart';

/// Settings for the PIN and fingerprint lock.
class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});
  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  bool? _hasBiometrics;

  @override
  void initState() {
    super.initState();
    context.read<AppLock>().device.hasBiometrics().then((v) {
      if (mounted) setState(() => _hasBiometrics = v);
    });
  }

  Future<bool> _verify() async => await Navigator.push<bool>(context, RevealRoute<bool>(builder: (_) => const _VerifyPinScreen())) ?? false;
  Future<bool> _create() async => await Navigator.push<bool>(context, RevealRoute<bool>(builder: (_) => const _NewPinScreen())) ?? false;

  Future<void> _toggle(AppLock lock, bool on) async {
    if (on) {
      if (await _create() && mounted) {
        showSnack(context, context.t('App lock is on'));
        if (_hasBiometrics ?? false) await _toggleBiometrics(lock, true);
      }
    } else if (await _verify()) {
      await lock.disable();
      if (mounted) showSnack(context, context.t('App lock is off'));
    }
  }

  Future<void> _toggleBiometrics(AppLock lock, bool on) async {
    // Try it once, so the switch is only on when it really works.
    if (on && !await lock.device.check(context.l10n, reason: 'Turn on fingerprint or face unlock', biometricOnly: true)) return;
    await lock.setBiometrics(on);
  }

  Future<void> _change() async {
    if (await _verify() && mounted && await _create() && mounted) showSnack(context, context.t('PIN changed'));
  }

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppLock>();
    final text = Theme.of(context).textTheme;
    return AppPage(
      title: context.t('App lock'),
      body: ListView(
        padding: pagePadding,
        children: [
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const IconBadge(Icons.pin_rounded, size: 40),
                  title: Text(context.t('Lock with a PIN')),
                  subtitle: Text(context.t('Ask for a PIN when the app opens')),
                  value: lock.enabled,
                  onChanged: (v) => _toggle(lock, v),
                ),
                if (lock.enabled)
                  SwitchListTile(
                    secondary: const IconBadge(Icons.fingerprint_rounded, size: 40),
                    title: Text(context.t('Fingerprint or face')),
                    subtitle: Text(context.t(_hasBiometrics == false ? 'First add a fingerprint in your phone settings' : 'Unlock faster; the PIN still works')),
                    value: lock.biometrics,
                    onChanged: (_hasBiometrics ?? false) || lock.biometrics ? (v) => _toggleBiometrics(lock, v) : null,
                  ),
                if (lock.enabled)
                  ListTile(leading: const IconBadge(Icons.password_rounded, size: 40), title: Text(context.t('Change PIN')), trailing: const Icon(Icons.chevron_right_rounded), onTap: _change),
              ],
            ),
          ),
          if (lock.enabled)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.t('Lock after leaving the app'), style: text.titleSmall),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final m in AppLock.delays)
                        ChoiceChip(label: Text(context.t(m == 0 ? 'At once' : (m == 1 ? '1 minute' : '{n} minutes'), {'n': m})), selected: lock.delay == m, onSelected: (_) => lock.setDelay(m)),
                    ],
                  ),
                ],
              ),
            ),
          NoticeCard(
            context.t('Your PIN is kept only on this phone, scrambled, and is never put in a backup. While the lock is on, screenshots are blocked and the app is hidden in Recents.'),
            icon: Icons.shield_outlined,
          ),
          NoticeCard(
            context.t('If you forget the PIN, you can set a new one after confirming the screen lock of your phone. Anyone who knows that lock can do the same.'),
            icon: Icons.help_outline_rounded,
          ),
        ],
      ),
    );
  }
}

class _VerifyPinScreen extends StatelessWidget {
  const _VerifyPinScreen();

  @override
  Widget build(BuildContext context) {
    final lock = context.read<AppLock>();
    return AppPage(
      title: context.t('App lock'),
      body: PinPad(
        title: context.t('Enter your current PIN'),
        length: lock.pinLength,
        onDone: (pin) async {
          if (await lock.verify(pin)) {
            if (context.mounted) Navigator.pop(context, true);
            return null;
          }
          if (!context.mounted) return null;
          return lock.waitLeft > Duration.zero ? context.t('Too many wrong tries') : context.t('Wrong PIN. {n} tries left', {'n': lock.triesLeft});
        },
      ),
    );
  }
}

class _NewPinScreen extends StatefulWidget {
  const _NewPinScreen();
  @override
  State<_NewPinScreen> createState() => _NewPinScreenState();
}

class _NewPinScreenState extends State<_NewPinScreen> {
  int _length = 4;
  String? _first;

  @override
  Widget build(BuildContext context) => AppPage(
    title: context.t('App lock'),
    body: NewPin(
      length: _length,
      first: _first,
      onFirst: (v) => setState(() => _first = v),
      onSaved: (pin) async {
        await context.read<AppLock>().setPin(pin);
        if (context.mounted) Navigator.pop(context, true);
      },
      footer: TextButton(onPressed: () => setState(() => _length = _length == 4 ? 6 : 4), child: Text(context.t('Use {n} digits instead', {'n': _length == 4 ? 6 : 4}))),
    ),
  );
}
