import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import 'bank_names.dart';

enum MessageKind { credit, debit, balance, emiDue }

/// What one bank message says. Anything it does not say stays null: nothing is
/// guessed, and the amount moved is never taken for the balance.
class ParsedMessage {
  const ParsedMessage({
    required this.kind,
    this.amount,
    this.bank,
    this.digits,
    this.isCard = false,
    required this.date,
    this.balance,
    this.reference = '',
    this.party = '',
    this.category = 'Other',
    this.method = 'Other',
    this.dueDate,
    this.lender,
    required this.clear,
  });
  final MessageKind kind;

  /// In minor units.
  final int? amount, balance;
  final String? bank, lender;

  /// Last digits of the account, as many as the message shows (at most four).
  final String? digits;

  /// Paid by card: the digits belong to the card, so no account is known.
  final bool isCard;
  final DateTime date;
  final DateTime? dueDate;
  final String reference, party, category, method;

  /// Every important part was found and nothing contradicts it.
  final bool clear;
  bool get isIncome => kind == MessageKind.credit;
}

RegExp _re(String s) => RegExp(s, caseSensitive: false);

const _money = r'(?:\brs\.?|\binr\.?|₹)\s*:?\s*';
const _number = r'(-?\d[\d,]*(?:\.\d{1,2})?)';
const _months = r'jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec';

final _otp = _re(r'\botp\b\W{0,3}(?:(?:is|no|code)\W{1,3})?\d{4,8}\b|\b(?:otp|code|password|pin)\b.{0,80}\bis\W{0,3}\d{4,8}\b|\b\d{4,8}\b\s+(?:is|as)\b.{0,40}\b(?:otp|password|code|pin)\b');
final _failed = _re(r'\b(?:failed|declined|unsuccessful|could not be|not been|was not|has requested|is requesting|request(?:ed)? money|collect request|insufficient)\b');
final _promo = _re(r'\b(?:pre-?approved|apply now|click here to apply|eligible for|get up ?to|cashback up ?to|limited period|t&c apply)\b');
final _future = _re(r'\b(?:will|shall|would|to|may)\s+be\s+(?:auto[- ]?)?(?:debited|credited|deducted|charged|paid|transferred)\b');
final _creditWord = _re(r'\b(?:credited|deposited|received|refunded)\b|\bcredit\s+(?:of\s+)?(?:rs\b|inr\b|₹)');
final _debitWord = _re(r'\b(?:debited|withdrawn|spent|sent|paid|deducted|transferred|purchase)\b|\bdebit\s+(?:of\s+)?(?:rs\b|inr\b|₹)|\d\s*dr\b|\bmoney transfer\b');
final _billReceipt = _re(r'\bpayment\b.{0,80}\breceived\b|\breceived\b.{0,20}\bpayment\b|\breceived\b.{0,80}\btowards\b');
final _amountRe = _re('$_money$_number');
final _bareAmount = _re(
  r'\b(?:debited|credited)\s+(?:by|with|for)\s+'
  '$_number',
);
final _balanceRe = _re(
  r'(?<!minimum )(?<!min )(?<!outstanding )(?<!average )(?<!avg )(?<!low )(?:\b|(?<=avl)|(?<=avail))bal(?:ance)?\b\.?(?:(?!\.\s|\bdebited\b|\bcredited\b)[\s\S]){0,60}?'
  '$_money$_number',
);
final _bareBalance = _re(r'\b(?:avl|avail(?:able)?|clear|clr)\.?\s*bal(?:ance)?\b\s*(?:is|:|-)?\s*(-?\d[\d,]*\.\d{2})\b');
final _limitRe = _re(
  r'\b(?:lmt|limit)\b[^\d₹]{0,30}(?:'
  '$_money'
  r')?'
  '$_number',
);
final _accountRe = _re(r'\b(?:a/?c|acct|account)(?=x|\b)[\s.:\-]*(?:(?:no|number|ending|with|in)\b[\s.:\-]*)*[x*•.#]*[\s\-]?(?:[x*•.#]*(\d{3,18})|[x*•#]+(\d{2}))\b');
final _cardRe = _re(r'\bcard\b');
final _refRe = _re(r'\b(?:upi|ref(?:erence)?|refno|rrn|utr|txn|imps|neft|rtgs)\b[\s.:/\-#]*(?:(?:transaction|ref|refno|no|number|id|is|rrn|utr|txn|p2[am])\b[\s.:/\-#]*)*([a-z0-9]{8,22})\b');
final _emi = _re(r'\bemi\b|\binstal+ments?\b');
final _due = _re(r'\b(?:due|upcoming|payable|scheduled|will be|shall be|pay by)\b');

