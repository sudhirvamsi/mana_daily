import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import '../../core/database/schema.dart';
import '../providers/settings_provider.dart';

/// Message keys are translated by the screen that shows them.
class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => 'BackupException: $message';
}

class BackupInfo {
  const BackupInfo(this.createdAt, this.records);
  final DateTime createdAt;
  final int records;
}

class BackupService {
  BackupService(this._database, this._settings, this._documentsDir);
  final AppDatabase _database;
  final SettingsProvider _settings;
  final Future<Directory> Function() _documentsDir;

  static const _format = 1;

  static bool _deviceOnly(String table, Map<String, Object?> row) => table == 'user_settings' && '${row['key']}'.startsWith('device.');

  Future<Uint8List> create() async {
    final db = await _database.db;
    final tables = <String, Object?>{};
    // One transaction, so the copy is of a single moment.
    await db.transaction((txn) async {
      for (final t in dataTables) {
        tables[t] = [
          for (final r in await txn.query(t))
            if (!_deviceOnly(t, r)) r,
        ];
      }
    });
    return utf8.encode(
      jsonEncode({'app': 'mana_daily', 'format': _format, 'database_version': _database.version, 'created_at': DateTime.now().toIso8601String(), 'settings': _settings.export(), 'tables': tables}),
    );
  }

  Map<String, Object?> _parse(Uint8List bytes) {
    Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const BackupException('This file is not a Mana Daily backup.');
    }
    if (json is! Map<String, Object?> || json['app'] != 'mana_daily') throw const BackupException('This file is not a Mana Daily backup.');
    final format = json['format'], version = json['database_version'];
    if (format is! int || version is! int) throw const BackupException('This backup file is damaged.');
    if (format > _format || version > _database.version) throw const BackupException('This backup is from a newer version of the app. Please update the app first.');
    final tables = json['tables'];
    if (tables is! Map<String, Object?> || json['settings'] is! Map || DateTime.tryParse('${json['created_at']}') == null) throw const BackupException('This backup file is damaged.');
    for (final MapEntry(key: table, value: since) in tableSince.entries) {
      if (version < since) tables[table] = const <Object?>[];
    }
    for (final t in dataTables) {
      final rows = tables[t];
      if (rows is! List || rows.any((r) => r is! Map<String, Object?> || r.values.any((v) => v != null && v is! num && v is! String))) {
        throw const BackupException('This backup file is damaged.');
      }
    }
    return json;
  }

  /// Checks a file without changing anything.
  BackupInfo inspect(Uint8List bytes) {
    final json = _parse(bytes);
    final tables = json['tables']! as Map<String, Object?>;
    return BackupInfo(DateTime.parse(json['created_at']! as String), dataTables.fold(0, (a, t) => a + (tables[t]! as List).length));
  }

  /// Replaces all data. Keeps a safety copy first, and rolls back on any error.
  Future<void> restore(Uint8List bytes) async {
    final json = _parse(bytes);
    final tables = json['tables']! as Map<String, Object?>;
    await saveLocal(prefix: 'before_restore');
    final db = await _database.db;
    try {
      await db.transaction((txn) async {
        for (final t in dataTables.reversed) {
          t == 'user_settings' ? await txn.delete(t, where: "key NOT LIKE 'device.%'") : await txn.delete(t);
        }
        for (final t in dataTables) {
          final batch = txn.batch();
          for (final row in (tables[t]! as List).cast<Map<String, Object?>>()) {
            if (!_deviceOnly(t, row)) batch.insert(t, row);
          }
          await batch.commit(noResult: true);
        }
        if (json['database_version'] == 2) await keepEnteredBalances(txn);
      });
    } on DatabaseException {
      throw const BackupException('This backup file is damaged.');
    }
    await _settings.import((json['settings']! as Map).cast<String, Object?>());
  }

  Future<Directory> _dir() async => Directory(p.join((await _documentsDir()).path, 'backups')).create(recursive: true);

  /// Saves inside the app's private storage, keeping the ten newest copies.
  Future<File> saveLocal({String prefix = 'backup'}) async {
    final dir = await _dir();
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp('[:.]'), '-');
    final file = File(p.join(dir.path, '${prefix}_$stamp.json'));
    await file.writeAsBytes(await create(), flush: true);
    for (final old in (await localBackups()).skip(10)) {
      await old.delete();
    }
    return file;
  }

  /// Newest first.
  Future<List<File>> localBackups() async {
    final files = [
      await for (final f in (await _dir()).list())
        if (f is File && f.path.endsWith('.json')) f,
    ];
    final modified = {for (final f in files) f.path: await f.lastModified()};
    return files..sort((a, b) => modified[b.path]!.compareTo(modified[a.path]!));
  }

  static const _money = {'price', 'amount', 'target', 'principal', 'emi', 'balance'};

  /// One CSV per table that has data. Money is written in rupees, not paise.
  Future<Map<String, Uint8List>> exportCsv() async {
    final db = await _database.db;
    final out = <String, Uint8List>{};
    for (final t in dataTables) {
      if (t == 'user_settings' || t == 'favorites') continue;
      final rows = await db.query(t);
      if (rows.isEmpty) continue;
      final b = StringBuffer('\uFEFF${rows.first.keys.map(_csv).join(',')}\r\n'); // The BOM lets Excel read other scripts.
      for (final r in rows) {
        b.write('${r.entries.map((e) => _csv(_money.contains(e.key) && e.value is int ? ((e.value! as int) / 100).toStringAsFixed(2) : e.value)).join(',')}\r\n');
      }
      out['$t.csv'] = utf8.encode(b.toString());
    }
    return out;
  }

  static String _csv(Object? v) {
    final s = v == null ? '' : '$v';
    // A leading = + @ would run as a formula in a spreadsheet.
    final safe = v is String && s.startsWith(RegExp(r'[=+@\t]')) ? "'$s" : s;
    return safe.contains(RegExp('[",\r\n]')) ? '"${safe.replaceAll('"', '""')}"' : safe;
  }
}
