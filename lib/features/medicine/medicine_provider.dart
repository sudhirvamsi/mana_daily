import '../../shared/providers/crud_provider.dart';
import 'medicine.dart';
import 'medicine_repository.dart';

class MedicineProvider extends CrudProvider<Medicine> {
  MedicineProvider(MedicineRepository super.repository, {super.onChanged, this.onMarked}) : _repo = repository;
  final MedicineRepository _repo;

  /// Runs when a dose was marked, so that its notifications go away.
  final void Function(int medicineId, DateTime at)? onMarked;
  List<DoseLog> logs = const [];

  @override
  Future<void> fetch() async {
    await super.fetch();
    logs = await _repo.logs();
  }

  List<Dose> dosesOn(DateTime day) {
    final byKey = {for (final l in logs) (l.medicineId, l.scheduledAt): l};
    return [
      for (final m in items)
        for (final at in m.dosesOn(day)) Dose(m, at, byKey[(m.id, at)]),
    ]..sort((a, b) => a.at.compareTo(b.at));
  }

  Medicine? byId(int id) => items.where((m) => m.id == id).firstOrNull;

  Future<void> mark(Dose d, DoseStatus? status) async {
    await _repo.mark(d.medicine.id!, d.at, status);
    if (status != null) onMarked?.call(d.medicine.id!, d.at);
    await changed();
  }

  Future<void> setActive(Medicine m, bool active) =>
      save(Medicine(id: m.id, name: m.name, dosage: m.dosage, times: m.times, weekdays: m.weekdays, start: m.start, end: m.end, notes: m.notes, active: active));
}
