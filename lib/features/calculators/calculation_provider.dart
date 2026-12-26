import 'package:flutter/foundation.dart';

import '../../shared/providers/crud_provider.dart';
import 'calculation.dart';
import 'calculation_repository.dart';

class CalculationProvider extends CrudProvider<Calculation> {
  CalculationProvider(CalculationRepository super.repository) : _repo = repository;
  final CalculationRepository _repo;

  List<Calculation> of(String type) => [
    for (final c in items)
      if (c.type == type) c,
  ];

  /// Pressing Calculate twice on the same values is recorded once.
  Future<void> record(Calculation c) async {
    final last = of(c.type).firstOrNull;
    if (last != null && mapEquals(last.inputs, c.inputs) && mapEquals(last.result, c.result)) return;
    await save(c);
  }

  Future<void> clear(String type) async {
    await _repo.clear(type);
    await changed();
  }
}
