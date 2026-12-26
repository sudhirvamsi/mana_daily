import '../../shared/providers/crud_provider.dart';
import 'savings_goal.dart';
import 'savings_repository.dart';

class SavingsProvider extends CrudProvider<SavingsGoal> {
  SavingsProvider(SavingsRepository super.repository) : _repo = repository;
  final SavingsRepository _repo;
  List<Contribution> contributions = const [];

  @override
  Future<void> fetch() async {
    await super.fetch();
    contributions = await _repo.contributions.all();
  }

  List<Contribution> of(int goalId) => [
    for (final c in contributions)
      if (c.goalId == goalId) c,
  ];
  int saved(int goalId) => of(goalId).fold(0, (a, c) => a + c.amount);
  int get totalSaved => contributions.fold(0, (a, c) => a + c.amount);

  Future<void> contribute(Contribution c) async {
    await _repo.contributions.save(c);
    await changed();
  }

  Future<void> removeContribution(int id) async {
    await _repo.contributions.delete(id);
    await changed();
  }
}
