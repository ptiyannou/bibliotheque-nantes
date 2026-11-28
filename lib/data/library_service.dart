import '../models/reservation.dart';

/// Identifiants de connexion au portail de la bibliothèque.
class LibraryCredentials {
  const LibraryCredentials({required this.cardNumber, required this.password});

  final String cardNumber;
  final String password;
}

/// Accès aux données du portail de la bibliothèque municipale de Nantes.
///
/// Toute l'appli passe par cette interface : l'écran ne sait pas si les
/// données viennent du vrai portail ou d'une implémentation factice.
///
/// ÉTAT DES CONNAISSANCES (novembre 2026) : le compte lecteur de la
/// bibliothèque municipale de Nantes tourne sur Portfolio 8 (InMédia). Il
/// n'existe pas d'API publique, seulement une API interne protégée contre
/// l'automatisation. L'identifiant est le numéro de carte à 10 chiffres.
/// Les prêts sont servis par un appel « accountPage?type=loans » (titre,
/// auteur, dates de prêt et de retour, prolongeable, médiathèque,
/// couverture), une session par carte : c'est ce que [Loan] reprend.
/// L'appli lit donc les prêts via le vrai site (PortalLibraryService) ;
/// FakeLibraryService sert à la démo et aux tests. Une implémentation doit :
///  - se connecter avec le numéro de carte et le mot de passe ;
///  - lever [InvalidCredentialsException] si les identifiants sont refusés ;
///  - lever [LibraryUnavailableException] en cas de problème réseau/portail ;
///  - renvoyer les emprunts en cours et, si possible, les réservations.
abstract interface class LibraryService {
  /// Vrai si l'appli peut rafraîchir toute seule au démarrage. Faux pour le
  /// vrai portail : la mise à jour ne se fait que quand on la demande.
  bool get refreshesOnLaunch;

  /// Vérifie que les identifiants sont acceptés par le portail.
  Future<void> checkCredentials(LibraryCredentials credentials);

  /// Renvoie les emprunts en cours et les réservations de la carte.
  Future<AccountSnapshot> fetchAccount(LibraryCredentials credentials);
}

/// Les identifiants ont été refusés par le portail.
class InvalidCredentialsException implements Exception {
  const InvalidCredentialsException();

  @override
  String toString() => 'Numéro de carte ou mot de passe incorrect.';
}

/// Le portail est injoignable ou a répondu de façon inattendue.
class LibraryUnavailableException implements Exception {
  const LibraryUnavailableException([this.details]);

  final String? details;

  @override
  String toString() =>
      details != null && details!.startsWith('prêts illisibles')
      ? 'Le site a répondu, mais l\'appli n\'a pas su lire les prêts '
            '($details).'
      : 'Le portail de la bibliothèque est injoignable pour le moment.';
}
