import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'detection_repository.dart';

class InboxStatus {
  const InboxStatus({this.allowed = false, this.on = false, this.apps = false, this.email = false, this.connected = true, this.smsApp = '', this.seen, this.found, this.hidden, this.lost, this.offApps = const {}});

  /// Android has the listener running right now.
  final bool connected;
  final String smsApp;

  /// When an SMS notification was last seen, a bank message last found, and a
  /// text last hidden by Android.
  final DateTime? seen, found, hidden;

  /// When a message last had to be dropped because too many were waiting.
  final DateTime? lost;

  /// Package names of payment apps that are not to be read.
  final Set<String> offApps;

  /// Granted by the user in Android's own settings.
  final bool allowed;

  /// Switched on inside this app. Both are needed.
  final bool on;
  final bool apps, email;
  bool get working => allowed && on && connected;
}

/// The Android side. BankNotificationListener.kt leaves each financial message
/// as one small file in the app's private storage; it is deleted once read.
class BankInbox {
  /// iOS does not let an app read the notifications of others.
  static bool get available => defaultTargetPlatform == TargetPlatform.android;

  static const _channel = MethodChannel('maviq/bank_inbox');

  void onArrival(VoidCallback run) => _channel.setMethodCallHandler((call) async {
    if (call.method == 'arrived') run();
  });

  Future<InboxStatus> status() async {
    final m = await _channel.invokeMapMethod<String, Object?>('status') ?? const {};
    DateTime? time(String key) => switch (m[key]) {
      final int t when t > 0 => DateTime.fromMillisecondsSinceEpoch(t),
      _ => null,
    };
    return InboxStatus(
      allowed: m['allowed'] == true,
      on: m['on'] == true,
      apps: m['apps'] == true,
      email: m['email'] == true,
      connected: m['connected'] == true,
      smsApp: m['smsApp'] as String? ?? '',
      seen: time('seen'),
      found: time('found'),
      hidden: time('hidden'),
      lost: time('lost'),
      offApps: {...?(m['offApps'] as List?)?.cast<String>()},
    );
  }

  Future<void> configure({required bool on, required bool apps, required bool email, Set<String> offApps = const {}}) =>
      _channel.invokeMethod('configure', {'on': on, 'apps': apps, 'email': email, 'offApps': [...offApps]});
  Future<void> openAccessSettings() => _channel.invokeMethod('openAccessSettings');

  Future<Directory> folder() async => Directory(p.join((await getApplicationSupportDirectory()).path, 'bank_inbox'));

  /// Hands over every waiting message, oldest first, and deletes it afterwards.
  /// A message whose handling fails stays for the next try.
  Future<List<Outcome>> drain(DetectionRepository to) async {
    final dir = await folder();
    if (!await dir.exists()) return const [];
    final files = [
      await for (final f in dir.list())
        if (f is File && f.path.endsWith('.json')) f,
    ]..sort((a, b) => a.path.compareTo(b.path));
    final out = <Outcome>[];
    for (final f in files) {
      try {
        IncomingMessage? message;
        try {
          final m = jsonDecode(await f.readAsString()) as Map<String, Object?>;
          message = IncomingMessage(
            text: m['text']! as String,
            sender: m['sender']! as String,
            time: DateTime.fromMillisecondsSinceEpoch(m['time']! as int),
            origin: MessageOrigin.values.byName(m['origin']! as String),
            app: m['app'] as String? ?? '',
            chat: m['chat'] == true,
          );
        } on PathNotFoundException {
          continue; // The background task took it first.
        } catch (e) {
          debugPrint('Unreadable inbox file dropped: ${e.runtimeType}');
        }
        if (message != null) out.add(await to.process(message));
        await f.delete();
      } on PathNotFoundException {
        continue;
      } catch (e) {
        debugPrint('Bank message kept for later: ${e.runtimeType}'); // Never log the text.
      }
    }
    return out;
  }
}
