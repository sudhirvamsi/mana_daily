/// The company behind a card, known from the first digits of its number.
enum CardNetwork {
  visa('VISA'),
  mastercard('Mastercard'),
  rupay('RuPay'),
  amex('American Express'),
  maestro('Maestro'),
  diners('Diners Club'),
  discover('Discover'),
  jcb('JCB');

  const CardNetwork(this.label);
  final String label;

  /// Null while there are too few digits, or for a company not listed here.
  static CardNetwork? of(String number) {
    final d = onlyDigits(number);
    bool within(int length, int from, int to) {
      if (d.length < length) return false;
      final n = int.parse(d.substring(0, length));
      return n >= from && n <= to;
    }

    if (d.startsWith('4')) return visa;
    if (within(2, 51, 55) || within(4, 2221, 2720)) return mastercard;
    if (within(2, 34, 34) || within(2, 37, 37)) return amex;
    if (within(4, 6011, 6011) || within(3, 644, 649)) return discover;
    // 65 is shared with Discover, but in India it is RuPay.
    if (within(2, 60, 60) && d.length >= 4 || within(2, 65, 65) || within(2, 81, 82) || within(3, 508, 508)) return rupay;
    if (within(4, 3528, 3589)) return jcb;
    if (within(3, 300, 305) || within(2, 36, 36) || within(2, 38, 39)) return diners;
    if (within(2, 50, 50) && d.length >= 3 || within(2, 56, 58) || within(2, 67, 67) || within(4, 6304, 6304)) return maestro;
    return null;
  }

  int get cvcLength => this == amex ? 4 : 3;
}

/// The number does not tell this for certain, so the user chooses it.
enum CardKind { debit, credit, prepaid }

String onlyDigits(String s) => s.replaceAll(RegExp('[^0-9]'), '');

/// The check digit that every card number ends with. Catches typing mistakes.
bool validCardNumber(String number) {
  final d = onlyDigits(number);
  if (d.length < 12 || d.length > 19) return false;
  var sum = 0;
  for (var i = 0; i < d.length; i++) {
    var n = int.parse(d[d.length - 1 - i]);
    if (i.isOdd && (n *= 2) > 9) n -= 9;
    sum += n;
  }
  return sum % 10 == 0;
}

/// "4111 1111 1111 1111"; American Express is written 4-6-5.
String groupCardNumber(String number) {
  final d = onlyDigits(number);
  final breaks = CardNetwork.of(d) == CardNetwork.amex ? const {4, 10} : const {4, 8, 12, 16};
  return [for (var i = 0; i < d.length; i++) '${breaks.contains(i) ? ' ' : ''}${d[i]}'].join();
}

/// "0828" becomes "08/28", and "8" becomes "08".
String formatExpiry(String text) {
  var d = onlyDigits(text);
  if (d.isNotEmpty && int.parse(d[0]) > 1) d = '0$d';
  if (d.length > 4) d = d.substring(0, 4);
  return d.length > 2 ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
}

bool validExpiry(String s) => RegExp(r'^(0[1-9]|1[0-2])/[0-9]{2}$').hasMatch(s);

/// The full numbers of an account and its card. Kept only in the encrypted
/// [CardVault], never in the database, a backup or an export.
class CardDetails {
  const CardDetails({this.accountNumber = '', this.cardNumber = '', this.expiry = '', this.cvc = '', this.kind = CardKind.debit});

  /// Digits only. The expiry is MM/YY.
  final String accountNumber, cardNumber, expiry, cvc;
  final CardKind kind;

  bool get isEmpty => accountNumber.isEmpty && cardNumber.isEmpty;
  CardNetwork? get network => CardNetwork.of(cardNumber);

  factory CardDetails.fromMap(Map<String, Object?> m) => CardDetails(
    accountNumber: '${m['account'] ?? ''}',
    cardNumber: '${m['card'] ?? ''}',
    expiry: '${m['expiry'] ?? ''}',
    cvc: '${m['cvc'] ?? ''}',
    kind: CardKind.values.asNameMap()[m['kind']] ?? CardKind.debit,
  );

  Map<String, Object?> toMap() => {'account': accountNumber, 'card': cardNumber, 'expiry': expiry, 'cvc': cvc, 'kind': kind.name};
}

/// The little of [CardDetails] that may be seen without a fingerprint.
class CardFace {
  CardFace(CardDetails d)
    : network = d.network,
      kind = d.kind,
      hasCard = d.cardNumber.isNotEmpty,
      hasAccount = d.accountNumber.isNotEmpty,
      hasExpiry = d.expiry.isNotEmpty,
      hasCvc = d.cvc.isNotEmpty,
      lastDigits = d.cardNumber.length < 4 ? '' : d.cardNumber.substring(d.cardNumber.length - 4);
  final CardNetwork? network;
  final CardKind kind;
  final bool hasCard, hasAccount, hasExpiry, hasCvc;
  final String lastDigits;
}
