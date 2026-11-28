import 'dart:math';

import '../models/loan.dart';
import '../models/reservation.dart';
import 'library_service.dart';

/// Implémentation factice de [LibraryService], utilisée tant que la
/// connexion au vrai portail n'est pas confirmée.
///
/// Règles de la démo :
///  - le mot de passe « erreur » simule des identifiants refusés ;
///  - le mot de passe « horsligne » simule un portail injoignable ;
///  - sinon, chaque numéro de carte renvoie toujours les mêmes emprunts
///    (générés à partir du numéro), avec des dates de retour réalistes.
class FakeLibraryService implements LibraryService {
  FakeLibraryService({
    this.latency = const Duration(milliseconds: 600),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration latency;
  final DateTime Function() _clock;

  static const _catalogue = <(String, String, String)>[
    ('Le Petit Prince', 'Antoine de Saint-Exupéry', 'Livre'),
    ('Astérix chez les Bretons', 'Goscinny et Uderzo', 'BD'),
    ('Vingt mille lieues sous les mers', 'Jules Verne', 'Livre'),
    ('Les Demoiselles de Rochefort', 'Jacques Demy', 'DVD'),
    ('Mortelle Adèle, tome 1', 'Mr Tan', 'BD'),
    ('La Tresse', 'Laetitia Colombani', 'Livre'),
    ('Le Voyage de Chihiro', 'Hayao Miyazaki', 'DVD'),
    ('Michel Strogoff', 'Jules Verne', 'Livre'),
    ('Les Cahiers d\'Esther', 'Riad Sattouf', 'BD'),
    ('Dans la forêt', 'Jean Hegland', 'Livre'),
  ];

  static const _branches = [
    'Médiathèque Jacques Demy',
    'Médiathèque Floresca Guépin',
    'Médiathèque Luce Courville',
    'Bibliothèque Chronographe',
  ];

  Future<void> _simulate(LibraryCredentials c) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (c.password == 'erreur') throw const InvalidCredentialsException();
    if (c.password == 'horsligne') {
      throw const LibraryUnavailableException('simulation');
    }
  }

  @override
  bool get refreshesOnLaunch => true;

  @override
  Future<void> checkCredentials(LibraryCredentials credentials) =>
      _simulate(credentials);

  @override
  Future<AccountSnapshot> fetchAccount(LibraryCredentials credentials) async {
    await _simulate(credentials);
    final rng = Random(credentials.cardNumber.hashCode);
    final today = _clock();
    final count = rng.nextInt(5); // 0 à 4 emprunts
    final picked = [..._catalogue]..shuffle(rng);
    final loans = [
      for (final (title, author, type) in picked.take(count))
        Loan(
          title: title,
          author: author,
          documentType: type,
          branch: _branches[rng.nextInt(_branches.length)],
          // de 3 jours de retard à 4 semaines d'avance
          loanDate: DateTime(
            today.year,
            today.month,
            today.day,
          ).subtract(Duration(days: 7 + rng.nextInt(14))),
          dueDate: DateTime(
            today.year,
            today.month,
            today.day,
          ).add(Duration(days: rng.nextInt(32) - 3)),
          renewable: rng.nextBool(),
        ),
    ]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final reservations = [
      if (rng.nextBool())
        Reservation(
          title: picked.last.$1,
          author: picked.last.$2,
          branch: _branches[rng.nextInt(_branches.length)],
          readyForPickup: true,
          pickupUntil: DateTime(
            today.year,
            today.month,
            today.day,
          ).add(const Duration(days: 6)),
        ),
      if (rng.nextBool())
        Reservation(
          title: picked[picked.length - 2].$1,
          author: picked[picked.length - 2].$2,
          branch: _branches[rng.nextInt(_branches.length)],
          position: 1 + rng.nextInt(4),
        ),
    ];
    return AccountSnapshot(loans: loans, reservations: reservations);
  }
}
