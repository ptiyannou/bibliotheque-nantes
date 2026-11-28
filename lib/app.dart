import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'state/accounts_controller.dart';

class BibliothequeApp extends StatelessWidget {
  const BibliothequeApp({
    super.key,
    required this.controller,
    this.navigatorKey,
    this.demoMode = false,
  });

  final GlobalKey<NavigatorState>? navigatorKey;

  final AccountsController controller;

  /// Affiche un bandeau « données de démonstration ».
  final bool demoMode;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: controller,
      child: MaterialApp(
        navigatorKey: navigatorKey,
        title: 'Biblio Nantes',
        debugShowCheckedModeBanner: false,
        locale: const Locale('fr', 'FR'),
        supportedLocales: const [Locale('fr', 'FR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00796B)),
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF00796B),
            brightness: Brightness.dark,
          ),
        ),
        home: HomeScreen(demoMode: demoMode),
      ),
    );
  }
}
