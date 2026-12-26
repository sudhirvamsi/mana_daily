import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether the floating bar and sheets blur what is behind them. Blurring moving
/// content is the one costly part of the look, so a phone that cannot keep up
/// loses it, for good, and gets more solid glass instead.
class LiveBlur extends ValueNotifier<bool> {
  LiveBlur() : super(true);

  static final instance = LiveBlur();

  static const _key = 'solid_glass', _warmUp = 90, _window = 90;
  int _seen = 0, _late = 0;
  SharedPreferences? _prefs;

  void start(SharedPreferences prefs) {
    _prefs = prefs;
    value = !(prefs.getBool(_key) ?? false);
    if (value) SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void _onTimings(List<FrameTiming> timings) {
    final views = PlatformDispatcher.instance.views;
    final rate = views.isEmpty ? 60.0 : views.first.display.refreshRate;
    final budget = 1000000 / (rate < 30 ? 60 : rate);
    for (final t in timings) {
      add(t.timestampInMicroseconds(FramePhase.rasterFinish) - t.timestampInMicroseconds(FramePhase.rasterStart), budget);
    }
  }

  /// Counts one frame. A frame that merely waits for the screen takes about one
  /// [budget], so only clearly longer ones are late.
  @visibleForTesting
  void add(int rasterMicros, double budget) {
    if (!value) return;
    // The first frames after a start are slow on every phone.
    if (++_seen <= _warmUp) return;
    if (rasterMicros > budget * 1.5) _late++;
    if (_seen < _warmUp + _window) return;
    if (_late > _window * 0.2) {
      value = false;
      _prefs?.setBool(_key, true);
      if (_prefs != null) SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    }
    _seen = _warmUp;
    _late = 0;
  }
}
