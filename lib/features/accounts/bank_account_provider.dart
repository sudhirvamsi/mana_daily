import 'package:flutter/foundation.dart';

import '../../shared/providers/crud_provider.dart';
import '../expenses/money_transaction.dart';
import '../expenses/transaction_provider.dart';
import 'bank_account.dart';
import 'card_details.dart';
import 'card_vault.dart';

class BankAccountProvider extends CrudProvider<BankAccount> {
  BankAccountProvider(super.repository, this._transactions, this._vault);
  final TransactionProvider _transactions;
  final CardVault _vault;
  Map<String, CardFace> _faces = const {};

  @override
  Future<void> fetch() async {
    await super.fetch();
    try {
      _faces = await _vault.faces();
    } catch (e) {
      // The accounts themselves still work without it.
      debugPrint('Card details unavailable: $e');
    }
  }

  /// What may be shown of the saved numbers, or null without any.
  CardFace? faceOf(BankAccount a) => _faces[CardVault.keyOf(a)];

  /// The full numbers. Ask for the owner's fingerprint first.
  Future<CardDetails?> details(BankAccount a) => _vault.read(a);

  /// Saves both or, for a new account, neither.
  Future<int> saveWith(BankAccount a, CardDetails d) async {
    if (a.id != null) {
      if (!d.isEmpty || faceOf(a) != null) await _vault.write(CardVault.keyOf(a), d);
      return save(a);
    }
    final id = await repository.save(a);
    if (!d.isEmpty) {
      try {
        await _vault.write(CardVault.key(id, a.createdAt), d);
      } catch (_) {
        await repository.delete(id);
        rethrow;
      }
    }
    await changed();
    return id;
  }

  /// Forgets the numbers of accounts that a restored backup does not have.
  Future<void> forgetUnused() async {
    if (!loaded || error != null) return;
    try {
      await _vault.keepOnly(items);
    } catch (e) {
      debugPrint('Card details unavailable: $e');
    }
  }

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
    if (byId(id) case final a? when faceOf(a) != null) await _vault.delete(a);
    await super.remove(id);
    await _transactions.load();
  }
}
