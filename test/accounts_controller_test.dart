import 'package:bibliotheque_nantes/data/account_repository.dart';
import 'package:bibliotheque_nantes/data/fake_library_service.dart';
import 'package:bibliotheque_nantes/data/library_service.dart';
import 'package:bibliotheque_nantes/models/barcode_format.dart';
import 'package:bibliotheque_nantes/models/reservation.dart';
import 'package:bibliotheque_nantes/state/accounts_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryKeyValueStore store;
  late AccountsController controller;
  var nextId = 0;

  setUp(() {
    store = InMemoryKeyValueStore();
    controller = AccountsController(
      repository: AccountRepository(store),
      service: FakeLibraryService(latency: Duration.zero),
      idGenerator: () => 'id${nextId++}',
    );
  });

  test(
    'ajoute un compte, persiste la liste et le mot de passe à part',
    () async {
      await controller.load();
      final a = await controller.addAccount(
        holderName: ' Léa ',
        cardNumber: '1234 5678-90',
        password: 'secret',
      );
      expect(a.holderName, 'Léa');
      expect(a.cardNumber, '1234567890');
      expect(store.values['password.${a.id}'], 'secret');
      expect(store.values['accounts.v1'], isNot(contains('secret')));

      final reloaded = AccountsController(
        repository: AccountRepository(store),
        service: FakeLibraryService(latency: Duration.zero),
      );
      await reloaded.load();
      expect(reloaded.accounts, [a]);
    },
  );

  test('refuse des identifiants invalides sans rien enregistrer', () async {
    await controller.load();
    await expectLater(
      controller.addAccount(
        holderName: 'Tom',
        cardNumber: '1111111111',
        password: 'erreur',
      ),
      throwsA(isA<InvalidCredentialsException>()),
    );
    expect(controller.accounts, isEmpty);
    expect(store.values, isEmpty);
  });

  test('refuse une carte déjà enregistrée', () async {
    await controller.load();
    await controller.addAccount(
      holderName: 'A',
      cardNumber: '1111111111',
      password: 'x',
    );
    await expectLater(
      controller.addAccount(
        holderName: 'B',
        cardNumber: '1111111111',
        password: 'y',
      ),
      throwsStateError,
    );
  });

  test('charge les emprunts et gère les erreurs du portail', () async {
    await controller.load();
    final ok = await controller.addAccount(
      holderName: 'A',
      cardNumber: '1111111111',
      password: 'x',
    );
    await controller.refreshLoans(ok.id);
    expect(controller.loansOf(ok.id), isA<LoansLoaded>());

    await controller.updateAccount(ok);
    store.values['password.${ok.id}'] = 'horsligne';
    await controller.refreshLoans(ok.id);
    final err = controller.loansOf(ok.id) as LoansError;
    expect(err.invalidCredentials, isFalse);
  });

  test('supprime le compte et son mot de passe', () async {
    await controller.load();
    final a = await controller.addAccount(
      holderName: 'A',
      cardNumber: '1111111111',
      password: 'x',
    );
    await controller.removeAccount(a.id);
    expect(controller.accounts, isEmpty);
    expect(store.values.containsKey('password.${a.id}'), isFalse);
  });

  test('validation du numéro de carte (10 chiffres)', () {
    expect(validateCardNumber('1234567890'), isNull);
    expect(validateCardNumber('1234 5678 90'), isNull);
    expect(validateCardNumber('12345'), isNotNull);
    expect(validateCardNumber('12345abcde'), isNotNull);
    expect(validateCardNumber(''), isNotNull);
  });

  test('formats de code-barres', () {
    const n = '1234567890';
    expect(CardBarcodeFormat.defaultFormat, CardBarcodeFormat.itf);
    expect(CardBarcodeFormat.itf.dataFor(n), n);
    expect(CardBarcodeFormat.code128Web.dataFor(n), '00001234567890');
    for (final f in CardBarcodeFormat.values) {
      expect(f.canEncode(f.dataFor(n)), isTrue, reason: f.label);
    }
    // ITF code les chiffres par paires : 10 chiffres, nombre pair, OK.
    expect(CardBarcodeFormat.itf.canEncode('12345'), isFalse);
    expect(CardBarcodeFormat.fromName('inconnu'), CardBarcodeFormat.itf);
  });

  test('le service factice est déterministe par carte', () async {
    final s = FakeLibraryService(
      latency: Duration.zero,
      clock: () => DateTime(2026, 11, 28),
    );
    const c = LibraryCredentials(cardNumber: '1234567890', password: 'x');
    final l1 = (await s.fetchAccount(c)).loans;
    final l2 = (await s.fetchAccount(c)).loans;
    expect(l1.map((l) => l.title), l2.map((l) => l.title));
  });

  test('garde les derniers emprunts et les recharge au démarrage', () async {
    await controller.load();
    final a = await controller.addAccount(
      holderName: 'A',
      cardNumber: '1111111111',
      password: 'x',
    );
    await controller.refreshLoans(a.id);
    final first = controller.loansOf(a.id) as LoansLoaded;

    // Une erreur garde les emprunts précédents visibles.
    store.values['password.${a.id}'] = 'horsligne';
    await controller.refreshLoans(a.id);
    expect(controller.loansOf(a.id).latest?.loans.length, first.loans.length);

    final reloaded = AccountsController(
      repository: AccountRepository(store),
      service: FakeLibraryService(latency: Duration.zero),
    );
    await reloaded.load();
    expect(reloaded.loansOf(a.id), isA<LoansLoaded>());
    expect(reloaded.loansOf(a.id).latest!.loans.length, first.loans.length);
  });

  test('« Tout mettre à jour » traite les cartes une par une', () async {
    final service = _CountingService();
    final c = AccountsController(
      repository: AccountRepository(InMemoryKeyValueStore()),
      service: service,
      idGenerator: () => 'c${nextId++}',
    );
    await c.load();
    await c.addAccount(
      holderName: 'A',
      cardNumber: '1111111111',
      password: 'x',
    );
    await c.addAccount(
      holderName: 'B',
      cardNumber: '2222222222',
      password: 'y',
    );
    await c.refreshAll();
    expect(service.maxConcurrent, 1);
    expect(service.calls, 4); // 2 vérifications + 2 mises à jour
  });
}

class _CountingService implements LibraryService {
  int calls = 0;
  int _running = 0;
  int maxConcurrent = 0;

  @override
  bool get refreshesOnLaunch => false;

  Future<void> _run() async {
    calls++;
    _running++;
    if (_running > maxConcurrent) maxConcurrent = _running;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    _running--;
  }

  @override
  Future<void> checkCredentials(LibraryCredentials credentials) => _run();

  @override
  Future<AccountSnapshot> fetchAccount(LibraryCredentials credentials) async {
    await _run();
    return const AccountSnapshot(loans: [], reservations: []);
  }
}
