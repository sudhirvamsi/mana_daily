import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/l10n.dart';

/// Fingerprint or face, and the phone's own screen lock. Wrapped for tests.
class DeviceAuth {
  final _auth = LocalAuthentication();

  Future<bool> hasBiometrics() async {
    try {
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasScreenLock() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// False when cancelled, refused or unavailable: the PIN always still works.
  Future<bool> check(L10n l10n, {required String reason, required bool biometricOnly}) async {
    try {
      return await _auth.authenticate(
        localizedReason: l10n.t(reason),
        biometricOnly: biometricOnly,
        authMessages: [AndroidAuthMessages(signInTitle: l10n.t('Mana Daily'), signInHint: '', cancelButton: l10n.t(biometricOnly ? 'Use PIN' : 'Cancel'))],
      );
    } catch (_) {
      return false;
    }
  }
}

enum AppLockState {
  open,

  /// In the background: contents hidden, but no PIN needed yet.
  covered,
  locked,
}

/// Optional PIN and fingerprint lock. Only a salted, slow hash of the PIN is
/// stored, on this phone, and it is never part of a backup.
class AppLock extends ChangeNotifier {
  AppLock(this._prefs, {DeviceAuth? device, DateTime Function()? now, this.inline = false}) : device = device ?? DeviceAuth(), _now = now ?? DateTime.now {
    if (enabled) _state = AppLockState.locked;
    _protectWindow();
  }

  final SharedPreferences _prefs;
  final DeviceAuth device;
  final DateTime Function() _now;

  /// Hashes on the calling thread, for widget tests.
  final bool inline;

  static const _iterations = 60000, _channel = MethodChannel('mana_daily/window');
  static const freeTries = 5;

  /// Minutes in the background before the PIN is asked for again.
  static const delays = [0, 1, 5];

  AppLockState _state = AppLockState.open;
  AppLockState get state => _state;
  DateTime? _left;

  bool get enabled => _prefs.containsKey('lock_hash');
  int get pinLength => _prefs.getInt('lock_length') ?? 4;
  bool get biometrics => _prefs.getBool('lock_biometrics') ?? false;
  int get delay => _prefs.getInt('lock_delay') ?? 0;

  Future<void> setBiometrics(bool on) async {
    await _prefs.setBool('lock_biometrics', on);
    notifyListeners();
  }

  Future<void> setDelay(int minutes) async {
    await _prefs.setInt('lock_delay', minutes);
    notifyListeners();
  }

  /// 1111 and 1234 are the first things anyone would try.
  static bool tooSimple(String pin) {
    final steps = {for (var i = 1; i < pin.length; i++) pin.codeUnitAt(i) - pin.codeUnitAt(i - 1)};
    return steps.length == 1 && {-1, 0, 1}.contains(steps.first);
  }

  Future<void> setPin(String pin) async {
    final random = Random.secure();
    final salt = base64Encode([for (var i = 0; i < 16; i++) random.nextInt(256)]);
    final hash = await _hash(pin, salt);
    await _prefs.setString('lock_salt', salt);
    await _prefs.setInt('lock_length', pin.length);
    await _prefs.setString('lock_hash', hash);
    await _clearFailures();
    _protectWindow();
    notifyListeners();
  }

  Future<void> disable() async {
    for (final k in ['lock_hash', 'lock_salt', 'lock_length', 'lock_biometrics', 'lock_delay', 'lock_failures', 'lock_until']) {
      await _prefs.remove(k);
    }
    _state = AppLockState.open;
    _protectWindow();
    notifyListeners();
  }

  /// How long to wait after too many wrong PINs. Survives restarting the app.
  Duration get waitLeft {
    final until = _prefs.getInt('lock_until');
    if (until == null) return Duration.zero;
    final left = DateTime.fromMillisecondsSinceEpoch(until).difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  int get triesLeft => max(0, freeTries - (_prefs.getInt('lock_failures') ?? 0));

  /// Checks a PIN without opening the app.
  Future<bool> verify(String pin) async {
    if (!enabled || waitLeft > Duration.zero) return false;
    if (_same(await _hash(pin, _prefs.getString('lock_salt')!), _prefs.getString('lock_hash')!)) {
      await _clearFailures();
      return true;
    }
    final failures = (_prefs.getInt('lock_failures') ?? 0) + 1;
    await _prefs.setInt('lock_failures', failures);
    if (failures >= freeTries) {
      // 30 seconds, then doubling up to about an hour.
      final seconds = 30 * pow(2, min(failures - freeTries, 7)).toInt();
      await _prefs.setInt('lock_until', _now().add(Duration(seconds: seconds)).millisecondsSinceEpoch);
    }
    notifyListeners();
    return false;
  }

  Future<bool> unlock(String pin) async {
    if (!await verify(pin)) return false;
    open();
    return true;
  }

  void open() {
    _state = AppLockState.open;
    _left = null;
    notifyListeners();
  }

  void onBackground() {
    if (!enabled || _state != AppLockState.open) return;
    _left = _now();
    _state = delay == 0 ? AppLockState.locked : AppLockState.covered;
    notifyListeners();
  }

  void onForeground() {
    if (_state != AppLockState.covered) return;
    final away = _now().difference(_left ?? _now());
    // A negative gap means that the clock was turned back.
    _state = away.isNegative || away >= Duration(minutes: delay) ? AppLockState.locked : AppLockState.open;
    notifyListeners();
  }

  Future<void> _clearFailures() async {
    await _prefs.remove('lock_failures');
    await _prefs.remove('lock_until');
  }

  /// Hides the app in Recents and blocks screenshots while the lock is on.
  void _protectWindow() => _channel.invokeMethod<void>('secure', enabled).catchError((_) {});

  Future<String> _hash(String pin, String salt) async => inline ? _pbkdf2((pin, salt, 1)) : compute(_pbkdf2, (pin, salt, _iterations));

  static bool _same(String a, String b) {
    var diff = a.length ^ b.length;
    for (var i = 0; i < min(a.length, b.length); i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

/// PBKDF2-HMAC-SHA256, one 32-byte block.
String _pbkdf2((String pin, String salt, int iterations) a) {
  final mac = Hmac(sha256, utf8.encode(a.$1));
  var u = mac.convert([...base64Decode(a.$2), 0, 0, 0, 1]).bytes;
  final out = Uint8List.fromList(u);
  for (var i = 1; i < a.$3; i++) {
    u = mac.convert(u).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= u[j];
    }
  }
  return base64Encode(out);
}
