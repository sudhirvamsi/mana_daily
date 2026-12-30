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
import 'payment_sources.dart';

enum MessageOrigin { sms, app, email, shared }

class IncomingMessage {
  const IncomingMessage({required this.text, this.sender = '', required this.time, this.origin = MessageOrigin.sms, this.app = '', this.chat = false});
  final String text, sender;
  final DateTime time;
  final MessageOrigin origin;

  /// Package name of the payment app that showed it.
  final String app;

  /// Written by a person in a chat, not by the app itself.
  final bool chat;
  bool get fromPaymentApp => origin == MessageOrigin.app && !chat && paymentApps.containsKey(app);

  /// In a payment app's wording, whoever wrote it. That alone earns no trust.
  bool get inAppWords => origin == MessageOrigin.app && paymentApps.containsKey(app);

  /// As stored with the entry; see [sourceName].
  String get source => origin == MessageOrigin.app && app.isNotEmpty ? app : origin.name;

  /// Only a bank's own SMS, or a bank's or payment app, may add something
  /// without being asked about. Anyone can write an email or a chat that looks
  /// like a bank's.
  bool get trusted =>
      fromPaymentApp ||
      // SMS apps show every message as a chat, so there the sender decides.
      (origin == MessageOrigin.sms || origin == MessageOrigin.app && !chat) &&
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
      source = m['source']! as String,
      reason = ReviewReason.values.asNameMap()[m['reason']] ?? ReviewReason.unsure;
  final int id;
  final String sender, text, source;
  final DateTime time;
  final ReviewReason reason;
  late final ParsedMessage? parsed = parseBankMessage(text, sender: sender, received: time, fromApp: paymentApps.containsKey(source));
}

/// A payment that did not go through. It is listed, but never counted.
class FailedPayment {
  FailedPayment(Map<String, Object?> m)
    : id = m['id']! as int,
      amount = m['amount']! as int,
      party = m['party']! as String,
      reference = m['reference']! as String,
      source = m['source']! as String,
      text = m['body']! as String,
      time = DateTime.parse(m['received_at']! as String);
  final int id, amount;
  final String party, reference, source, text;
  final DateTime time;
}

/// One stored message of a payment.
class PaymentMessage {
  PaymentMessage(Map<String, Object?> m) : text = m['body']! as String, source = m['source']! as String, confirmed = m['reason'] == _confirmed, time = DateTime.parse(m['received_at']! as String);
  final String text, source;

  /// Added by the user after a review.
  final bool confirmed;
  final DateTime time;
}

const _confirmed = 'confirmed';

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
/// the background. The text of a payment is kept on this phone until the payment
/// is deleted; of a balance or EMI notice only while it waits for review.
class DetectionRepository {
  DetectionRepository(this._database);
  final AppDatabase _database;

  static String _hash(String text) => sha256.convert(utf8.encode(text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim())).toString();

