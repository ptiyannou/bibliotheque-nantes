import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/library_account.dart';
import '../models/loan.dart';
import '../models/reservation.dart';

/// Petit stockage clé/valeur, pour pouvoir remplacer le stockage sécurisé
/// par une version en mémoire dans les tests.
abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Stockage chiffré : Keychain sur iOS, Keystore sur Android.
class SecureKeyValueStore implements KeyValueStore {
  SecureKeyValueStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              // Lisible après le premier déverrouillage, jamais
              // synchronisé vers un autre appareil.
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Stockage en mémoire (tests, démo).
class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Enregistre la liste des comptes de la famille et leurs mots de passe.
///
/// Tout est dans le stockage sécurisé : la liste des comptes (noms et
/// numéros de carte) sous une clé, et chaque mot de passe sous sa propre clé.
class AccountRepository {
  AccountRepository(this._store);

  final KeyValueStore _store;

  static const _accountsKey = 'accounts.v1';
  static String _passwordKey(String id) => 'password.$id';
  static String _loansKey(String id) => 'loans.$id';

  Future<List<LibraryAccount>> loadAccounts() async {
    final raw = await _store.read(_accountsKey);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return [
      for (final item in list)
        LibraryAccount.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<void> saveAccounts(List<LibraryAccount> accounts) {
    return _store.write(
      _accountsKey,
      jsonEncode([for (final a in accounts) a.toJson()]),
    );
  }

  Future<String?> readPassword(String accountId) =>
      _store.read(_passwordKey(accountId));

  Future<void> writePassword(String accountId, String password) =>
      _store.write(_passwordKey(accountId), password);

  Future<void> deletePassword(String accountId) async {
    await _store.delete(_passwordKey(accountId));
    await _store.delete(_loansKey(accountId));
  }

  /// Derniers emprunts et réservations récupérés, pour les afficher hors
  /// connexion.
  Future<CachedAccount?> readCachedLoans(String accountId) async {
    final raw = await _store.read(_loansKey(accountId));
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final resv = json['reservations'] as List<dynamic>?;
      return CachedAccount(
        loans: [
          for (final l in json['loans'] as List<dynamic>)
            Loan.fromJson(l as Map<String, dynamic>),
        ],
        fetchedAt: DateTime.parse(json['fetchedAt'] as String),
        reservations: resv == null
            ? null
            : [
                for (final r in resv)
                  Reservation.fromJson(r as Map<String, dynamic>),
              ],
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> writeCachedLoans(
    String accountId,
    List<Loan> loans,
    DateTime fetchedAt, {
    List<Reservation>? reservations,
  }) {
    return _store.write(
      _loansKey(accountId),
      jsonEncode({
        'fetchedAt': fetchedAt.toIso8601String(),
        'loans': [for (final l in loans) l.toJson()],
        'reservations': reservations == null
            ? null
            : [for (final r in reservations) r.toJson()],
      }),
    );
  }
}

class CachedAccount {
  const CachedAccount({
    required this.loans,
    required this.fetchedAt,
    this.reservations,
  });
  final List<Loan> loans;
  final DateTime fetchedAt;
  final List<Reservation>? reservations;
}
