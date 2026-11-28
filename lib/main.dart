import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'data/account_repository.dart';
import 'data/fake_library_service.dart';
import 'state/accounts_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');

  // Tant qu'aucun accès réel au portail n'est confirmé, on branche
  // l'implémentation factice. Pour brancher le vrai portail plus tard,
  // il suffira de remplacer FakeLibraryService ici.
  final controller = AccountsController(
    repository: AccountRepository(SecureKeyValueStore()),
    service: FakeLibraryService(),
  )..load();

  runApp(BibliothequeApp(controller: controller, demoMode: true));
}