  Future<Outcome> process(IncomingMessage msg) async {
    final parsed = parseBankMessage(msg.text, sender: msg.sender, received: msg.time, fromApp: msg.inAppWords);
    if (parsed == null) return Outcome.ignored;
    final failed = parsed.kind == MessageKind.failed;
    if (failed && !msg.trusted && msg.origin != MessageOrigin.shared) return Outcome.ignored;
    return (await _database.db).transaction((txn) async {
      final hash = _hash(msg.text);
      final same = await txn.query('bank_messages', columns: ['received_at'], where: 'hash = ? AND received_at > ?', whereArgs: [hash, _iso(msg.time.subtract(const Duration(days: 30)))]);
      var twin = false;
      if (same.isNotEmpty) {
        final near = same.any((r) => DateTime.parse(r['received_at']! as String).difference(msg.time).abs() < const Duration(minutes: 2));
        // A reference or a running balance makes the text unique, so it is the
        // same message shown again. Without them it may be a second payment.
        if (near || msg.origin == MessageOrigin.shared || parsed.reference.isNotEmpty || parsed.balance != null || parsed.kind == MessageKind.emiDue) return Outcome.repeated;
        // "RAVI has sent ₹500" reads the same every month, so from a payment
        // app only the same words within half a day are in doubt.
        twin = !msg.fromPaymentApp || same.any((r) => DateTime.parse(r['received_at']! as String).difference(msg.time).abs() < const Duration(hours: 12));
      }

      final isPayment = failed || parsed.kind == MessageKind.credit || parsed.kind == MessageKind.debit;
      Future<void> keep(String status, {ReviewReason? why, int? transaction}) {
        // Nothing to look up later: only the fingerprint stays.
        final whole = status != 'done' || transaction != null;
        return txn.insert('bank_messages', {
          'hash': hash,
          'received_at': _iso(msg.time),
          'sender': whole ? msg.sender : '',
          'body': whole ? msg.text : '',
          'status': status,
          'reason': why?.name ?? '',
          'kind': parsed.isRefund ? 'refund' : parsed.kind.name,
          'amount': isPayment ? parsed.amount : null,
          'party': whole ? parsed.party : '',
          'reference': whole ? parsed.reference : '',
          'source': msg.source,
          'created_at': _iso(DateTime.now()),
          'transaction_id': transaction,
        });
      }

      Future<Outcome> review(ReviewReason why) async {
        await keep('review', why: why);
        return Outcome.review;
      }

      if (failed) {
        // The bank and the app may both report it.
        final told = await txn.query(
          'bank_messages',
          columns: ['reference'],
          where: "status = 'failed' AND amount = ? AND received_at BETWEEN ? AND ? AND source <> ?",
          whereArgs: [parsed.amount, _iso(msg.time.subtract(_pairWithin)), _iso(msg.time.add(_pairWithin)), msg.source],
        );
        if (told.any((r) => r['reference'] == '' || parsed.reference.isEmpty || r['reference'] == parsed.reference)) {
          await keep('done');
          return Outcome.repeated;
        }
        await keep('failed');
        return Outcome.added;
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
        final (copy, entry) = await _known(txn, parsed, account?.id, msg);
        if (copy == _Copy.certain || copy == _Copy.pair && msg.trusted) {
          if (msg.trusted) await _complete(txn, entry!, parsed, msg, account ?? await _newAccount(txn, accounts, parsed, msg.time));
          await keep('done', transaction: entry!.id);
          return Outcome.repeated;
        }
        if (copy != _Copy.none && copy != _Copy.pair) return review(copy == _Copy.byHand ? ReviewReason.byHand : ReviewReason.repeated);
      }
      if (twin) return review(ReviewReason.repeated);
      if (!trusted) return review(ReviewReason.sender);
      if (!parsed.clear) return review(ReviewReason.unsure);

      int? accountId = account?.id;
      // A payment app often names no account. Then the entry has none.
      if (account == null && !parsed.isCard && parsed.bank != null && parsed.digits != null) {
        // Two accounts could fit, or the user's own entry has no number yet.
        final clash = accounts.any((a) => a.lastDigits.isNotEmpty && a.lastDigits.endsWith(parsed.digits!) && bankKey(a.bank) == bankKey(parsed.bank!));
        if (clash || unnumbered(accounts, parsed).isNotEmpty) return review(ReviewReason.account);
        accountId = (await _newAccount(txn, accounts, parsed, msg.time))?.id;
      }
      if (accountId != null) await _setBalance(txn, accountId, parsed, msg.time);
      if (parsed.kind == MessageKind.balance) {
        await keep('done');
      } else {
        await keep('done', transaction: await txn.insert('transactions', transactionFrom(parsed, msg.time, accountId, source: msg.source).toMap()..remove('id')));
      }
      return Outcome.added;
    });
  }

  /// Adds the account a message names, or returns null if that could be wrong.
  static Future<BankAccount?> _newAccount(DatabaseExecutor db, List<BankAccount> accounts, ParsedMessage m, DateTime at) async {
    if (!m.clear || m.isCard || m.bank == null || m.digits == null) return null;
    if (accounts.any((a) => a.lastDigits.endsWith(m.digits!) && bankKey(a.bank) == bankKey(m.bank!)) || unnumbered(accounts, m).isNotEmpty) return null;
    final id = await db.insert('bank_accounts', BankAccount(bank: m.bank!, lastDigits: m.digits!, createdAt: at).toMap()..remove('id'));
    return BankAccount(id: id, bank: m.bank!, lastDigits: m.digits!, createdAt: at);
  }

