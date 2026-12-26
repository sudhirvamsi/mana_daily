import 'package:sqflite/sqflite.dart';

import '../../core/database/crud_repository.dart';
import 'medicine.dart';

class MedicineRepository extends CrudRepository<Medicine> {
  MedicineRepository(super.database) : super(table: 'medicine_reminders', fromMap: Medicine.fromMap, orderBy: 'is_active DESC, name COLLATE NOCASE');

  Future<List<DoseLog>> logs() async => [for (final r in await (await database.db).query('medicine_logs', orderBy: 'scheduled_at DESC')) DoseLog.fromMap(r)];

  /// A null [status] removes the mark.
  Future<void> mark(int medicineId, DateTime at, DoseStatus? status) async {
    final db = await database.db;
    if (status == null) {
      await db.delete('medicine_logs', where: 'medicine_id = ? AND scheduled_at = ?', whereArgs: [medicineId, at.toIso8601String()]);
    } else {
      await db.insert('medicine_logs', {
        'medicine_id': medicineId,
        'scheduled_at': at.toIso8601String(),
        'status': status.name,
        'logged_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }
}
