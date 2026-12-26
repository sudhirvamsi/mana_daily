import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/utils/dates.dart';
import '../../shared/providers/crud_provider.dart';
import '../../shared/services/step_source.dart';
import '../health/health_profile_provider.dart';
import 'step_log.dart';
import 'step_repository.dart';

enum StepStatus { starting, needsPermission, noSensor, counting, healthConnect }

class WalkingProvider extends LoadableProvider {
  WalkingProvider(this._repo, this._source, this._profile);
  final StepRepository _repo;
  final StepSource _source;
  final HealthProfileProvider _profile;

  StepStatus status = StepStatus.starting;
  List<StepLog> logs = const [];
  Map<String, StepLog> _byDay = const {};
  StreamSubscription<int>? _sub;
  Timer? _throttle;
  int? _latest;

  @override
  Future<void> fetch() async {
    logs = await _repo.all();
    _byDay = {for (final l in logs) dateKey(l.date): l};
  }

  int stepsOn(DateTime day) => _byDay[dateKey(day)]?.steps ?? 0;

  /// Safe to call repeatedly: on start, on resume and after settings change.
  Future<void> start() async {
    try {
      if (_profile.profile.useHealthConnect) {
        await _stop();
        await syncHealthConnect();
        return _set(StepStatus.healthConnect);
      }
      if (!await _source.hasPermission()) {
        await _stop();
        return _set(StepStatus.needsPermission);
      }
      if (_sub != null) return;
      _sub = _source.counter().listen(
        (steps) {
          _latest = steps;
          if (status != StepStatus.counting) _set(StepStatus.counting);
          // The sensor can report every step; write at most every 2 seconds.
          _throttle ??= Timer(const Duration(seconds: 2), _flush);
        },
        onError: (Object e) {
          debugPrint('Step sensor unavailable: $e');
          _stop();
          _set(StepStatus.noSensor);
        },
      );
    } catch (e, s) {
      debugPrint('Steps failed: $e\n$s');
      _set(StepStatus.noSensor);
    }
  }

  Future<bool> requestPermission() async {
    final ok = await _source.requestPermission();
    await start();
    return ok;
  }

  Future<void> _flush() async {
    _throttle = null;
    final value = _latest;
    if (value == null) return;
    await _repo.applyReading(value, DateTime.now());
    await load();
  }

  Future<void> _stop() async {
    _throttle?.cancel();
    _throttle = null;
    await _sub?.cancel();
    _sub = null;
  }

  void _set(StepStatus s) {
    status = s;
    notifyListeners();
  }

  Future<void> syncHealthConnect() async {
    final now = DateTime.now();
    for (var i = 0; i < 7; i++) {
      final day = addDays(dateOnly(now), -i);
      final steps = await _source.healthConnectSteps(day, i == 0 ? now : addDays(day, 1));
      if (steps != null) await _repo.setFromHealthConnect(day, steps);
    }
    await load();
  }

  /// Returns false when Health Connect is missing or access was refused.
  Future<bool> setHealthConnect(bool on) async {
    if (on && !(await _source.healthConnectAvailable() && await _source.requestHealthConnect())) return false;
    if (!on && await _source.hasPermission()) {
      // Restart the sensor baseline so the Health Connect period is not re-added.
      final reading = await _source.readOnce();
      if (reading != null) await _repo.applyReading(reading, DateTime.now(), count: false);
    }
    await _profile.update({'use_health_connect': on ? 1 : 0});
    await start();
    return true;
  }

  Future<void> addManual(DateTime day, int steps) async {
    await _repo.addManual(day, steps);
    await load();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }
}