  /// A second message about [entry] fills in what the first one did not say.
  static Future<void> _complete(DatabaseExecutor db, MoneyTransaction entry, ParsedMessage m, IncomingMessage msg, BankAccount? account) async {
    if (account != null) await _setBalance(db, account.id!, m, msg.time);
    if (!entry.detected) return; // What the user typed stays as it is.
    await db.update(
      'transactions',
      {
        if (entry.accountId == null && account != null) 'account_id': account.id,
        if (entry.reference.isEmpty) 'reference': m.reference,
        if (entry.note.isEmpty) 'note': m.party,
        'source_app': msg.fromPaymentApp || entry.sourceApp.isEmpty ? msg.source : entry.sourceApp,
      },
      where: 'id = ?',
      whereArgs: [entry.id],
    );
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

  static const _pairWithin = Duration(minutes: 5);

  static Future<(_Copy, MoneyTransaction?)> _known(DatabaseExecutor db, ParsedMessage m, int? accountId, IncomingMessage msg) async {
    final at = msg.time;
    final rows = await db.query(
      'transactions',
      where: 'type = ? AND amount = ? AND date BETWEEN ? AND ?',
      whereArgs: [m.isIncome ? 'income' : 'expense', m.amount, dateKey(addDays(m.date, -2)), dateKey(addDays(m.date, 2))],
    );
    var result = _Copy.none;
    MoneyTransaction? pair;
    for (final t in rows.map(MoneyTransaction.fromMap)) {
      if (m.reference.isNotEmpty && t.reference.isNotEmpty) {
        if (t.reference == m.reference) return (_Copy.certain, t);
        continue; // Two different references are two payments.
      }
      if (t.accountId != null && accountId != null && t.accountId != accountId) continue;
      if (t.detected) {
        final apart = t.createdAt.difference(at).abs();
        if (apart <= _pairWithin && await _otherHalf(db, t.id!, msg)) {
          if (pair == null || apart < pair.createdAt.difference(at).abs()) pair = t;
        } else if (apart <= const Duration(minutes: 10)) {
          result = _Copy.likely;
        }
      } else if (t.method != 'Cash' && sameDay(t.date, m.date) && result == _Copy.none) {
        result = _Copy.byHand;
      }
    }
    return pair != null ? (_Copy.pair, pair) : (result, null);
  }

  /// The bank's SMS and the payment app both report one payment, often only one
  /// of them with a reference. True if [id] has so far only come from the other.
  static Future<bool> _otherHalf(DatabaseExecutor db, int id, IncomingMessage msg) async {
    if (msg.origin != MessageOrigin.sms && !msg.fromPaymentApp) return false;
    final rows = await db.query('bank_messages', columns: ['source'], where: 'transaction_id = ?', whereArgs: [id]);
    final sources = {for (final r in rows) r['source']! as String};
    if (sources.length != 1) return false;
    return msg.origin == MessageOrigin.sms ? paymentApps.containsKey(sources.single) : sources.single == MessageOrigin.sms.name;
  }

  static Future<bool> _emiKnown(DatabaseExecutor db, int amount, DateTime due) async {
    final rows = await db.query('due_payments', where: 'amount = ? AND category = ?', whereArgs: [amount, 'Loan / EMI']);
    return rows.map(DuePayment.fromMap).any((p) => p.isPaid ? daysBetween(p.dueDate, due).abs() <= 3 : p.occurrencesUntil(addDays(due, 3)).any((d) => daysBetween(d, due).abs() <= 3));
  }

  Future<List<ReviewItem>> pending() async => [for (final r in await (await _database.db).query('bank_messages', where: "status = 'review'", orderBy: 'received_at DESC')) ReviewItem(r)];

  /// Settles a waiting message. Its text is forgotten unless it became the
  /// entry [transaction].
  Future<void> resolve(int id, {int? transaction}) async => (await _database.db).update(
    'bank_messages',
    transaction == null ? _forgotten : {'status': 'done', 'reason': _confirmed, 'transaction_id': transaction},
    where: 'id = ?',
    whereArgs: [id],
  );
  static const _forgotten = {'status': 'done', 'body': '', 'sender': '', 'reason': '', 'party': '', 'reference': ''};

  Future<List<FailedPayment>> failed() async => [for (final r in await (await _database.db).query('bank_messages', where: "status = 'failed'", orderBy: 'received_at DESC')) FailedPayment(r)];

  /// What the phone still has of the messages behind an entry, oldest first.
  Future<List<PaymentMessage>> messagesOf(int transaction) async => [
    for (final r in await (await _database.db).query('bank_messages', where: "transaction_id = ? AND body <> ''", whereArgs: [transaction], orderBy: 'received_at')) PaymentMessage(r),
  ];

  /// Deletes the text of every message, waiting ones included. Entries stay.
  Future<void> forgetTexts() async => (await _database.db).transaction((txn) async {
    await txn.update('bank_messages', _forgotten, where: "status <> 'failed'");
    await txn.update('bank_messages', {'body': '', 'sender': ''}, where: "status = 'failed'");
  });

  /// Deletes everything that was read from messages: entries and texts. The
  /// fingerprints stay for a while, so that an old message is not added again.
  Future<void> deleteTracked() async => (await _database.db).transaction((txn) async {
    await txn.delete('transactions', where: "source = 'message'");
    await txn.update('bank_messages', _forgotten);
  });

  /// Fingerprints are only needed while a repeat is still possible.
  Future<void> forgetOld(DateTime now) async => (await _database.db).delete('bank_messages', where: "status = 'done' AND body = '' AND transaction_id IS NULL AND received_at < ?", whereArgs: [_iso(now.subtract(const Duration(days: 60)))]);

  static String _iso(DateTime d) => d.toIso8601String();
}

/// [pair]: the other report of a payment already added from an SMS or an app.
enum _Copy { none, likely, byHand, pair, certain }

MoneyTransaction transactionFrom(ParsedMessage m, DateTime at, int? accountId, {String source = ''}) => MoneyTransaction(
  isIncome: m.isIncome,
  amount: m.amount!,
  category: m.category,
  method: m.method,
  date: m.date,
  note: m.party,
  accountId: accountId,
  detected: true,
  reference: m.reference,
  sourceApp: source,
  createdAt: at,
);

DuePayment emiFrom(ParsedMessage m, DateTime at) =>
    DuePayment(title: '${m.lender ?? m.bank ?? 'Loan'} EMI', description: 'Found in a bank message', category: 'Loan / EMI', amount: m.amount!, dueDate: m.dueDate ?? dateOnly(at), createdAt: at);
