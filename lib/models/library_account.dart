import 'barcode_format.dart';

/// Un compte (une carte) de la bibliothèque municipale de Nantes.
///
/// Le mot de passe n'est volontairement PAS stocké dans cet objet : il est
/// conservé à part dans le stockage sécurisé (Keychain iOS / Keystore Android)
/// et lu uniquement au moment de se connecter au portail.
class LibraryAccount {
  const LibraryAccount({
    required this.id,
    required this.holderName,
    required this.cardNumber,
    this.barcodeFormat = CardBarcodeFormat.defaultFormat,
  });

  /// Identifiant interne à l'appli (pas le numéro de carte).
  final String id;

  /// Prénom ou nom affiché (ex. « Léa »).
  final String holderName;

  /// Numéro de carte, tel qu'imprimé sous le code-barres.
  final String cardNumber;

  /// Symbologie utilisée pour afficher le code-barres.
  final CardBarcodeFormat barcodeFormat;

  /// Contenu du code-barres : « 0000 » suivi des 10 chiffres de la carte,
  /// soit 14 chiffres (format confirmé sur le portail).
  String get barcodeData => barcodeDataFor(cardNumber);

  static String barcodeDataFor(String cardNumber) => '0000$cardNumber';

  LibraryAccount copyWith({
    String? holderName,
    String? cardNumber,
    CardBarcodeFormat? barcodeFormat,
  }) {
    return LibraryAccount(
      id: id,
      holderName: holderName ?? this.holderName,
      cardNumber: cardNumber ?? this.cardNumber,
      barcodeFormat: barcodeFormat ?? this.barcodeFormat,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'holderName': holderName,
    'cardNumber': cardNumber,
    'barcodeFormat': barcodeFormat.name,
  };

  factory LibraryAccount.fromJson(Map<String, dynamic> json) {
    return LibraryAccount(
      id: json['id'] as String,
      holderName: json['holderName'] as String,
      cardNumber: json['cardNumber'] as String,
      barcodeFormat: CardBarcodeFormat.fromName(
        json['barcodeFormat'] as String?,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LibraryAccount &&
      other.id == id &&
      other.holderName == holderName &&
      other.cardNumber == cardNumber &&
      other.barcodeFormat == barcodeFormat;

  @override
  int get hashCode => Object.hash(id, holderName, cardNumber, barcodeFormat);
}
