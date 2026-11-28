import 'package:barcode_widget/barcode_widget.dart';

/// Symbologies proposées pour afficher le code-barres d'une carte.
///
/// CONFIRMÉ (page « Mon compte » du portail, novembre 2026) : la carte
/// porte un Code 128 de 14 chiffres, « 0000 » suivi des 10 chiffres du
/// numéro de carte (voir [LibraryAccount.barcodeData]). Les autres formats
/// restent proposés en secours, au cas où une ancienne carte diffère.
enum CardBarcodeFormat {
  code128('Code 128'),
  code39('Code 39'),
  codabar('Codabar'),
  ean13('EAN-13');

  const CardBarcodeFormat(this.label);

  final String label;

  static const CardBarcodeFormat defaultFormat = CardBarcodeFormat.code128;

  Barcode get barcode => switch (this) {
    CardBarcodeFormat.code128 => Barcode.code128(),
    CardBarcodeFormat.code39 => Barcode.code39(),
    CardBarcodeFormat.codabar => Barcode.codabar(),
    CardBarcodeFormat.ean13 => Barcode.ean13(),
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
