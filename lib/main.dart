import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'data/account_repository.dart';
import 'data/fake_library_service.dart';
import 'data/portal/portal_library_service.dart';
import 'state/accounts_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');

  // Par défaut, les emprunts viennent du vrai site de la bibliothèque.
  // `flutter run --dart-define=DEMO=true` lance la version de démo.
  const demo = bool.fromEnvironment('DEMO');
  final navigatorKey = GlobalKey<NavigatorState>();
  final controller = AccountsController(
    repository: AccountRepository(SecureKeyValueStore()),
    service: demo ? FakeLibraryService() : PortalLibraryService(navigatorKey),
  )..load();

  runApp(
    BibliothequeApp(
      controller: controller,
      navigatorKey: navigatorKey,
      demoMode: demo,
    ),
  );
}
