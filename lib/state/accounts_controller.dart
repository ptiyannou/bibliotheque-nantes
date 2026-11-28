import 'package:flutter/foundation.dart';

import '../data/account_repository.dart';
import '../data/library_service.dart';
import '../models/barcode_format.dart';
import '../models/library_account.dart';
import '../models/loan.dart';
import '../models/reservation.dart';

/// État des emprunts d'un compte.
sealed class LoansState {
  const LoansState();
}

class LoansIdle extends LoansState {
  const LoansIdle();
}

class LoansLoading extends LoansState {
  const LoansLoading([this.previous]);

  /// Emprunts déjà connus, affichés pendant la mise à jour.
  final LoansLoaded? previous;
}

class LoansLoaded extends LoansState {
  const LoansLoaded(this.loans, this.fetchedAt, {this.reservations});
  final List<Loan> loans;
  final DateTime fetchedAt;

  /// Réservations en cours ; null si elles n'ont pas pu être lues.
  final List<Reservation>? reservations;
}

class LoansError extends LoansState {
  const LoansError(
    this.message, {
    this.invalidCredentials = false,
    this.previous,
  });
  final String message;
  final bool invalidCredentials;

  /// Derniers emprunts connus, toujours affichés malgré l'erreur.
  final LoansLoaded? previous;
}

extension LoansStateX on LoansState {
  /// Les emprunts à afficher, même pendant un chargement ou après une erreur.
  LoansLoaded? get latest => switch (this) {
    LoansLoaded l => l,
    LoansLoading(:final previous) => previous,
    LoansError(:final previous) => previous,
    LoansIdle() => null,
  };
}

/// Gère la liste des comptes de la famille et leurs emprunts.
class AccountsController extends ChangeNotifier {
  AccountsController({
    required this._repository,
    required this._service,
    String Function()? idGenerator,
  }) : _newId =
           idGenerator ??
           (() => DateTime.now().microsecondsSinceEpoch.toRadixString(36));

  final AccountRepository _repository;
  final LibraryService _service;
  final String Function() _newId;

  List<LibraryAccount> _accounts = const [];
  final Map<String, LoansState> _loans = {};
  bool _loaded = false;

  List<LibraryAccount> get accounts => List.unmodifiable(_accounts);
  bool get isLoaded => _loaded;

  /// Vrai pendant « Tout mettre à jour ».
  bool get isRefreshingAll => _refreshingAll;
  bool _refreshingAll = false;

  bool get refreshesOnLaunch => _service.refreshesOnLaunch;

  LoansState loansOf(String accountId) =>
      _loans[accountId] ?? const LoansIdle();

  LibraryAccount? byId(String id) {
    for (final a in _accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<void> load() async {
    _accounts = await _repository.loadAccounts();
    for (final a in _accounts) {
      final cached = await _repository.readCachedLoans(a.id);
      if (cached != null) {
        _loans[a.id] = LoansLoaded(
          cached.loans,
          cached.fetchedAt,
          reservations: cached.reservations,
        );
      }
    }
    _loaded = true;
    notifyListeners();
  }

  /// Ajoute un compte après avoir vérifié les identifiants auprès du portail.
  /// Lève [InvalidCredentialsException] ou [LibraryUnavailableException].
  Future<LibraryAccount> addAccount({
    required String holderName,
    required String cardNumber,
    required String password,
    CardBarcodeFormat barcodeFormat = CardBarcodeFormat.defaultFormat,
  }) async {
    final number = normalizeCardNumber(cardNumber);
    if (_accounts.any((a) => a.cardNumber == number)) {
      throw StateError('Cette carte est déjà enregistrée.');
    }
    await _service.checkCredentials(
      LibraryCredentials(cardNumber: number, password: password),
    );
    final account = LibraryAccount(
      id: _newId(),
      holderName: holderName.trim(),
      cardNumber: number,
      barcodeFormat: barcodeFormat,
    );
    await _repository.writePassword(account.id, password);
    _accounts = [..._accounts, account];
    await _repository.saveAccounts(_accounts);
    notifyListeners();
    return account;
  }

  /// Modifie le nom, le format de code-barres et, si fourni, le mot de passe.
  Future<void> updateAccount(
    LibraryAccount updated, {
    String? newPassword,
  }) async {
    if (newPassword != null && newPassword.isNotEmpty) {
      await _service.checkCredentials(
        LibraryCredentials(
          cardNumber: updated.cardNumber,
          password: newPassword,
        ),
      );
      await _repository.writePassword(updated.id, newPassword);
      _loans.remove(updated.id);
    }
    _accounts = [for (final a in _accounts) a.id == updated.id ? updated : a];
    await _repository.saveAccounts(_accounts);
    notifyListeners();
  }

  Future<void> removeAccount(String id) async {
    _accounts = _accounts.where((a) => a.id != id).toList();
    _loans.remove(id);
    await _repository.saveAccounts(_accounts);
    await _repository.deletePassword(id);
    notifyListeners();
  }

  Future<void> refreshLoans(String accountId) async {
    final account = byId(accountId);
    if (account == null) return;
    final previous = loansOf(accountId).latest;
    _loans[accountId] = LoansLoading(previous);
    notifyListeners();
    try {
      final password = await _repository.readPassword(accountId);
      if (password == null) throw const InvalidCredentialsException();
      final snap = await _service.fetchAccount(
        LibraryCredentials(cardNumber: account.cardNumber, password: password),
      );
      final now = DateTime.now();
      // Si les réservations n'ont pas pu être lues, on garde les dernières.
      final reservations = snap.reservations ?? previous?.reservations;
      _loans[accountId] = LoansLoaded(
        snap.loans,
        now,
        reservations: reservations,
      );
      await _repository.writeCachedLoans(
        accountId,
        snap.loans,
        now,
        reservations: reservations,
      );
    } on InvalidCredentialsException catch (e) {
      _loans[accountId] = LoansError(
        e.toString(),
        invalidCredentials: true,
        previous: previous,
      );
    } on LibraryUnavailableException catch (e) {
      _loans[accountId] = LoansError(e.toString(), previous: previous);
    } catch (_) {
      _loans[accountId] = LoansError(
        'Impossible de récupérer les emprunts.',
        previous: previous,
      );
    }
    if (byId(accountId) != null) notifyListeners();
  }

  /// Met à jour les cartes une par une (le portail ne gère qu'une
  /// connexion à la fois).
  Future<void> refreshAll() async {
    if (_refreshingAll) return;
    _refreshingAll = true;
    notifyListeners();
    try {
      for (final a in [..._accounts]) {
        await refreshLoans(a.id);
      }
    } finally {
      _refreshingAll = false;
      notifyListeners();
    }
  }
}

/// Retire espaces et tirets d'un numéro de carte saisi.
String normalizeCardNumber(String input) =>
    input.replaceAll(RegExp(r'[\s-]'), '');

/// Les cartes de Nantes portent un numéro à 10 chiffres (source : étude du
/// portail Portfolio). Renvoie un message d'erreur, ou null si valide.
String? validateCardNumber(String? input) {
  final n = normalizeCardNumber(input ?? '');
  if (n.isEmpty) return 'Saisis le numéro de carte.';
  if (!RegExp(r'^\d{10}$').hasMatch(n)) {
    return 'Le numéro de carte compte 10 chiffres.';
  }
  return null;
}
