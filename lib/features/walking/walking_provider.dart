import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/utils/dates.dart';
import '../../shared/providers/crud_provider.dart';
import '../../shared/services/place_source.dart';
import '../../shared/services/step_source.dart';
import '../health/health_profile_provider.dart';
import 'step_log.dart';
import 'step_repository.dart';
import 'walk.dart';

enum StepStatus { starting, needsPermission, noSensor, waiting, counting, healthConnect }

enum WalkStart { started, denied, noSensor }

class WalkingProvider extends LoadableProvider {
  WalkingProvider(this._repo, this._source, this._profile, this._places);
  final StepRepository _repo;
  final StepSource _source;
  final HealthProfileProvider _profile;
  final PlaceSource _places;

  StepStatus status = StepStatus.starting;
  List<StepLog> logs = const [];
  Map<String, StepLog> _byDay = const {};
  StreamSubscription<int>? _sub;
  Timer? _throttle;
  int? _latest;
  Completer<int?>? _first;

  /// The walk started with the button, if one is going on.
  ActiveWalk? walk;
  bool _walkLoaded = false;
  bool _disposed = false;

  /// Start time of the walk whose end point is still being looked up.
  DateTime? findingEnd;
  Future<void>? _ending;

  List<Walk> walks = const [];

  @override
  Future<void> fetch() async {
    logs = await _repo.all();
    _byDay = {for (final l in logs) dateKey(l.date): l};
    walks = await _repo.walks();
    _goalDay ??= await _repo.goalDay();
    if (_walkLoaded) return; // From here on memory is ahead of the database.
    final saved = await _repo.activeWalk();
    if (_walkLoaded) return;
    _walkLoaded = true;
    walk = saved;
  }

  String? _goalDay;

  /// Today's goal is reached and that has not been shown yet.
  bool get goalToCelebrate {
    final now = DateTime.now();
    return loaded && _profile.loaded && _goalDay != dateKey(now) && stepsOn(now) >= _profile.profile.stepGoal;
  }

  Future<void> goalCelebrated() async {
    _goalDay = dateKey(DateTime.now());
    try {
      await _repo.setGoalDay(_goalDay!);
    } catch (e) {
      debugPrint('Goal day not saved: $e');
    }
  }

  int stepsOn(DateTime day) => _byDay[dateKey(day)]?.steps ?? 0;

  /// Safe to call repeatedly: on start, on resume and after settings change.
  Future<void> start() async {
    unawaited(_track()); // Picks the route up again after the app was closed.
    try {
      if (_healthConnect) {
        // A walk in progress still needs the phone's own sensor.
        if (!(walk?.running ?? false)) await _stop();
        await syncHealthConnect();
        _set(StepStatus.healthConnect);
        if (!(walk?.running ?? false)) return;
      }
      if (!await _source.hasPermission()) {
        await _stop();
        if (!_healthConnect) _set(StepStatus.needsPermission);
        return;
      }
      if (_throttle != null) await _flush();
      // Android tells an app in the background nothing, and on its return only the
      // next step. Listening anew brings the steps taken meanwhile at once.
      await _stop();
      _listen();
      if (!_healthConnect && status != StepStatus.counting && status != StepStatus.noSensor) _set(StepStatus.waiting);
    } catch (e, s) {
      debugPrint('Steps failed: $e\n$s');
      _set(StepStatus.noSensor);
    }
  }

  bool get _healthConnect => _profile.profile.useHealthConnect;

  void _listen() {
    if (_sub != null) return;
    _sub = _source.counter().listen(
      (steps) {
        _latest = steps;
        _gotFirst(steps);
        if (!_healthConnect && status != StepStatus.counting) _set(StepStatus.counting);
        // The sensor can report every step; write at most every 2 seconds.
        _throttle ??= Timer(const Duration(seconds: 2), _flush);
      },
      onError: (Object e) {
        debugPrint('Step sensor unavailable: $e');
        _stop();
        _sensorMissing = true;
        _gotFirst(null);
        if (!_healthConnect) _set(StepStatus.noSensor);
      },
    );
  }

