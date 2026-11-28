import 'package:barcode_widget/barcode_widget.dart';
import 'package:bibliotheque_nantes/app.dart';
import 'package:bibliotheque_nantes/data/account_repository.dart';
import 'package:bibliotheque_nantes/data/fake_library_service.dart';
import 'package:bibliotheque_nantes/models/library_account.dart';
import 'package:bibliotheque_nantes/screens/barcode_screen.dart';
import 'package:bibliotheque_nantes/state/accounts_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  AccountsController newController() => AccountsController(
    repository: AccountRepository(InMemoryKeyValueStore()),
    service: FakeLibraryService(latency: Duration.zero),
  );

  testWidgets('ajout d\'une carte depuis l\'écran d\'accueil', (tester) async {
    // Écran de téléphone (412 x 915 points).
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final controller = newController();
    await controller.load();
    await tester.pumpWidget(
      BibliothequeApp(controller: controller, demoMode: true),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aucune carte pour l\'instant'), findsOneWidget);
    await tester.tap(find.text('Ajouter une carte'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('name')), 'Léa');
    await tester.enterText(find.byKey(const Key('card')), '1234567890');
    await tester.enterText(find.byKey(const Key('password')), 'secret');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vérifier et ajouter'));
    await tester.pumpAndSettle();

    expect(find.text('Léa'), findsOneWidget);
    expect(find.text('Carte 1234567890'), findsOneWidget);
    expect(controller.accounts, hasLength(1));
  });

  testWidgets(
    'le code-barres plein écran encode « 0000 » + le numéro de carte',
    (tester) async {
      const account = LibraryAccount(
        id: '1',
        holderName: 'Tom',
        cardNumber: '1234567890',
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: BarcodeScreen(account: account, controlBrightness: false),
        ),
      );
      final widget = tester.widget<BarcodeWidget>(find.byType(BarcodeWidget));
      expect(String.fromCharCodes(widget.data), '1234567890');
      expect(widget.barcode.name, Barcode.itf().name);
      expect(find.text('1234 5678 90'), findsOneWidget);
    },
  );
}
