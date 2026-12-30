import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maviq/shared/providers/settings_provider.dart';
import 'package:maviq/shared/services/alarm_plan.dart';
import 'package:maviq/shared/services/reminder_planner.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('maviq/alarms');
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('alarms'));
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    dir.deleteSync(recursive: true);
  });

  PlannedReminder task(int id, DateTime at) => PlannedReminder(id: id, kind: ReminderKind.todo, title: 'T', body: 'Pay', at: at);
  List<int> ids() => [for (final e in jsonDecode(File('${dir.path}/alarms.json').readAsStringSync()) as List) (e as Map)['id'] as int];

  test('a reminder due this moment is not lost when the plan is renewed', () async {
    final plan = AlarmPlan(folder: () async => dir), at = DateTime(2026, 1, 1, 8);
    await plan.save([task(1, at), task(2, at.add(const Duration(hours: 1)))], now: at.subtract(const Duration(hours: 1)));
    expect(ids(), [1, 2]);
    await plan.save([task(2, at.add(const Duration(hours: 1)))], now: at.add(const Duration(seconds: 1)));
    expect(ids(), [1, 2]);
    await plan.save([task(3, at.add(const Duration(hours: 1)))], now: at.add(const Duration(minutes: 5)));
    expect(ids(), [3], reason: '1 is long over, and 2 was deleted');
    await plan.save([], now: at);
    expect(ids(), isEmpty);
  });

  test('Stop opens the page of its reminder, also when it started the app', () async {
    String? waiting = 'medicine';
    messenger.setMockMethodCallHandler(channel, (c) async {
      final t = waiting;
      waiting = null;
      return t;
    });
    final opened = <String>[];
    await AlarmPlan().listen((payload, {required done}) => opened.add(done ? 'took $payload' : payload));
    expect(opened, ['medicine']);
    waiting = 'todo';
    await messenger.handlePlatformMessage(channel.name, channel.codec.encodeMethodCall(const MethodCall('open')), (_) {});
    expect(opened, ['medicine', 'todo']);
    waiting = 'done medicine:1@2026-01-01T08:00:00.000';
    await messenger.handlePlatformMessage(channel.name, channel.codec.encodeMethodCall(const MethodCall('open')), (_) {});
    expect(opened.last, 'took medicine:1@2026-01-01T08:00:00.000');
  });

  test('every reminder with a time rings, water too', () {
    expect(ReminderKind.values.where(AlarmPlan.rings), [ReminderKind.todo, ReminderKind.birthday, ReminderKind.medicine, ReminderKind.water, ReminderKind.payment]);
  });
}
