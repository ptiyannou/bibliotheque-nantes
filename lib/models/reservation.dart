import 'loan.dart';

/// Une réservation (document demandé) sur une carte.
class Reservation {
  const Reservation({
    required this.title,
    this.author,
    this.branch,
    this.reservedOn,
    this.position,
    this.readyForPickup = false,
    this.pickupUntil,
    this.heldSince,
    this.status,
    this.series,
    this.coverUrl,
  });

  final String title;
  final String? author;

  /// Médiathèque où retirer le document.
  final String? branch;

  /// Date de la réservation.
  final DateTime? reservedOn;

  /// Rang dans la file d'attente (1 = prochain), si connu.
  final int? position;

  /// Le document attend en médiathèque.
  final bool readyForPickup;

  /// Date limite pour venir le chercher, si le document est arrivé.
  final DateTime? pickupUntil;

  /// Date à laquelle le document a été mis de côté (jour du mail de
  /// disponibilité), si le document est arrivé.
  final DateTime? heldSince;

  /// Statut tel que donné par le site (ex. « En transit »).
  final String? status;

  /// Série du document (ex. « Animal Jack · tome 3 »), si connue.
  final String? series;

  /// Adresse de l'image de couverture, si connue.
  final String? coverUrl;

  Map<String, dynamic> toJson() => {
    'title': title,
    'author': author,
    'branch': branch,
    'reservedOn': reservedOn?.toIso8601String(),
    'position': position,
    'readyForPickup': readyForPickup,
    'pickupUntil': pickupUntil?.toIso8601String(),
    'heldSince': heldSince?.toIso8601String(),
    'status': status,
    'series': series,
    'coverUrl': coverUrl,
  };

  factory Reservation.fromJson(Map<String, dynamic> json) => Reservation(
    title: json['title'] as String,
    author: json['author'] as String?,
    branch: json['branch'] as String?,
    reservedOn: _date(json['reservedOn']),
    position: json['position'] as int?,
    readyForPickup: json['readyForPickup'] as bool? ?? false,
    pickupUntil: _date(json['pickupUntil']),
    heldSince: _date(json['heldSince']),
    status: json['status'] as String?,
    series: json['series'] as String?,
    coverUrl: json['coverUrl'] as String?,
  );

  static DateTime? _date(Object? v) =>
      v == null ? null : DateTime.parse(v as String);
}

/// Ce qu'on lit sur le compte d'une carte.
class AccountSnapshot {
  const AccountSnapshot({required this.loans, this.reservations});

  final List<Loan> loans;

  /// Null si les réservations n'ont pas pu être lues cette fois-ci.
  final List<Reservation>? reservations;
}
