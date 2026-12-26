import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../accounts/bank_account.dart';
import '../expenses/money_transaction.dart';
import '../payments/due_payment.dart';
import 'bank_names.dart';
import 'message_parser.dart';

enum MessageOrigin { sms, app, email, shared }

class IncomingMessage {
  const IncomingMessage({required this.text, this.sender = '', required this.time, this.origin = MessageOrigin.sms});
  final String text, sender;
  final DateTime time;
  final MessageOrigin origin;

  /// Only a bank's own SMS or app may add something without being asked about.
  /// Anyone can write an email or a chat that looks like a bank's.
  bool get trusted =>
      (origin == MessageOrigin.sms || origin == MessageOrigin.app) &&
      findLender(sender) != null &&
      !RegExp(r'^\+?[\d\s\-]+$').hasMatch(sender) &&
      !sender.toUpperCase().endsWith('-P'); // Advertising senders.
}

/// Why a message waits for the user.
enum ReviewReason {
  unsure('Some details were unclear'),
  sender('Not from a known bank sender'),
  account('Check which bank account this is'),
  repeated('Looks like one already added'),
  byHand('You may have added this by hand');

  const ReviewReason(this.label);
  final String label;
}

class ReviewItem {
  ReviewItem(Map<String, Object?> m)
    : id = m['id']! as int,
      sender = m['sender']! as String,
      text = m['body']! as String,
      time = DateTime.parse(m['received_at']! as String),
      reason = ReviewReason.values.asNameMap()[m['reason']] ?? ReviewReason.unsure;
  final int id;
  final String sender, text;
  final DateTime time;
  final ReviewReason reason;
  late final ParsedMessage? parsed = parseBankMessage(text, sender: sender, received: time);
}

enum Outcome { ignored, repeated, added, review }

/// The account a message is about, or null when that is not certain.
BankAccount? matchAccount(Iterable<BankAccount> accounts, ParsedMessage m) {
  final digits = m.digits;
  if (digits == null) return null;
  final found = [
    for (final a in accounts)
      if (a.lastDigits.isNotEmpty && (a.lastDigits.endsWith(digits) || digits.endsWith(a.lastDigits)) && (m.bank == null || bankKey(a.bank) == bankKey(m.bank!))) a,
  ];
  return found.length == 1 ? found.single : null;
}

/// Accounts at the message's bank whose number the app does not know.
Iterable<BankAccount> unnumbered(Iterable<BankAccount> accounts, ParsedMessage m) => accounts.where((a) => a.lastDigits.isEmpty && m.bank != null && bankKey(a.bank) == bankKey(m.bank!));

/// Turns bank messages into entries. Needs only the database, so it also runs in
/// the background. The text is kept only while a message waits for review.
class DetectionRepository {
  DetectionRepository(this._database);
  final AppDatabase _database;

  static String _hash(String text) => sha256.convert(utf8.encode(text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim())).toString();

  Future<Outcome> process(IncomingMessage msg) async {
    final parsed = parseBankMessage(msg.text, sender: msg.sender, received: msg.time);
    if (parsed == null) return Outcome.ignored;
    return (await _database.db).transaction((txn) async {
      final hash = _hash(msg.text);
      final same = await txn.query('bank_messages', columns: ['received_at'], where: 'hash = ? AND received_at > ?', whereArgs: [hash, _iso(msg.time.subtract(const Duration(days: 30)))]);
      var twin = false;
      if (same.isNotEmpty) {
        final near = same.any((r) => DateTime.parse(r['received_at']! as String).difference(msg.time).abs() < const Duration(minutes: 2));
        // A reference or a running balance makes the text unique, so it is the
        // same message shown again. Without them it may be a second payment.
        if (near || msg.origin == MessageOrigin.shared || parsed.reference.isNotEmpty || parsed.balance != null || parsed.kind == MessageKind.emiDue) return Outcome.repeated;
        twin = true;
      }

      Future<void> keep(String status, [ReviewReason? why]) => txn.insert('bank_messages', {
        'hash': hash,
        'received_at': _iso(msg.time),
        'sender': status == 'review' ? msg.sender : '',
        'body': status == 'review' ? msg.text : '',
        'status': status,
        'reason': why?.name ?? '',
      });
      Future<Outcome> review(ReviewReason why) async {
        await keep('review', why);
        return Outcome.review;
      }

      final accounts = [for (final r in await txn.query('bank_accounts')) BankAccount.fromMap(r)];
      final account = matchAccount(accounts, parsed);
      final trusted = msg.trusted && !twin;

      if (parsed.kind == MessageKind.emiDue) {
        if (parsed.dueDate != null && await _emiKnown(txn, parsed.amount!, parsed.dueDate!)) {
          await keep('done');
          return Outcome.repeated;
        }
        if (!trusted || !parsed.clear) return review(trusted ? ReviewReason.unsure : ReviewReason.sender);
        await txn.insert('due_payments', emiFrom(parsed, msg.time).toMap()..remove('id'));
        await keep('done');
        return Outcome.added;
      }

      if (parsed.kind != MessageKind.balance) {
        final copy = await _known(txn, parsed, account?.id, msg.time);
        if (copy == _Copy.certain) {
          if (trusted && account != null) await _setBalance(txn, account.id!, parsed, msg.time);
          await keep('done');
          return Outcome.repeated;
        }
        if (copy != _Copy.none) return review(copy == _Copy.byHand ? ReviewReason.byHand : ReviewReason.repeated);
      }
      if (twin) return review(ReviewReason.repeated);
      if (!trusted) return review(ReviewReason.sender);
      if (!parsed.clear) return review(ReviewReason.unsure);

      int? accountId = account?.id;
      if (account == null && !parsed.isCard) {
        // Two accounts could fit, or the user's own entry has no number yet.
        final clash = accounts.any((a) => a.lastDigits.isNotEmpty && a.lastDigits.endsWith(parsed.digits!) && bankKey(a.bank) == bankKey(parsed.bank!));
        if (clash || unnumbered(accounts, parsed).isNotEmpty) return review(ReviewReason.account);
        accountId = await txn.insert('bank_accounts', BankAccount(bank: parsed.bank!, lastDigits: parsed.digits!, createdAt: msg.time).toMap()..remove('id'));
      }
      if (accountId != null) await _setBalance(txn, accountId, parsed, msg.time);
      if (parsed.kind != MessageKind.balance) await txn.insert('transactions', transactionFrom(parsed, msg.time, accountId).toMap()..remove('id'));
      await keep('done');
      return Outcome.added;
    });
  }

