import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import 'health_profile.dart';

class HealthProfileRepository {
  HealthProfileRepository(this._database);
  final AppDatabase _database;

  Future<HealthProfile> get() async {
    final rows = await (await _database.db).query('health_profiles', limit: 1);
    return rows.isEmpty ? const HealthProfile() : HealthProfile.fromMap(rows.first);
  }

  /// Changes only the given columns.
  Future<void> update(Map<String, Object?> changes) async {
    final current = await get();
    await (await _database.db).insert('health_profiles', {...current.toMap(), ...changes}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
