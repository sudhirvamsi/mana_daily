import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/worlds.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/logo.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/providers/settings_provider.dart';
import '../../shared/services/app_lock.dart';
import '../lock/lock_gate.dart';

/// Shows the first-time questions once, then the app.
class WelcomeGate extends StatelessWidget {
  const WelcomeGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => context.select<SettingsProvider, bool>((s) => s.welcomed) ? child : const WelcomeScreen();
}

enum _Step { name, protect, pin, fingerprint }

/// Asks a new user for a name, then offers a PIN and fingerprint lock.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  late final SettingsProvider _settings = context.read<SettingsProvider>();
  late final AppLock _lock = context.read<AppLock>();
  late final _name = TextEditingController(text: _settings.userName);
  _Step _step = _Step.name;
  bool _nameMissing = false, _biometrics = false;
  int _length = 4;
  String? _first;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _checkBiometrics() async {
    final has = await _lock.device.hasBiometrics();
    if (mounted) setState(() => _biometrics = has);
  }

  void _go(_Step s) => setState(() {
    _step = s;
    _first = null;
  });

  Future<void> _saveName() async {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _nameMissing = true);
    FocusScope.of(context).unfocus();
    await _settings.setUserName(name);
    if (!mounted) return;
    // A PIN can already exist if the app was closed halfway through.
    _lock.enabled ? await _settings.finishWelcome() : _go(_Step.protect);
  }

  Future<void> _savePin(String pin) async {
    await _lock.setPin(pin);
    // The user may have added a fingerprint since this screen opened.
    await _checkBiometrics();
    if (!mounted) return;
    _biometrics ? _go(_Step.fingerprint) : await _settings.finishWelcome();
  }

  Future<void> _useFingerprint() async {
    // Only turned on once it has really worked.
    if (!await _lock.device.check(context.l10n, reason: 'Turn on fingerprint or face unlock', biometricOnly: true)) return;
    await _lock.setBiometrics(true);
    await _settings.finishWelcome();
  }

  void _back() => _go(_step == _Step.pin ? _Step.protect : _Step.name);

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == _Step.name || _step == _Step.fingerprint,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: WorldBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.medium),
            switchInCurve: Motion.curve,
            child: KeyedSubtree(
              key: ValueKey(_step),
              child: switch (_step) {
                _Step.name => _askName(context),
                _Step.protect => _askProtect(context),
                _Step.pin => NewPin(
                  length: _length,
                  first: _first,
                  onFirst: (v) => setState(() => _first = v),
                  onSaved: _savePin,
                  footer: Column(
                    children: [
                      TextButton(onPressed: () => setState(() => _length = _length == 4 ? 6 : 4), child: Text(context.t('Use {n} digits instead', {'n': _length == 4 ? 6 : 4}))),
                      TextButton(onPressed: _settings.finishWelcome, child: Text(context.t('Not now'))),
                    ],
                  ),
                ),
                _Step.fingerprint => _askFingerprint(context),
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _askName(BuildContext context) => _Page(
    top: const AppLogo(size: 84),
    title: context.t('Welcome to Mana Daily'),
    message: context.t('What should we call you?'),
    children: [
      TextField(
        controller: _name,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onChanged: (_) {
          if (_nameMissing) setState(() => _nameMissing = false);
        },
        onSubmitted: (_) => _saveName(),
        decoration: InputDecoration(
          labelText: context.t('Your name'),
          counterText: '',
          fillColor: Colors.white,
          prefixIcon: const Icon(Icons.person_rounded),
          errorText: _nameMissing ? context.t('Enter your name') : null,
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _saveName, child: Text(context.t('Continue'))),
      const SizedBox(height: 16),
      _Small(context.t('No account needed. Your name and data stay on this phone.')),
    ],
  );

  Widget _askProtect(BuildContext context) => _Page(
    top: const IconBadge(Icons.shield_rounded, size: 84),
    title: context.t('Protect your data'),
    message: context.t(_biometrics ? 'Set a PIN, then open the app with your fingerprint or face.' : 'Set a PIN, so that only you can open the app.'),
    children: [
      FilledButton(onPressed: () => _go(_Step.pin), child: Text(context.t('Set a PIN'))),
      const SizedBox(height: 8),
      TextButton(onPressed: _settings.finishWelcome, child: Text(context.t('Not now'))),
      const SizedBox(height: 12),
      _Small(context.t(_biometrics ? 'You can change this later in Settings.' : 'To use your fingerprint too, add one in your phone settings. You can turn it on later in Settings.')),
    ],
  );

  Widget _askFingerprint(BuildContext context) => _Page(
    top: const IconBadge(Icons.fingerprint_rounded, size: 84),
    title: context.t('PIN is set'),
    message: context.t('Use your fingerprint or face to open the app faster?'),
    children: [
      FilledButton(onPressed: _useFingerprint, child: Text(context.t('Use fingerprint or face'))),
      const SizedBox(height: 8),
      TextButton(onPressed: _settings.finishWelcome, child: Text(context.t('Only use the PIN'))),
    ],
  );
}

class _Page extends StatelessWidget {
  const _Page({required this.top, required this.title, required this.message, required this.children});
  final Widget top;
  final String title, message;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: PopIn(child: top)),
              const SizedBox(height: 24),
              Text(title, textAlign: TextAlign.center, style: text.headlineMedium),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 28),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _Small extends StatelessWidget {
  const _Small(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}
