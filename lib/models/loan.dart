/// Un document emprunté sur une carte.
class Loan {
  const Loan({
    required this.title,
    required this.dueDate,
    this.author,
    this.documentType,
    this.branch,
    this.renewable = false,
    this.loanDate,
    this.coverUrl,
    this.series,
  });

  final String title;
  final String? author;

  /// Livre, BD, DVD, CD…
  final String? documentType;

  /// Bibliothèque où le document a été emprunté (ex. « Médiathèque Jacques Demy »).
  final String? branch;

  /// Date de l'emprunt.
  final DateTime? loanDate;

  /// Adresse de l'image de couverture, si le portail en fournit une.
  final String? coverUrl;

  /// Série du document, avec le numéro du tome si connu
  /// (ex. « Animal Jack · tome 3 »).
  final String? series;

  /// Date de retour prévue.
  final DateTime dueDate;

  /// Le document peut-il encore être prolongé ?
  final bool renewable;

  /// Nombre de jours avant la date de retour (négatif si en retard),
  /// calculé par rapport à [today].
  int daysLeft(DateTime today) {
    final d0 = DateTime(today.year, today.month, today.day);
    final d1 = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return d1.difference(d0).inDays;
  }

  bool isOverdue(DateTime today) => daysLeft(today) < 0;

  Map<String, dynamic> toJson() => {
    'title': title,
    'author': author,
    'documentType': documentType,
    'branch': branch,
    'loanDate': loanDate?.toIso8601String(),
    'dueDate': dueDate.toIso8601String(),
    'renewable': renewable,
    'coverUrl': coverUrl,
    'series': series,
  };

  factory Loan.fromJson(Map<String, dynamic> json) => Loan(
    title: json['title'] as String,
    author: json['author'] as String?,
    documentType: json['documentType'] as String?,
    branch: json['branch'] as String?,
    loanDate: json['loanDate'] == null
        ? null
        : DateTime.parse(json['loanDate'] as String),
    dueDate: DateTime.parse(json['dueDate'] as String),
    renewable: json['renewable'] as bool? ?? false,
    coverUrl: json['coverUrl'] as String?,
    series: json['series'] as String?,
  );
}
