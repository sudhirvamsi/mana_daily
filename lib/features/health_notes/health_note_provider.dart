import '../../shared/providers/crud_provider.dart';
import 'health_note.dart';

class HealthNoteProvider extends CrudProvider<HealthNote> {
  HealthNoteProvider(super.repository);

  List<HealthNote> search(String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty
        ? items
        : [
            for (final n in items)
              if ('${n.title}\n${n.symptoms}\n${n.observations}'.toLowerCase().contains(q)) n,
          ];
  }
}
