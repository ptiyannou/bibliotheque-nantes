import 'package:barcode_widget/barcode_widget.dart';

/// Symbologies proposées pour afficher le code-barres d'une carte.
///
/// VÉRIFIÉ (photos de deux vraies cartes plastiques, novembre 2026) : la
/// carte porte un ITF (Interleaved 2 of 5) des 10 chiffres du numéro, sans
/// chiffre de contrôle. C'est ce que lisent les automates de prêt : c'est
/// donc le format par défaut.
///
/// Le site web (page « Mon compte ») affiche, lui, un Code 128 de 14
/// chiffres : « 0000 » suivi des 10 chiffres. Il reste proposé en option,
/// ainsi que Code 39 et Codabar en secours.
enum CardBarcodeFormat {
  itf('ITF (carte plastique)'),
  code128Web('Code 128 (site web)'),
  code39('Code 39'),
  codabar('Codabar');

  const CardBarcodeFormat(this.label);

  final String label;

  static const CardBarcodeFormat defaultFormat = CardBarcodeFormat.itf;

  Barcode get barcode => switch (this) {
    CardBarcodeFormat.itf => Barcode.itf(),
    CardBarcodeFormat.code128Web => Barcode.code128(),
    CardBarcodeFormat.code39 => Barcode.code39(),
    CardBarcodeFormat.codabar => Barcode.codabar(),
  };

  /// Contenu à encoder pour un numéro de carte donné.
  String dataFor(String cardNumber) => switch (this) {
    CardBarcodeFormat.code128Web => '0000$cardNumber',
    _ => cardNumber,
  };

  /// Indique si [data] peut être encodé dans ce format.
  bool canEncode(String data) {
    if (data.isEmpty) return false;
    try {
      barcode.verify(data);
      return true;
    } on BarcodeException {
      return false;
    }
  }

  static CardBarcodeFormat fromName(String? name) {
    return CardBarcodeFormat.values.firstWhere(
      (f) => f.name == name,
      orElse: () => defaultFormat,
    );
  }
}