  /// Stores a balance the bank reported, unless a newer one is already known.
  static Future<void> _setBalance(DatabaseExecutor db, int accountId, ParsedMessage m, DateTime at) async {
    if (m.balance == null) return;
    await db.update(
      'bank_accounts',
      {'balance': m.balance, 'balance_at': _iso(at), 'balance_source': 'bank'},
      where: 'id = ? AND (balance_at IS NULL OR balance_at <= ?)',
      whereArgs: [accountId, _iso(at)],
    );
  }

  Future<void> applyBalance(int accountId, ParsedMessage m, DateTime at) async => _setBalance(await _database.db, accountId, m, at);

  static Future<_Copy> _known(DatabaseExecutor db, ParsedMessage m, int? accountId, DateTime at) async {
    final rows = await db.query(
      'transactions',
      where: 'type = ? AND amount = ? AND date BETWEEN ? AND ?',
      whereArgs: [m.isIncome ? 'income' : 'expense', m.amount, dateKey(addDays(m.date, -2)), dateKey(addDays(m.date, 2))],
    );
    var result = _Copy.none;
    for (final t in rows.map(MoneyTransaction.fromMap)) {
      if (m.reference.isNotEmpty && t.reference.isNotEmpty) {
        if (t.reference == m.reference) return _Copy.certain;
        continue; // Two different references are two payments.
      }
      if (t.accountId != null && accountId != null && t.accountId != accountId) continue;
      if (t.detected) {
        if (t.createdAt.difference(at).abs() <= const Duration(minutes: 10)) result = _Copy.likely;
      } else if (t.method != 'Cash' && sameDay(t.date, m.date) && result == _Copy.none) {
        result = _Copy.byHand;
      }
    }
    return result;
  }

  static Future<bool> _emiKnown(DatabaseExecutor db, int amount, DateTime due) async {
    final rows = await db.query('due_payments', where: 'amount = ? AND category = ?', whereArgs: [amount, 'Loan / EMI']);
    return rows.map(DuePayment.fromMap).any((p) => p.isPaid ? daysBetween(p.dueDate, due).abs() <= 3 : p.occurrencesUntil(addDays(due, 3)).any((d) => daysBetween(d, due).abs() <= 3));
  }

  Future<List<ReviewItem>> pending() async => [for (final r in await (await _database.db).query('bank_messages', where: "status = 'review'", orderBy: 'received_at DESC')) ReviewItem(r)];

  /// Settles a waiting message and forgets its text.
  Future<void> resolve(int id) async => (await _database.db).update('bank_messages', {'status': 'done', 'body': '', 'sender': '', 'reason': ''}, where: 'id = ?', whereArgs: [id]);

  /// Fingerprints are only needed while a repeat is still possible.
  Future<void> forgetOld(DateTime now) async => (await _database.db).delete('bank_messages', where: "status = 'done' AND received_at < ?", whereArgs: [_iso(now.subtract(const Duration(days: 60)))]);

  static String _iso(DateTime d) => d.toIso8601String();
}

enum _Copy { none, likely, byHand, certain }

MoneyTransaction transactionFrom(ParsedMessage m, DateTime at, int? accountId) => MoneyTransaction(
  isIncome: m.isIncome,
  amount: m.amount!,
  category: m.category,
  method: m.method,
  date: m.date,
  note: m.party,
  accountId: accountId,
  detected: true,
  reference: m.reference,
  createdAt: at,
);

DuePayment emiFrom(ParsedMessage m, DateTime at) =>
    DuePayment(title: '${m.lender ?? m.bank ?? 'Loan'} EMI', description: 'Found in a bank message', category: 'Loan / EMI', amount: m.amount!, dueDate: m.dueDate ?? dateOnly(at), createdAt: at);
