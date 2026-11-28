import 'package:flutter/foundation.dart';

import '../data/account_repository.dart';
import '../data/library_service.dart';
import '../models/barcode_format.dart';
import '../models/library_account.dart';
import '../models/loan.dart';

/// État des emprunts d'un compte.
sealed class LoansState {
  const LoansState();
}

class LoansIdle extends LoansState {
  const LoansIdle();
}

class LoansLoading extends LoansState {
  const LoansLoading();
}

class LoansLoaded extends LoansState {
  const LoansLoaded(this.loans, this.fetchedAt);
  final List<Loan> loans;
  final DateTime fetchedAt;
}

class LoansError extends LoansState {
  const LoansError(this.message, {this.invalidCredentials = false});
  final String message;
  final bool invalidCredentials;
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
    _loans[accountId] = const LoansLoading();
    notifyListeners();
    try {
      final password = await _repository.readPassword(accountId);
      if (password == null) throw const InvalidCredentialsException();
      final loans = await _service.fetchLoans(
        LibraryCredentials(cardNumber: account.cardNumber, password: password),
      );
      _loans[accountId] = LoansLoaded(loans, DateTime.now());
    } on InvalidCredentialsException catch (e) {
      _loans[accountId] = LoansError(e.toString(), invalidCredentials: true);
    } on LibraryUnavailableException catch (e) {
      _loans[accountId] = LoansError(e.toString());
    } catch (_) {
      _loans[accountId] = const LoansError(
        'Impossible de récupérer les emprunts.',
      );
    }
    if (byId(accountId) != null) notifyListeners();
  }

  Future<void> refreshAll() =>
      Future.wait([for (final a in _accounts) refreshLoans(a.id)]);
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
