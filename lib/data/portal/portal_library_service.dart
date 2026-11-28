import 'package:material_ui/material_ui.dart';

import '../../models/reservation.dart';
import '../../screens/portal_sync_sheet.dart';
import '../library_service.dart';

/// Implémentation réelle de [LibraryService] : ouvre le vrai site de la
/// bibliothèque dans un navigateur intégré, visible, le remplit avec les
/// identifiants de la carte et lit les emprunts que le site affiche.
///
/// Aucun appel direct à l'API interne du portail : c'est le code du site qui
/// fait les requêtes, avec ses propres protections. Si le site demande une
/// vérification, la personne la fait elle-même dans la page affichée.
class PortalLibraryService implements LibraryService {
  PortalLibraryService(this.navigatorKey);

  final GlobalKey<NavigatorState> navigatorKey;

  /// Une seule connexion au portail à la fois.
  Future<void> _queue = Future.value();

  @override
  bool get refreshesOnLaunch => false;

  @override
  Future<void> checkCredentials(LibraryCredentials credentials) async {
    await fetchAccount(credentials);
  }

  @override
  Future<AccountSnapshot> fetchAccount(LibraryCredentials credentials) {
    final run = _queue.then((_) => _open(credentials));
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<AccountSnapshot> _open(LibraryCredentials credentials) async {
    // Contexte sous le Navigator (celui du Navigator lui-même ne permet pas
    // d'ouvrir une feuille).
    final context = navigatorKey.currentState?.overlay?.context;
    if (context == null) {
      throw const LibraryUnavailableException('pas d\'écran');
    }
    final result = await showModalBottomSheet<PortalSyncResult>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      builder: (_) => PortalSyncSheet(credentials: credentials),
    );
    return switch (result) {
      PortalSyncLoans(:final snapshot) => snapshot,
      PortalSyncInvalidCredentials() =>
        throw const InvalidCredentialsException(),
      PortalSyncFailed(:final reason) => throw LibraryUnavailableException(
        reason,
      ),
      null => throw const LibraryUnavailableException('annulé'),
    };
  }
}
