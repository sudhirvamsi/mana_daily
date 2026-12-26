import '../../shared/providers/crud_provider.dart';
import '../expenses/money_transaction.dart';
import '../expenses/transaction_provider.dart';
import 'bank_account.dart';

class BankAccountProvider extends CrudProvider<BankAccount> {
  BankAccountProvider(super.repository, this._transactions);
  final TransactionProvider _transactions;

  BankAccount? byId(int? id) => items.where((a) => a.id == id).firstOrNull;

  Iterable<BankAccount> get known => items.where((a) => a.balance != null);

  /// Sum of the known balances, or null when there is none.
  int? get total => known.isEmpty ? null : known.fold<int>(0, (sum, a) => sum + a.balance!);

  /// The oldest of the balances behind [total].
  DateTime? get totalSince => known.map((a) => a.balanceAt!).fold(null, (a, b) => a == null || b.isBefore(a) ? b : a);

  List<MoneyTransaction> transactionsOf(int id) => [
    for (final t in _transactions.items)
      if (t.accountId == id) t,
  ];

  /// How many entries are newer than the balance shown.
  int since(BankAccount a) => a.balanceAt == null ? 0 : transactionsOf(a.id!).where((t) => t.createdAt.isAfter(a.balanceAt!)).length;

  /// The account's transactions stay, no longer linked to a bank.
  @override
  Future<void> remove(int id) async {
    await super.remove(id);
    await _transactions.load();
  }
}
