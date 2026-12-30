import '../../shared/models/entity.dart';

class BankAccount extends Entity {
  const BankAccount({this.id, required this.bank, this.lastDigits = '', this.balance, this.balanceAt, this.fromBank = false, required this.createdAt});
  @override
  final int? id;
  final String bank;

  /// Up to four digits, which connect bank messages to this account. A full
  /// number, if entered, is only in the encrypted CardVault.
  final String lastDigits;

  /// The last balance somebody actually stated, in minor units, and when: the
  /// bank in a message, or the user. Never worked out from transactions, because
  /// the app cannot know that it has seen them all. Null until one is known.
  final int? balance;
  final DateTime? balanceAt;
  final bool fromBank;
  final DateTime createdAt;

  String get label => lastDigits.isEmpty ? bank : '$bank ··$lastDigits';

  factory BankAccount.fromMap(Map<String, Object?> m) => BankAccount(
    id: m['id'] as int,
    bank: m['bank']! as String,
    lastDigits: m['last_digits']! as String,
    balance: m['balance'] as int?,
    balanceAt: m['balance_at'] == null ? null : DateTime.parse(m['balance_at']! as String),
    fromBank: m['balance_source'] == 'bank',
    createdAt: DateTime.parse(m['created_at']! as String),
  );

  @override
  Map<String, Object?> toMap() => {
    'id': id,
    'bank': bank,
    'last_digits': lastDigits,
    'balance': balance,
    'balance_at': balanceAt?.toIso8601String(),
    'balance_source': fromBank ? 'bank' : 'manual',
    'created_at': createdAt.toIso8601String(),
  };
}