  bool _sensorMissing = false;

  void _gotFirst(int? value) {
    final first = _first;
    _first = null;
    first?.complete(value);
  }

  /// The counter right now. Listening anew makes the phone report it at once;
  /// null if it stays silent, as some phones do until the next step.
  Future<int?> _readNow() async {
    await _stop();
    _sensorMissing = false;
    final first = _first = Completer<int?>();
    _listen();
    return first.future.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        if (_first == first) _first = null;
        return null;
      },
    );
  }

  Future<bool> locationAllowed() async {
    try {
      return await _places.hasPermission();
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestLocation() async => (await _mayLocate()).ok;

  /// With [locate] false, location is neither asked for nor used.
  Future<WalkStart> startWalk({bool locate = true}) async {
    if (walk != null) return WalkStart.started;
    final now = DateTime.now();
    final allowed = await _source.hasPermission();
    if (!allowed && !await _source.requestPermission()) return WalkStart.denied;
    // Without location the walk still counts; it only has no map.
    final located = locate ? await _mayLocate() : (ok: false, asked: false);
    final counter = await _readNow();
    if (_sensorMissing) return WalkStart.noSensor;
    // On first use this is also where the daily count starts from.
    if (counter != null) await _repo.applyReading(counter, DateTime.now(), count: !_healthConnect);
    // Time spent answering permission questions is not walking.
    final started = allowed && located.asked == false ? now : DateTime.now();
    walk = ActiveWalk(startedAt: started, runningSince: started, counter: counter);
    await _repo.saveActiveWalk(walk!);
    notifyListeners();
    if (located.ok) {
      unawaited(_locate(started, 'start'));
      unawaited(_track());
    }
    return WalkStart.started;
  }

  StreamSubscription<TrackPoint>? _trackSub;
  bool _trackOpening = false;

  /// Records the way of the walk going on, if location is allowed.
  Future<void> _track() async {
    if (_trackSub != null || _trackOpening || !(walk?.running ?? false)) return;
    _trackOpening = true;
    try {
      if (!await _places.hasPermission()) return;
      final current = walk;
      if (current == null) return;
      final startedAt = current.startedAt, part = await _repo.nextPart(startedAt);
      if (_disposed || walk?.startedAt != startedAt || !walk!.running) return;
      TrackPoint? last;
      _trackSub = _places.track().listen(
        (p) {
          if (!isGoodPoint(last, p)) return;
          last = p;
          _repo.addPoint(startedAt, part, p.spot).catchError((Object e) => debugPrint('Route point not saved: $e'));
        },
        onError: (Object e) {
          debugPrint('Route stopped: $e'); // Location was turned off, for example.
          _stopTrack();
        },
      );
    } catch (e, s) {
      debugPrint('Route failed: $e\n$s');
    } finally {
      _trackOpening = false;
    }
  }

  Future<void> _stopTrack() async {
    final sub = _trackSub;
    _trackSub = null;
    try {
      await sub?.cancel();
    } catch (e) {
      debugPrint('Route did not stop cleanly: $e');
    }
  }

  Future<List<List<Spot>>> routeOf(Walk w) => _repo.route(w.startedAt);

  Future<({bool ok, bool asked})> _mayLocate() async {
    try {
      if (await _places.hasPermission()) return (ok: true, asked: false);
      return (ok: await _places.requestPermission(), asked: true);
    } catch (e) {
      debugPrint('Location permission: $e');
      return (ok: false, asked: true);
    }
  }

  /// Finds this place and adds it to the walk begun at [startedAt], first
  /// without its name, which can take longer. The walk may end meanwhile.
  Future<void> _locate(DateTime startedAt, String which) async {
    try {
      final spot = await _places.here();
      if (spot == null) return;
      await _setSpot(startedAt, which, spot);
      final name = await _places.nameOf(spot);
      if (name != null) await _setSpot(startedAt, which, Spot(spot.lat, spot.lng, name));
    } catch (e, s) {
      debugPrint('Walk location failed: $e\n$s');
    }
  }

  Future<void> _setSpot(DateTime startedAt, String which, Spot spot) async {
    await _ending;
    if (_disposed) return;
    final current = walk;
    if (which == 'start' && current != null && current.startedAt == startedAt) {
      walk = current.from(spot);
      await _repo.saveActiveWalk(walk!);
    } else {
      await _repo.setSpot(startedAt, which, spot);
      await load();
    }
  }

  /// Looks up names that are still missing.
  Future<void> nameSpots(int id) async {
    final w = walks.where((w) => w.id == id).firstOrNull;
    if (w == null) return;
    for (final (which, spot) in [('start', w.start), ('end', w.end)]) {
      if (spot == null || spot.name != null) continue;
      final name = await _places.nameOf(spot);
      if (name != null) await _setSpot(w.startedAt, which, Spot(spot.lat, spot.lng, name));
    }
  }

  /// Adds the steps up to this moment to the walk.
  Future<void> _catchUp() async {
    final value = await _readNow() ?? _latest;
    if (value != null) walk = walk?.read(value);
  }

  Future<void> pauseWalk() async {
    if (!(walk?.running ?? false)) return;
    final now = DateTime.now();
    await _catchUp();
    walk = walk!.pause(now);
    await _stopTrack();
    await _repo.saveActiveWalk(walk!);
    notifyListeners();
    if (_healthConnect) await start();
  }

  Future<void> resumeWalk() async {
    if (walk == null || walk!.running) return;
    final now = DateTime.now();
    final counter = await _readNow();
    walk = walk!.resume(now, counter);
    await _repo.saveActiveWalk(walk!);
    notifyListeners();
    unawaited(_track());
  }

  /// Returns the saved walk, or null if there was nothing worth keeping. Its end
  /// point follows a little later.
  Future<Walk?> endWalk() async {
    if (walk == null) return null;
    final now = DateTime.now();
    if (walk!.running) await _catchUp();
    final done = walk!;
    final keep = done.steps > 0;
    walk = null;
    await _stopTrack();
    final saved = Completer<void>();
    _ending = saved.future;
    try {
      await _repo.endActiveWalk(done.startedAt, keep ? Walk(startedAt: done.startedAt, endedAt: now, active: done.elapsed(now), steps: done.steps, start: done.start) : null);
    } catch (_) {
      walk = done;
      unawaited(_track());
      rethrow;
    } finally {
      _ending = null;
      saved.complete();
    }
    if (keep) {
      findingEnd = done.startedAt;
      unawaited(
        _locate(done.startedAt, 'end').whenComplete(() {
          if (findingEnd == done.startedAt) findingEnd = null;
          notifyListeners();
        }),
      );
    }
    await load();
    if (_healthConnect) await start();
    return keep ? walks.where((w) => w.startedAt == done.startedAt).firstOrNull : null;
  }

  Future<void> removeWalk(int id) async {
    await _repo.removeWalk(id);
    await load();
  }

  Future<bool> requestPermission() async {
    final ok = await _source.requestPermission();
    await start();
    return ok;
  }

  Future<void> _flush() async {
    _throttle?.cancel();
    _throttle = null;
    final value = _latest;
    if (value == null) return;
    final current = walk = walk?.read(value);
    if (current != null && current.running) await _repo.saveActiveWalk(current);
    await _repo.applyReading(value, DateTime.now(), count: !_healthConnect);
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
      await _stop(); // The sensor has room for one listener.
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

  /// Location lookups may finish after the provider is gone.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTrack();
    _stop();
    super.dispose();
  }
}
