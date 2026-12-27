import '../../shared/services/place_source.dart';
import 'step_math.dart';

/// A finished walk that was started with the Start button.
class Walk {
  const Walk({this.id, required this.startedAt, required this.endedAt, required this.active, required this.steps, this.start, this.end});
  final int? id;
  final DateTime startedAt, endedAt;

  /// Time spent walking, without pauses.
  final Duration active;
  final int steps;

  /// Null if location was off or not allowed.
  final Spot? start, end;

  static Spot? _spot(Map<String, Object?> m, String which) {
    final lat = m['${which}_lat'] as num?, lng = m['${which}_lng'] as num?;
    return lat == null || lng == null ? null : Spot(lat.toDouble(), lng.toDouble(), m['${which}_place'] as String?);
  }

  /// The columns of one end; [which] is 'start' or 'end'.
  static Map<String, Object?> spotColumns(String which, Spot? s) => {'${which}_lat': s?.lat, '${which}_lng': s?.lng, '${which}_place': s?.name};

  factory Walk.fromMap(Map<String, Object?> m) => Walk(
    id: m['id'] as int?,
    startedAt: DateTime.parse(m['started_at']! as String),
    endedAt: DateTime.parse(m['ended_at']! as String),
    active: Duration(seconds: m['active_seconds']! as int),
    steps: m['steps']! as int,
    start: _spot(m, 'start'),
    end: _spot(m, 'end'),
  );

  Map<String, Object?> toMap() => {
    'started_at': startedAt.toIso8601String(),
    'ended_at': endedAt.toIso8601String(),
    'active_seconds': active.inSeconds,
    'steps': steps,
    ...spotColumns('start', start),
    ...spotColumns('end', end),
  };
}

/// The walk going on now. It is made of moments and counter readings, not of a
/// running timer, so it stays right while the app is closed.
class ActiveWalk {
  const ActiveWalk({required this.startedAt, this.runningSince, this.before = Duration.zero, this.steps = 0, this.counter, this.start});
  final DateTime startedAt;

  /// Null while paused.
  final DateTime? runningSince;

  /// Walking time before [runningSince].
  final Duration before;
  final int steps;

  /// The sensor reading [steps] is counted up to.
  final int? counter;
  final Spot? start;

  bool get running => runningSince != null;

  Duration elapsed(DateTime now) {
    final since = runningSince;
    return since == null || now.isBefore(since) ? before : before + now.difference(since);
  }

  /// Takes in a sensor reading. The first one is only a starting point.
  ActiveWalk read(int value) => !running
      ? this
      : ActiveWalk(startedAt: startedAt, runningSince: runningSince, before: before, steps: counter == null ? steps : steps + stepsBetween(counter!, value), counter: value, start: start);

  ActiveWalk pause(DateTime now) => ActiveWalk(startedAt: startedAt, before: elapsed(now), steps: steps, start: start);
  ActiveWalk resume(DateTime now, int? counter) => ActiveWalk(startedAt: startedAt, runningSince: now, before: before, steps: steps, counter: counter, start: start);
  ActiveWalk from(Spot spot) => ActiveWalk(startedAt: startedAt, runningSince: runningSince, before: before, steps: steps, counter: counter, start: spot);

  factory ActiveWalk.fromJson(Map<String, Object?> m) => ActiveWalk(
    startedAt: DateTime.parse(m['started_at']! as String),
    runningSince: m['running_since'] == null ? null : DateTime.parse(m['running_since']! as String),
    before: Duration(milliseconds: m['before_ms']! as int),
    steps: m['steps']! as int,
    counter: m['counter'] as int?,
    start: Walk._spot(m, 'start'),
  );

  Map<String, Object?> toJson() => {
    'started_at': startedAt.toIso8601String(),
    'running_since': runningSince?.toIso8601String(),
    'before_ms': before.inMilliseconds,
    'steps': steps,
    'counter': counter,
    ...Walk.spotColumns('start', start),
  };
}

/// Whether a reading belongs on the route: not a vague one, and not a jump
/// faster than anyone runs.
bool isGoodPoint(TrackPoint? last, TrackPoint p) {
  if (p.accuracy > 35) return false;
  if (last == null) return true;
  final seconds = p.at.difference(last.at).inMilliseconds / 1000;
  return seconds > 0 && metresBetween(last.spot, p.spot) / seconds < 10;
}

/// The route for the map, with the start and end points joined on where they are
/// near. After a gap they may be far off, and a line there would be invented.
List<List<Spot>> joinEnds(List<List<Spot>> parts, Spot? start, Spot? end) {
  final out = [for (final p in parts) [...p]];
  if (out.isEmpty) return out;
  if (start != null && metresBetween(start, out.first.first) < 100) out.first.insert(0, start);
  if (end != null && metresBetween(end, out.last.last) < 100) out.last.add(end);
  return out;
}
