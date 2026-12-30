import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../providers/settings_provider.dart';
import 'reminder_planner.dart';

/// Reminders that sound until their OK button is pressed. Android plays them
/// (Alarms.kt); this side only writes down what is planned.
class AlarmPlan {
  AlarmPlan({Future<Directory> Function()? folder}) : _folder = folder ?? getApplicationSupportDirectory;
  final Future<Directory> Function() _folder;
  static const _channel = MethodChannel('maviq/alarms');

  static bool get available => defaultTargetPlatform == TargetPlatform.android;

  /// Everything with a time. A budget alert has none, so it sounds only once.
  static bool rings(ReminderKind k) => k != ReminderKind.budget;

  /// A plan made just as a reminder is due no longer has it, but Android may not
  /// have rung it yet. It knows itself which ones are done.
  static const keepDue = Duration(minutes: 2);

  static Map<String, Object?> _entry(PlannedReminder r) => {'id': r.id, 'title': r.title, 'body': r.body, 'tool': r.payload, 'at': r.at.toIso8601String()};

  Future<void> save(List<PlannedReminder> reminders, {DateTime? now}) async {
    final time = now ?? DateTime.now();
    final file = File(p.join((await _folder()).path, 'alarms.json'));
    final due = <Object?>[];
    if (reminders.isNotEmpty) {
      try {
        for (final e in jsonDecode(await file.readAsString()) as List) {
          final at = DateTime.parse((e as Map)['at'] as String);
          if (!at.isAfter(time) && time.difference(at) < keepDue) due.add(e);
        }
      } catch (_) {
        // No earlier plan.
      }
    }
    // Written aside first, so that Android never reads half a file.
    final next = File('${file.path}.new');
    await next.writeAsString(jsonEncode([...due, for (final r in reminders) _entry(r)]), flush: true);
    await next.rename(file.path);
    try {
      await _channel.invokeMethod<void>('sync');
    } on MissingPluginException {
      // In the background. Android looks at the file again within hours.
    }
  }

  Future<void> ring(PlannedReminder r) => _channel.invokeMethod<void>('ring', jsonEncode(_entry(r)));

  /// Ends the sound of the ringing reminders that were answered in the app.
  Future<void> answered(bool Function(int id) test) async {
    final ringing = await _channel.invokeListMethod<int>('ringing') ?? const [];
    final ids = ringing.where(test).toList();
    if (ids.isNotEmpty) await _channel.invokeMethod<void>('answered', ids);
  }

  /// Whether the phone's maker has its own switch that may keep a closed app from ringing.
  Future<bool> hasAutostart() async => await _channel.invokeMethod<bool>('hasAutostart') ?? false;
  Future<void> openAutostart() => _channel.invokeMethod<void>('openAutostart');

  static const _donePrefix = 'done ';

  /// Calls [open] with the payload of each reminder that is stopped, and whether
  /// that was with its "I took it" button.
  Future<void> listen(void Function(String payload, {required bool done}) open) async {
    Future<void> take() async {
      final tool = await _channel.invokeMethod<String>('takeTool');
      if (tool == null) return;
      final done = tool.startsWith(_donePrefix);
      open(done ? tool.substring(_donePrefix.length) : tool, done: done);
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') await take();
    });
    await take();
  }
}
