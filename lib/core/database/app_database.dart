import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'schema.dart';

class AppDatabase {
  AppDatabase({this.path, this.factory, this.singleInstance = true, Map<int, Migration>? migrations}) : _migrations = migrations ?? appMigrations;

  static const fileName = 'mana_daily.db';

  /// Overrides the default location. Tests pass a temp or in-memory path.
  final String? path;
  final DatabaseFactory? factory;

  /// Background work opens its own connection so that closing it cannot close
  /// the one the visible app is using.
  final bool singleInstance;
  final Map<int, Migration> _migrations;
  Future<Database>? _opening;

  int get version => _migrations.keys.reduce((a, b) => a > b ? a : b);

  Future<Database> get db async {
    final opening = _opening ??= _open();
    try {
      return await opening;
    } catch (_) {
      _opening = null; // Let the next call retry.
      rethrow;
    }
  }

  Future<Database> _open() async {
    final factory = this.factory ?? databaseFactory;
    final target = path ?? p.join(await factory.getDatabasesPath(), fileName);
    return factory.openDatabase(
      target,
      options: OpenDatabaseOptions(
        version: version,
        singleInstance: singleInstance,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        // sqflite runs both inside one transaction, so a failed migration
        // leaves the old version intact.
        onCreate: (db, v) => _migrate(db, 0, v),
        onUpgrade: _migrate,
      ),
    );
  }

  Future<void> _migrate(Database db, int from, int to) async {
    for (var v = from + 1; v <= to; v++) {
      final step = _migrations[v];
      if (step == null) throw StateError('Missing database migration $v');
      await step(db);
    }
  }

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) await (await opening).close();
  }
}
