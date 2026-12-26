import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import 'step_log.dart';
import 'step_math.dart';

class StepRepository {
  StepRepository(this._database);
  final AppDatabase _database;

  /// Belongs to this phone's sensor, so backups leave 'device.' keys out.
  static const _counterKey = 'device.step_counter', _timeKey = 'device.step_time';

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

  Future<void> addManual(DateTime day, int steps) async => _add(await _database.db, dateKey(day), steps, 'manual');

  Future<void> setFromHealthConnect(DateTime day, int steps) async =>
      (await _database.db).insert('step_logs', {'date': dateKey(day), 'steps': steps, 'source': 'health_connect'}, conflictAlgorithm: ConflictAlgorithm.replace);
}
