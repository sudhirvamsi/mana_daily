import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../shared/services/place_source.dart';
import 'step_log.dart';
import 'step_math.dart';
import 'walk.dart';

class StepRepository {
  StepRepository(this._database);
  final AppDatabase _database;

  /// Belongs to this phone's sensor, so backups leave 'device.' keys out.
  static const _counterKey = 'device.step_counter', _timeKey = 'device.step_time', _walkKey = 'device.active_walk', _goalKey = 'device.goal_day';

  Future<List<StepLog>> all() async => [for (final r in await (await _database.db).query('step_logs', orderBy: 'date DESC')) StepLog.fromMap(r)];

  static Future<void> _add(DatabaseExecutor db, String date, int steps, String source) => db.rawInsert(
    '''INSERT INTO step_logs(date, steps, source) VALUES(?, ?, ?)
       ON CONFLICT(date) DO UPDATE SET steps = steps + excluded.steps''',
    [date, steps, source],
  );

  /// Stores a sensor reading. With [count] false only the baseline moves, which
  /// is what Health Connect mode needs to avoid counting twice.
  Future<void> applyReading(int counter, DateTime now, {bool count = true}) async {
    await (await _database.db).transaction((txn) async {
      final rows = await txn.query('user_settings', where: 'key IN (?, ?)', whereArgs: [_counterKey, _timeKey]);
      final saved = {for (final r in rows) r['key']: r['value']! as String};
      final last = int.tryParse(saved[_counterKey] ?? ''), at = DateTime.tryParse(saved[_timeKey] ?? '');
      if (count && last != null && at != null) {
        for (final e in splitSteps(stepsBetween(last, counter), at, now).entries) {
          await _add(txn, e.key, e.value, 'sensor');
        }
      }
      for (final e in {_counterKey: '$counter', _timeKey: now.toIso8601String()}.entries) {
        await txn.insert('user_settings', {'key': e.key, 'value': e.value}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  /// The last day whose step goal was celebrated.
  Future<String?> goalDay() async {
    final rows = await (await _database.db).query('user_settings', where: 'key = ?', whereArgs: [_goalKey]);
    return rows.isEmpty ? null : rows.single['value']! as String;
  }

  Future<void> setGoalDay(String day) async => (await _database.db).insert('user_settings', {'key': _goalKey, 'value': day}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<ActiveWalk?> activeWalk() async {
    final rows = await (await _database.db).query('user_settings', where: 'key = ?', whereArgs: [_walkKey]);
    return rows.isEmpty ? null : ActiveWalk.fromJson(jsonDecode(rows.single['value']! as String) as Map<String, Object?>);
  }

  Future<void> saveActiveWalk(ActiveWalk walk) async =>
      (await _database.db).insert('user_settings', {'key': _walkKey, 'value': jsonEncode(walk.toJson())}, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Ends the active walk, keeping it as [walk] unless that is null.
  Future<void> endActiveWalk(DateTime startedAt, Walk? walk) async => (await _database.db).transaction((txn) async {
    walk == null ? await txn.delete('walk_points', where: 'walk_started = ?', whereArgs: [startedAt.toIso8601String()]) : await txn.insert('walks', walk.toMap());
    await txn.delete('user_settings', where: 'key = ?', whereArgs: [_walkKey]);
  });

  /// Fills in where a finished walk started or ended; [which] is 'start' or 'end'.
  Future<void> setSpot(DateTime startedAt, String which, Spot spot) async =>
      (await _database.db).update('walks', Walk.spotColumns(which, spot), where: 'started_at = ?', whereArgs: [startedAt.toIso8601String()]);

  Future<List<Walk>> walks() async => [for (final r in await (await _database.db).query('walks', orderBy: 'started_at DESC')) Walk.fromMap(r)];
  Future<void> removeWalk(int id) async => (await _database.db).transaction((txn) async {
    await txn.rawDelete('DELETE FROM walk_points WHERE walk_started IN (SELECT started_at FROM walks WHERE id = ?)', [id]);
    await txn.delete('walks', where: 'id = ?', whereArgs: [id]);
  });

  Future<void> addPoint(DateTime startedAt, int part, Spot s) async =>
      (await _database.db).insert('walk_points', {'walk_started': startedAt.toIso8601String(), 'part': part, 'lat': s.lat, 'lng': s.lng});

  /// The way of a walk, one list for each unbroken part.
  Future<List<List<Spot>>> route(DateTime startedAt) async {
    final parts = <int, List<Spot>>{};
    for (final r in await (await _database.db).query('walk_points', where: 'walk_started = ?', whereArgs: [startedAt.toIso8601String()], orderBy: 'id')) {
      (parts[r['part']! as int] ??= []).add(Spot((r['lat']! as num).toDouble(), (r['lng']! as num).toDouble()));
    }
    return parts.values.toList();
  }

  /// The number for the next part of a walk's way.
  Future<int> nextPart(DateTime startedAt) async {
    final r = await (await _database.db).rawQuery('SELECT COALESCE(MAX(part) + 1, 0) AS n FROM walk_points WHERE walk_started = ?', [startedAt.toIso8601String()]);
    return r.single['n']! as int;
  }

  Future<void> addManual(DateTime day, int steps) async => _add(await _database.db, dateKey(day), steps, 'manual');

  Future<void> setFromHealthConnect(DateTime day, int steps) async =>
      (await _database.db).insert('step_logs', {'date': dateKey(day), 'steps': steps, 'source': 'health_connect'}, conflictAlgorithm: ConflictAlgorithm.replace);
}
