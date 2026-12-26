import 'package:sqflite/sqflite.dart';

import '../../shared/models/entity.dart';
import 'app_database.dart';

/// Thrown when a save would create a record that already exists.
class DuplicateRecordException implements Exception {}

class CrudRepository<T extends Entity> {
  CrudRepository(this.database, {required this.table, required this.fromMap, required this.orderBy});

  final AppDatabase database;
  final String table;
  final T Function(Map<String, Object?>) fromMap;
  final String orderBy;

  Future<List<T>> all({String? where, List<Object?>? args}) async {
    final rows = await (await database.db).query(table, where: where, whereArgs: args, orderBy: orderBy);
    return rows.map(fromMap).toList();
  }

  Future<int> save(T item) async {
    final db = await database.db;
    final map = item.toMap()..remove('id');
    try {
      if (item.id == null) return await db.insert(table, map);
      await db.update(table, map, where: 'id = ?', whereArgs: [item.id]);
      return item.id!;
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw DuplicateRecordException();
      rethrow;
    }
  }

  Future<void> delete(int id) async => (await database.db).delete(table, where: 'id = ?', whereArgs: [id]);
}
