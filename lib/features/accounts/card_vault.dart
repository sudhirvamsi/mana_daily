import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'bank_account.dart';
import 'card_details.dart';

/// Encrypted key-value storage. Its key stays in the Android Keystore, so the
/// file is useless on another phone. Wrapped for tests.
class SecretStore {
  static const _storage = FlutterSecureStorage();
  Future<Map<String, String>> readAll() => _storage.readAll();
  Future<String?> read(String key) => _storage.read(key: key);
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Full account and card numbers, one entry for each account.
class CardVault {
  CardVault(this._store);
  final SecretStore _store;
  static const _prefix = 'card.';

  /// Both parts are needed. After restoring a backup the same row id could be
  /// another bank, and two banks can be created at the same moment.
  static String key(int? id, DateTime createdAt) => '$_prefix$id.${createdAt.toIso8601String()}';
  static String keyOf(BankAccount a) => key(a.id, a.createdAt);

  static CardDetails? _decode(String? s) {
    if (s == null) return null;
    try {
      return CardDetails.fromMap(jsonDecode(s) as Map<String, Object?>);
    } catch (_) {
      debugPrint('A card entry could not be read');
      return null;
    }
  }

  Future<CardDetails?> read(BankAccount a) async => _decode(await _store.read(keyOf(a)));

  Future<void> write(String key, CardDetails d) => d.isEmpty ? _store.delete(key) : _store.write(key, jsonEncode(d.toMap()));

  Future<void> delete(BankAccount a) => _store.delete(keyOf(a));

  Future<Map<String, CardFace>> faces() async => {
    for (final e in (await _store.readAll()).entries)
      if (e.key.startsWith(_prefix))
        if (_decode(e.value) case final d?) e.key: CardFace(d),
  };

  /// Removes the entries of accounts that no longer exist.
  Future<void> keepOnly(Iterable<BankAccount> accounts) async {
    final keep = {for (final a in accounts) keyOf(a)};
    for (final k in (await _store.readAll()).keys) {
      if (k.startsWith(_prefix) && !keep.contains(k)) await _store.delete(k);
    }
  }
}