/// Reads one message, or returns null when it is not a finished transaction, a
/// balance or an EMI notice. One-time passwords are always refused.
ParsedMessage? parseBankMessage(String text, {String sender = '', required DateTime received}) {
  if (isOtp(text) || _promo.hasMatch(text)) return null;
  final failed = _failed.hasMatch(text);

  // Amounts that are a balance or a card limit must never be read as the payment.
  final other = <Match>[..._balanceRe.allMatches(text), ..._bareBalance.allMatches(text), ..._limitRe.allMatches(text)];
  final balanceMatch = _balanceRe.firstMatch(text) ?? _bareBalance.firstMatch(text);
  final balance = balanceMatch == null ? null : _minor(balanceMatch[1]!);
  final amounts = [
    for (final m in _amountRe.allMatches(text))
      if (!other.any((o) => m.start < o.end && m.end > o.start)) ?_minor(m[1]!),
  ].where((a) => a > 0).toList();
  // "debited by 500.0" with no currency sign, as SBI writes it.
  if (amounts.isEmpty) {
    final bare = _bareAmount.firstMatch(text);
    final a = bare == null ? null : _minor(bare[1]!);
    if (a != null && a > 0) amounts.add(a);
  }

  final bank = findBank(sender) ?? findBank(text);
  final accountMatch = _accountRe.firstMatch(text);
  final isCard = accountMatch == null && _cardRe.hasMatch(text);
  final digits = accountMatch == null ? null : _tail(accountMatch[1] ?? accountMatch[2]!);
  final date = _dates(text, received).where((d) => !d.isAfter(addDays(received, 1)) && daysBetween(d, received) <= 60).firstOrNull ?? dateOnly(received);

  final done = text.replaceAll(_future, ' ');
  final credit = _creditWord.firstMatch(done), debit = _debitWord.firstMatch(done);
  if (credit == null && debit == null) {
    if (_emi.hasMatch(text) && _due.hasMatch(text) && amounts.isNotEmpty) {
      final due = _dates(text, received).where((d) => daysBetween(received, d) >= -31 && daysBetween(received, d) <= 62).firstOrNull;
      final lender = findLender(sender) ?? findLender(text);
      return ParsedMessage(
        kind: MessageKind.emiDue,
        amount: amounts.first,
        bank: bank,
        digits: digits,
        date: dateOnly(received),
        dueDate: due,
        lender: lender,
        category: 'Loan / EMI',
        clear: due != null && lender != null && !failed && amounts.toSet().length == 1,
      );
    }
    if (balance == null || isCard || failed || _future.hasMatch(text)) return null;
    return ParsedMessage(kind: MessageKind.balance, bank: bank, digits: digits, date: date, balance: balance, clear: bank != null && digits != null);
  }
  if (failed || amounts.isEmpty) return null;

  // "A/c X debited; RAVI credited" is about X, so the first word counts.
  final isCredit = credit != null && (debit == null || credit.start < debit.start);
  if (isCredit && credit[0]!.toLowerCase() == 'received' && _billReceipt.hasMatch(done)) return null; // A shop or lender thanking for a payment.
  if (isCredit && isCard) return null; // A card bill being paid is not income.
  final party = _party(text, isCredit: isCredit);
  final both = credit != null && debit != null && !_re(r'debited[\s\S]*(?:;|\band\b)[\s\S]*\bcredited|\bdebited\b[\s\S]*\bcredited to\b').hasMatch(done);
  return ParsedMessage(
    kind: isCredit ? MessageKind.credit : MessageKind.debit,
    amount: amounts.first,
    bank: bank,
    digits: digits,
    isCard: isCard,
    date: date,
    balance: balance,
    reference: _reference(text),
    party: party,
    category: isCredit ? _incomeCategory(text) : _expenseCategory('$party $text'),
    method: _method(text, isCard),
    clear: bank != null && (digits != null || isCard) && !both && amounts.toSet().length == 1,
  );
}

bool isOtp(String text) => _otp.hasMatch(text);

int? _minor(String s) {
  final v = double.tryParse(s.replaceAll(',', ''));
  return v == null || v.abs() > 9999999999 ? null : toMinor(v);
}

String _tail(String digits) => digits.length > 4 ? digits.substring(digits.length - 4) : digits;

