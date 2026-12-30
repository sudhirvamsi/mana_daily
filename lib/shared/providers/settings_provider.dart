import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/money.dart';

enum ReminderKind { todo, birthday, medicine, water, budget, payment }

/// App preferences, kept in SharedPreferences.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._prefs);
  final SharedPreferences _prefs;

  static const _backupKeys = ['currency', 'user_name', 'notify_todo', 'notify_birthday', 'notify_medicine', 'notify_water', 'notify_budget', 'notify_payment'];

  Currency get currency => Currency.of(_prefs.getString('currency') ?? 'INR');
  Future<void> setCurrency(String code) => _put('currency', code);

  String get userName => _prefs.getString('user_name') ?? '';
  Future<void> setUserName(String v) => _put('user_name', v);

  /// The offer to put walks on a map was answered.
  bool get walkMapAsked => _prefs.getBool('walk_map_asked') ?? false;
  Future<void> setWalkMapAsked() => _put('walk_map_asked', true);

  /// Whether the first-time questions are done.
  bool get welcomed => _prefs.getBool('welcomed') ?? false;
  Future<void> finishWelcome() => _put('welcomed', true);

  /// Whether the app has asked, once, to read bank notifications.
  bool get messagesAsked => _prefs.getBool('messages_asked') ?? false;
  Future<void> setMessagesAsked() => _put('messages_asked', true);

  /// Whether reading payment apps was agreed to or offered. Older versions left
  /// them off without asking.
  bool get appsAsked => _prefs.getBool('apps_asked') ?? false;
  Future<void> setAppsAsked() => _put('apps_asked', true);

  /// Water reminders are opt-in; the rest are on because each item has its own switch.
  static bool notifyOn(SharedPreferences p, ReminderKind k) => p.getBool('notify_${k.name}') ?? k != ReminderKind.water;
  bool notify(ReminderKind k) => notifyOn(_prefs, k);
  Future<void> setNotify(ReminderKind k, bool v) => _put('notify_${k.name}', v);

  List<String> get recentTools => _prefs.getStringList('recent_tools') ?? const [];
  Future<void> addRecent(String id) async {
    await _prefs.setStringList('recent_tools', [id, ...recentTools.where((e) => e != id)].take(8).toList());
    notifyListeners();
  }

  Future<void> _put(String key, Object value) async {
    value is bool ? await _prefs.setBool(key, value) : await _prefs.setString(key, value as String);
    notifyListeners();
  }

  Map<String, Object?> export() => {
    for (final k in _backupKeys)
      if (_prefs.containsKey(k)) k: _prefs.get(k),
  };

  Future<void> import(Map<String, Object?> data) async {
    for (final k in _backupKeys) {
      final v = data[k];
      if (k.startsWith('notify_') ? v is bool : v is String) {
        v is bool ? await _prefs.setBool(k, v) : await _prefs.setString(k, v! as String);
      } else {
        await _prefs.remove(k);
      }
    }
    notifyListeners();
  }
}
