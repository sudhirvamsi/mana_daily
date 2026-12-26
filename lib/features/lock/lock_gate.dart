import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/worlds.dart';
import '../../core/widgets/logo.dart';
import '../../shared/services/app_lock.dart';
import 'pin_pad.dart';

/// Keeps the back gesture from reaching the screens behind the lock. Must sit
/// above MaterialApp, so that it is asked first.
class LockBackGuard extends StatefulWidget {
  const LockBackGuard({super.key, required this.lock, required this.child});
  final AppLock lock;
  final Widget child;

  @override
  State<LockBackGuard> createState() => _LockBackGuardState();
}

class _LockBackGuardState extends State<LockBackGuard> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _locked => widget.lock.state != AppLockState.open;

  @override
  Future<bool> didPopRoute() async {
    if (_locked) await SystemNavigator.pop();
    return _locked;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) => _locked;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) widget.lock.onBackground();
    if (state == AppLifecycleState.resumed) widget.lock.onForeground();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Covers the whole app, dialogs included, while it is locked. What is behind
/// stays alive, so half-written text is still there after unlocking.
class LockGate extends StatelessWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppLock>().state;
    final closed = state != AppLockState.open;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: closed,
          child: ExcludeFocus(
            excluding: closed,
            child: IgnorePointer(
              ignoring: closed,
              child: TickerMode(enabled: !closed, child: child),
            ),
          ),
        ),
        if (closed) WorldBackdrop(child: state == AppLockState.locked ? const _LockScreen() : const Center(child: AppLogo(size: 88))),
      ],
    );
  }
}

class _LockScreen extends StatefulWidget {
  const _LockScreen();
  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> with WidgetsBindingObserver {
  late final AppLock _lock = context.read<AppLock>();
  Timer? _tick;
  bool _asked = false, _screenLock = false;

  /// Set once the owner has proved themselves with the phone's screen lock.
  bool _resetting = false;
  String? _newPin;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lock.device.hasScreenLock().then((v) {
      if (mounted) setState(() => _screenLock = v);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _askOnce());
    if (_lock.waitLeft > Duration.zero) _count();
  }

  @override
  void dispose() {
    _tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _askOnce();
  }

  void _askOnce() {
    final life = WidgetsBinding.instance.lifecycleState;
    if (!mounted || _asked || !_lock.biometrics || (life != null && life != AppLifecycleState.resumed)) return;
    _asked = true;
    _biometric();
  }

  Future<void> _biometric() async {
    if (await _lock.device.check(context.l10n, reason: 'Unlock Mana Daily', biometricOnly: true)) _lock.open();
  }

  Future<void> _forgot() async {
    if (await _lock.device.check(context.l10n, reason: 'Confirm it is you to set a new PIN', biometricOnly: false) && mounted) setState(() => _resetting = true);
  }

  void _count() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_lock.waitLeft == Duration.zero) t.cancel();
      if (mounted) setState(() {});
    });
  }

  Future<String?> _enter(String pin) async {
    if (await _lock.unlock(pin)) return null;
    if (!mounted) return null;
    if (_lock.waitLeft > Duration.zero) {
      _count();
      return context.t('Too many wrong tries');
    }
    return context.t('Wrong PIN. {n} tries left', {'n': _lock.triesLeft});
  }

  @override
  Widget build(BuildContext context) {
    const logo = Padding(padding: EdgeInsets.only(bottom: 22), child: AppLogo(size: 72));
    if (_resetting) {
      return SafeArea(
        child: NewPin(
          top: logo,
          length: _lock.pinLength,
          first: _newPin,
          onFirst: (v) => setState(() => _newPin = v),
          onSaved: (pin) async {
            await _lock.setPin(pin);
            _lock.open();
          },
        ),
      );
    }
    final wait = _lock.waitLeft;
    final seconds = (wait.inMilliseconds / 1000).ceil();
    return SafeArea(
      child: PinPad(
        top: logo,
        title: context.t('Enter your PIN'),
        length: _lock.pinLength,
        enabled: seconds == 0,
        message: seconds == 0 ? null : context.t('Try again in {time}', {'time': '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}'}),
        onDone: _enter,
        onBiometric: _lock.biometrics ? _biometric : null,
        footer: _screenLock
            ? Padding(
                padding: const EdgeInsets.only(top: 10),
                child: TextButton(onPressed: _forgot, child: Text(context.t('Forgot PIN?'))),
              )
            : null,
      ),
    );
  }
}

/// Asks for a new PIN twice.
class NewPin extends StatelessWidget {
  const NewPin({super.key, required this.length, required this.first, required this.onFirst, required this.onSaved, this.top, this.footer});
  final int length;
  final String? first;
  final ValueChanged<String?> onFirst;
  final Future<void> Function(String pin) onSaved;
  final Widget? top, footer;

  @override
  Widget build(BuildContext context) => PinPad(
    key: ValueKey((length, first == null)),
    top: top,
    title: context.t(first == null ? 'Choose a new PIN' : 'Enter the same PIN again'),
    message: first == null ? context.t('{n} digits that others cannot guess', {'n': length}) : null,
    length: length,
    footer: first == null ? footer : TextButton(onPressed: () => onFirst(null), child: Text(context.t('Start again'))),
    onDone: (pin) async {
      if (first == null) {
        if (AppLock.tooSimple(pin)) return context.t('That PIN is too easy to guess. Choose another.');
        onFirst(pin);
        return null;
      }
      if (pin != first) return context.t('The two PINs do not match');
      await onSaved(pin);
      return null;
    },
  );
}