/// Every real calendar date in the text, in order. Indian order: day first.
List<DateTime> _dates(String text, DateTime received) {
  final found = <(int, DateTime)>[];
  void add(int at, int? y, int m, int d) {
    // Without a year, take the one that lands nearest.
    for (final year in y == null ? [received.year, received.year + 1, received.year - 1] : [y < 100 ? 2000 + y : y]) {
      final date = DateTime(year, m, d);
      if (date.month != m || date.day != d) return;
      if (y == null && daysBetween(received, date).abs() > 183) continue;
      found.add((at, date));
      return;
    }
  }

  for (final m in _re(r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b').allMatches(text)) {
    add(m.start, int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
  for (final m in _re(r'(?<![\d\-/.])(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})(?!\d)').allMatches(text)) {
    add(m.start, int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
  }
  for (final m in _re(
    r'(?<!\d)(\d{1,2})(?:st|nd|rd|th)?[-/. ]?('
    '$_months'
    r')[a-z]*(?:[-/., ]{0,2}(\d{4}|\d{2})(?![\d:]))?',
  ).allMatches(text)) {
    add(m.start, m[3] == null ? null : int.parse(m[3]!), _months.split('|').indexOf(m[2]!.toLowerCase()) + 1, int.parse(m[1]!));
  }
  return (found..sort((a, b) => a.$1.compareTo(b.$1))).map((e) => e.$2).toList();
}

String _reference(String text) {
  for (final m in _refRe.allMatches(text)) {
    if (RegExp(r'\d').allMatches(m[1]!).length >= 6) return m[1]!.toUpperCase();
  }
  return '';
}

final _slashParty = _re(r'\bUPI/P2[AM]/\d+/([^/\n]{2,40})');
final _semicolonParty = _re(r';\s*([^;\n]{2,40}?)\s+credited\b');
final _toParty = _re(
  r'\b(?:to|at|towards)\s+([a-z0-9][a-z0-9@&'
  "'"
  r'_\- .]{1,39}?)(?=\s+(?:on|ref|refno|upi|via|avl|is|dated|not|using|from)\b|\.\s|\.$|[,;(\n]|$)',
);
final _fromParty = _re(
  r'\b(?:from|by)\s+([a-z][a-z0-9@&'
  "'"
  r'_\- .]{1,39}?)(?=\s+(?:on|ref|refno|upi|via|avl|is|dated|not|using|to)\b|\.\s|\.$|[,;(\n]|$)',
);

String _party(String text, {required bool isCredit}) {
  for (final re in isCredit ? [_fromParty] : [_slashParty, _semicolonParty, _toParty]) {
    for (final m in re.allMatches(text)) {
      final s = m[1]!.trim();
      if (!_re(r'^\d+(?:\s|$)|^(?:your|you|a/?c\b|acct|account|card|block|know|report|rs\b|inr\b|call|sms)|\ba/?c\b').hasMatch(s)) return s;
    }
  }
  return '';
}

String _method(String text, bool isCard) {
  if (isCard || _re(r'\batm\b').hasMatch(text)) return 'Card';
  if (_re(r'\bupi\b|\bvpa\b|@[a-z]').hasMatch(text)) return 'UPI';
  return 'Bank transfer';
}

final _expenseWords = [
  for (final (category, words) in const [
    ('Loan / EMI', r'\bemi\b|\bloan\b|\binstal+ment'),
    ('Fuel', r'petrol|\bfuel|\bhpcl\b|\bbpcl\b|\biocl\b|indian ?oil|hindustan petro|bharat petro|filling station'),
    ('Food', r'swiggy|zomato|restaurant|\bcafe\b|dominos|pizza|\bkfc\b|mcdonald|biryani|bakery|eatclub'),
    ('Groceries', r'bigbasket|blinkit|zepto|d-?mart|kirana|supermarket|grofers|instamart|ratnadeep|jiomart'),
    ('Health', r'pharma|medplus|apollo|hospital|clinic|medical|diagnostic|1mg|netmeds'),
    ('Education', r'school|college|universit|tuition|academy|byju|udemy|\bfees?\b'),
    ('Travel', r'\buber\b|\bola\b|rapido|irctc|redbus|metro|makemytrip|indigo|\btoll\b|fastag|tsrtc|apsrtc'),
    ('Entertainment', r'netflix|hotstar|bookmyshow|spotify|prime video|\bpvr\b|inox'),
    ('Shopping', r'amazon|flipkart|myntra|ajio|meesho|nykaa|reliance|\bstores?\b|\bmart\b|\bmall\b'),
    ('Bills', r'electric|\bairtel\b|\bjio\b|\bbsnl\b|recharge|broadband|\bbill\b|bescom|tsspdcl|apspdcl|tgspdcl'),
    ('Rent', r'\brent\b'),
    ('Transfers', r'\bneft\b|\bimps\b|\brtgs\b|\btrf\b|transfer|/P2A/'),
  ])
    (category, _re(words)),
];
String _expenseCategory(String text) => _expenseWords.where((e) => e.$2.hasMatch(text)).firstOrNull?.$1 ?? 'Other';

String _incomeCategory(String text) {
  if (_re(r'\bsalary\b|\bpayroll\b').hasMatch(text)) return 'Salary';
  if (_re(r'\binterest\b').hasMatch(text)) return 'Interest';
  if (_re(r'\bneft\b|\bimps\b|\brtgs\b|\bupi\b|\btrf\b|transfer').hasMatch(text)) return 'Transfers';
  return 'Other income';
}
