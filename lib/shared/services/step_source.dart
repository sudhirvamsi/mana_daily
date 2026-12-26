import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';

/// Phone step counter and optional Health Connect. Replaceable in tests.
class StepSource {
  final _health = Health();
  bool _configured = false;

  Future<bool> hasPermission() => Permission.activityRecognition.isGranted;

  /// Returns true if granted. Sends the user to system settings when Android
  /// will no longer show the prompt.
  Future<bool> requestPermission() async {
    final s = await Permission.activityRecognition.request();
    if (s.isPermanentlyDenied) await openAppSettings();
    return s.isGranted;
  }

  /// Steps since the phone was last started.
  Stream<int> counter() => Pedometer.stepCountStream.map((e) => e.steps);

  Future<int?> readOnce() async {
    try {
      return await counter().first.timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('No step reading: $e');
      return null;
    }
  }

  Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  Future<bool> healthConnectAvailable() async {
    await _configure();
    return await _health.getHealthConnectSdkStatus() == HealthConnectSdkStatus.sdkAvailable;
  }

  Future<bool> requestHealthConnect() async {
    await _configure();
    return _health.requestAuthorization(const [HealthDataType.STEPS], permissions: const [HealthDataAccess.READ]);
  }

  Future<int?> healthConnectSteps(DateTime from, DateTime to) async {
    await _configure();
    return _health.getTotalStepsInInterval(from, to);
  }
}
