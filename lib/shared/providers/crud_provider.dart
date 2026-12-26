import 'package:flutter/foundation.dart';

import '../../core/database/crud_repository.dart';
import '../models/entity.dart';

/// Loading and error state shared by every data provider.
abstract class LoadableProvider extends ChangeNotifier {
  bool loaded = false;
  Object? error;

  @protected
  Future<void> fetch();

  Future<void> load() async {
    try {
      await fetch();
      error = null;
      loaded = true;
    } catch (e, s) {
      error = e;
      debugPrint('$runtimeType load failed: $e\n$s');
    }
    notifyListeners();
  }
}

class CrudProvider<T extends Entity> extends LoadableProvider {
  CrudProvider(this.repository, {this.onChanged});

  final CrudRepository<T> repository;

  /// Runs after a write, e.g. to reschedule reminders.
  final VoidCallback? onChanged;
  List<T> items = const [];

  @override
  Future<void> fetch() async => items = await repository.all();

  Future<int> save(T item) async {
    final id = await repository.save(item);
    await changed();
    return id;
  }

  Future<void> remove(int id) async {
    await repository.delete(id);
    await changed();
  }

  @protected
  Future<void> changed() async {
    await load();
    onChanged?.call();
  }
}
