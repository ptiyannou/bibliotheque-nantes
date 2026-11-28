import 'package:barcode_widget/barcode_widget.dart';

/// Symbologies proposées pour afficher le code-barres d'une carte.
///
/// HYPOTHÈSE À VÉRIFIER : on ne connaît pas encore la symbologie exacte
/// imprimée sur les cartes de la bibliothèque municipale de Nantes. Le
/// Code 128 est le choix par défaut car il encode n'importe quel numéro et
/// est lu par quasiment tous les lecteurs de comptoir. Si la douchette ne
/// lit pas le code, l'utilisateur peut changer de format dans la fiche du
/// compte. Une fois la vraie symbologie confirmée, mettre à jour
/// [defaultFormat].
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
