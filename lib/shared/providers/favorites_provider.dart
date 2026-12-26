import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import 'crud_provider.dart';

class FavoritesProvider extends LoadableProvider {
  FavoritesProvider(this._database);
  final AppDatabase _database;
  List<String> ids = const [];

  bool has(String id) => ids.contains(id);

  @override
  Future<void> fetch() async {
    final rows = await (await _database.db).query('favorites', orderBy: 'created_at');
    ids = [for (final r in rows) r['tool_id']! as String];
  }

  Future<void> toggle(String id) async {
    final db = await _database.db;
    if (has(id)) {
      await db.delete('favorites', where: 'tool_id = ?', whereArgs: [id]);
    } else {
      await db.insert('favorites', {'tool_id': id, 'created_at': DateTime.now().toIso8601String()}, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await load();
  }
}
