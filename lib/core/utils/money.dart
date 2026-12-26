import 'package:intl/intl.dart';

class Currency {
  const Currency(this.code, this.symbol, this.name);
  final String code, symbol, name;

  static const all = [
    Currency('INR', '₹', 'Indian Rupee'),
    Currency('USD', r'$', 'US Dollar'),
    Currency('EUR', '€', 'Euro'),
    Currency('GBP', '£', 'British Pound'),
    Currency('AED', 'AED ', 'UAE Dirham'),
    Currency('SAR', 'SAR ', 'Saudi Riyal'),
    Currency('SGD', r'S$', 'Singapore Dollar'),
    Currency('AUD', r'A$', 'Australian Dollar'),
    Currency('CAD', r'C$', 'Canadian Dollar'),
  ];

  static Currency of(String code) => all.firstWhere((c) => c.code == code, orElse: () => all.first);

  /// Formats a value held in major units (rupees).
  String format(num value, {bool compact = false}) {
    final locale = code == 'INR' ? 'en_IN' : 'en_US';
    final whole = (value * 100).round() % 100 == 0;
    final f = compact && value.abs() >= 100000
        ? NumberFormat.compactCurrency(locale: locale, symbol: symbol, decimalDigits: 1)
        : NumberFormat.currency(locale: locale, symbol: symbol, decimalDigits: whole ? 0 : 2);
    return f.format(value);
  }

  /// Formats a stored amount, which is held in minor units (paise).
  String minor(int amount, {bool compact = false}) => format(amount / 100, compact: compact);
}

/// Stored amounts are integers in minor units so sums stay exact.
int toMinor(num value) => (value * 100).round();
