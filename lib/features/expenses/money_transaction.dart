import 'package:material_ui/material_ui.dart';

import '../../core/utils/dates.dart';
import '../../shared/models/entity.dart';

class MoneyTransaction extends Entity {
  const MoneyTransaction({
    this.id,
    required this.isIncome,
    required this.amount,
    required this.category,
    required this.method,
    required this.date,
    this.note = '',
    this.accountId,
    this.detected = false,
    this.reference = '',
    this.sourceApp = '',
    required this.createdAt,
  });

  static const expenseCategories = {
    'Food': Icons.restaurant_rounded,
    'Groceries': Icons.local_grocery_store_rounded,
    'Travel': Icons.directions_bus_rounded,
    'Fuel': Icons.local_gas_station_rounded,
    'Bills': Icons.receipt_long_rounded,
    'Rent': Icons.home_rounded,
    'Shopping': Icons.shopping_bag_rounded,
    'Health': Icons.medical_services_rounded,
    'Education': Icons.school_rounded,
    'Entertainment': Icons.movie_rounded,
    'Loan / EMI': Icons.account_balance_rounded,
    'Transfers': Icons.swap_horiz_rounded,
    'Other': Icons.more_horiz_rounded,
  };
  static const incomeCategories = {
    'Salary': Icons.payments_rounded,
    'Business': Icons.storefront_rounded,
    'Farming': Icons.agriculture_rounded,
    'Rental income': Icons.real_estate_agent_rounded,
    'Interest': Icons.savings_rounded,
    'Gift': Icons.card_giftcard_rounded,
    'Transfers': Icons.swap_horiz_rounded,
    'Refund': Icons.replay_rounded,
    'Other income': Icons.add_card_rounded,
  };
  static const methods = ['Cash', 'UPI', 'Card', 'Bank transfer', 'Other'];
  static IconData iconOf(String category) => expenseCategories[category] ?? incomeCategories[category] ?? Icons.payments_rounded;

  @override
  final int? id;
  final bool isIncome;

  /// Always positive, in minor currency units.
  final int amount;
  final String category, method, note;
  final DateTime date, createdAt;

  /// The bank account the money moved through, if one was chosen.
  final int? accountId;

  /// Read from a bank message rather than typed in.
  final bool detected;

  /// The bank's own number for the payment, if known.
  final String reference;

  /// Where it was read from: a payment app's package name, 'sms', 'email' or
  /// 'shared'. Empty if typed in.
  final String sourceApp;
  bool get isRefund => isIncome && category == 'Refund';

  factory MoneyTransaction.fromMap(Map<String, Object?> m) => MoneyTransaction(
    id: m['id'] as int,
    isIncome: m['type'] == 'income',
    amount: m['amount']! as int,
    category: m['category']! as String,
    method: m['payment_method']! as String,
    date: DateTime.parse(m['date']! as String),
    note: m['note']! as String,
    accountId: m['account_id'] as int?,
    detected: m['source'] == 'message',
    reference: m['reference']! as String,
    sourceApp: m['source_app']! as String,
    createdAt: DateTime.parse(m['created_at']! as String),
  );

  @override
  Map<String, Object?> toMap() => {
    'id': id,
    'type': isIncome ? 'income' : 'expense',
    'amount': amount,
    'category': category,
    'payment_method': method,
    'date': dateKey(date),
    'note': note,
    'account_id': accountId,
    'source': detected ? 'message' : 'manual',
    'reference': reference,
    'source_app': sourceApp,
    'created_at': createdAt.toIso8601String(),
  };
}

/// Totals for one month.
class MonthSummary {
  MonthSummary(Iterable<MoneyTransaction> transactions) {
    final spending = <String, int>{};
    for (final t in transactions) {
      if (t.isIncome) {
        income += t.amount;
      } else {
        expense += t.amount;
        spending.update(t.category, (v) => v + t.amount, ifAbsent: () => t.amount);
      }
    }
    byCategory = Map.fromEntries(spending.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
  }
  int income = 0, expense = 0;
  int get balance => income - expense;

  /// Spending per category, largest first.
  late final Map<String, int> byCategory;
}
