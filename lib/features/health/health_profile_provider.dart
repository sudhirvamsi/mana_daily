import 'package:flutter/foundation.dart';

import '../../shared/providers/crud_provider.dart';
import 'health_profile.dart';
import 'health_profile_repository.dart';

class HealthProfileProvider extends LoadableProvider {
  HealthProfileProvider(this._repo, {this.onChanged});
  final HealthProfileRepository _repo;
  final VoidCallback? onChanged;
  HealthProfile profile = const HealthProfile();

  @override
  Future<void> fetch() async => profile = await _repo.get();

  Future<void> update(Map<String, Object?> changes) async {
    await _repo.update(changes);
    await load();
    onChanged?.call();
  }
}
