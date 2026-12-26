import '../../shared/providers/crud_provider.dart';
import 'note.dart';

class NoteProvider extends CrudProvider<Note> {
  NoteProvider(super.repository);

  /// [filter] is a category, 'favorites', or null for everything.
  List<Note> search(String query, String? filter) {
    final q = query.trim().toLowerCase();
    return [
      for (final n in items)
        if ((filter == null || (filter == 'favorites' ? n.favorite : n.category == filter)) && (q.isEmpty || n.title.toLowerCase().contains(q) || n.body.toLowerCase().contains(q))) n,
    ];
  }

  Future<void> togglePin(Note n) => save(n.copyWith(pinned: !n.pinned));
  Future<void> toggleFavorite(Note n) => save(n.copyWith(favorite: !n.favorite));
}
