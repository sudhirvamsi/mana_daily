import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maviq/shared/services/app_update.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('de.ffuf.in_app_update/methods');
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  Future<List<String>> run(int availability, {bool allowed = true, bool offline = false}) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c.method);
      if (offline) throw PlatformException(code: 'TASK_FAILURE');
      if (c.method != 'checkForUpdate') return null;
      return {'updateAvailability': availability, 'immediateAllowed': allowed, 'flexibleAllowed': true, 'installStatus': 0, 'packageName': 'com.maviq.app', 'updatePriority': 0};
    });
    await offerUpdate();
    return calls;
  }

  test('a newer version in the Play Store is offered, and nothing else', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const both = ['checkForUpdate', 'performImmediateUpdate'], check = ['checkForUpdate'];
    expect(await run(2), both);
    expect(await run(3), both, reason: 'an interrupted update goes on');
    expect(await run(1), check);
    expect(await run(2, allowed: false), check);
    expect(await run(2, offline: true), check);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await run(2), isEmpty);
  });
}
