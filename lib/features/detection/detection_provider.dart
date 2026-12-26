import 'package:flutter/foundation.dart';

import '../../shared/providers/crud_provider.dart';
import 'detection_repository.dart';
import 'inbox.dart';
import 'message_parser.dart';

class DetectionProvider extends LoadableProvider {
  DetectionProvider(this._repo, this._inbox, {required this.onAdded});
  final DetectionRepository _repo;
  final BankInbox _inbox;

  /// Shows new accounts, transactions and EMIs, and plans their reminders.
  final Future<void> Function() onAdded;

  InboxStatus status = const InboxStatus();

  /// False until the phone has told us the status.
  bool statusKnown = false;
  List<ReviewItem> review = const [];
  Future<void>? _checking;
  bool _again = false;

  @override
  Future<void> fetch() async => review = await _repo.pending();

  void start() {
    _inbox.onArrival(check);
    check();
    _repo.forgetOld(DateTime.now()).catchError((Object e) => debugPrint('Clean-up failed: $e'));
  }

  /// Reads whatever has arrived. Calls that come in meanwhile are not lost.
  Future<void> check() {
    if (_checking != null) {
      _again = true;
      return _checking!;
    }
    return _checking = _check().whenComplete(() {
      _checking = null;
      if (_again) {
        _again = false;
        check();
      }
    });
  }

  Future<void> _check() async {
    try {
      status = await _inbox.status();
      statusKnown = true;
      notifyListeners();
      final results = await _inbox.drain(_repo);
      if (results.isEmpty) return;
      await load();
      await onAdded();
    } catch (e) {
      debugPrint('Bank messages could not be checked: ${e.runtimeType}');
    }
  }

  Future<void> configure({bool? on, bool? apps, bool? email}) async {
    await _inbox.configure(on: on ?? status.on, apps: apps ?? status.apps, email: email ?? status.email);
    status = await _inbox.status();
    notifyListeners();
  }

  Future<void> openAccessSettings() => _inbox.openAccessSettings();

  /// A message the user pasted. Always goes to review, never straight in.
  Future<Outcome> paste(String text) async {
    final result = await _repo.process(IncomingMessage(text: text, time: DateTime.now(), origin: MessageOrigin.shared));
    await load();
    return result;
  }

  Future<void> resolve(ReviewItem item) async {
    await _repo.resolve(item.id);
    await load();
  }

  Future<void> applyBalance(int accountId, ParsedMessage m, DateTime at) async {
    await _repo.applyBalance(accountId, m, at);
    await onAdded();
  }
}
