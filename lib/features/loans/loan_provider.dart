import '../../shared/providers/crud_provider.dart';
import 'loan.dart';
import 'loan_repository.dart';

class LoanProvider extends CrudProvider<Loan> {
  LoanProvider(LoanRepository super.repository) : _repo = repository;
  final LoanRepository _repo;
  List<LoanPayment> payments = const [];

  @override
  Future<void> fetch() async {
    await super.fetch();
    payments = await _repo.payments.all();
  }

  List<LoanPayment> of(int loanId) => [
    for (final p in payments)
      if (p.loanId == loanId) p,
  ];
  LoanLedger ledger(Loan l) => LoanLedger(l, of(l.id!));
  int get totalRemaining => items.fold(0, (a, l) => a + ledger(l).remaining);

  Future<void> pay(LoanPayment p) async {
    await _repo.payments.save(p);
    await changed();
  }

  Future<void> removePayment(int id) async {
    await _repo.payments.delete(id);
    await changed();
  }
}
