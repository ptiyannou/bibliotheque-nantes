import 'package:bibliotheque_nantes/data/account_repository.dart';
import 'package:bibliotheque_nantes/data/fake_library_service.dart';
import 'package:bibliotheque_nantes/data/library_service.dart';
import 'package:bibliotheque_nantes/models/barcode_format.dart';
import 'package:bibliotheque_nantes/models/library_account.dart';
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
    expect(CardBarcodeFormat.code128.canEncode('1234567890'), isTrue);
    expect(CardBarcodeFormat.code39.canEncode('1234567890'), isTrue);
    expect(CardBarcodeFormat.codabar.canEncode('1234567890'), isTrue);
    // EAN-13 exige 12 ou 13 chiffres : un numéro à 10 chiffres ne passe pas.
    expect(CardBarcodeFormat.ean13.canEncode('1234567890'), isFalse);
    expect(
      CardBarcodeFormat.code128.canEncode(
        LibraryAccount.barcodeDataFor('1234567890'),
      ),
      isTrue,
    );
    expect(LibraryAccount.barcodeDataFor('1234567890'), '00001234567890');
    expect(CardBarcodeFormat.fromName('inconnu'), CardBarcodeFormat.code128);
  });

  test('le service factice est déterministe par carte', () async {
    final s = FakeLibraryService(
      latency: Duration.zero,
      clock: () => DateTime(2026, 11, 28),
    );
    const c = LibraryCredentials(cardNumber: '1234567890', password: 'x');
    final l1 = await s.fetchLoans(c);
    final l2 = await s.fetchLoans(c);
    expect(l1.map((l) => l.title), l2.map((l) => l.title));
  });
}
