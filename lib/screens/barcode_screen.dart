import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../models/library_account.dart';

/// Code-barres plein écran, à présenter au comptoir ou à l'automate de prêt.
///
/// Fond blanc et luminosité au maximum pendant l'affichage, pour que le
/// lecteur optique le lise facilement ; la luminosité est rétablie en sortant.
class BarcodeScreen extends StatefulWidget {
  const BarcodeScreen({
    super.key,
    required this.account,
    this.controlBrightness = true,
  });

  final LibraryAccount account;

  /// Désactivé dans les tests (pas de plateforme native).
  final bool controlBrightness;

  @override
  State<BarcodeScreen> createState() => _BarcodeScreenState();
}

class _BarcodeScreenState extends State<BarcodeScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.controlBrightness) {
      ScreenBrightness.instance
          .setApplicationScreenBrightness(1.0)
          .catchError((Object _) {});
    }
  }

  @override
  void dispose() {
    if (widget.controlBrightness) {
      ScreenBrightness.instance.resetApplicationScreenBrightness().catchError(
        (Object _) {},
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final format = account.barcodeFormat;
    final encodable = format.canEncode(account.barcodeData);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          title: Text(account.holderName),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (encodable)
                  // Le code-barres prend toute la largeur de l'écran.
                  AspectRatio(
                    aspectRatio: 2.4,
                    child: BarcodeWidget(
                      barcode: format.barcode,
                      data: account.barcodeData,
                      drawText: false,
                      color: Colors.black,
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                  )
                else
                  Text(
                    'Le numéro ${account.cardNumber} ne peut pas être affiché '
                    'en ${format.label}. Choisis un autre format dans la '
                    'fiche de la carte.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black, fontSize: 18),
                  ),
                const SizedBox(height: 24),
                SelectableText(
                  _spaced(account.barcodeData),
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 28,
                    letterSpacing: 2,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  format.label,
                  style: const TextStyle(color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 00001234567890 -> « 0000 1234 5678 90 », plus lisible à recopier.
  static String _spaced(String number) {
    final buf = StringBuffer();
    for (var i = 0; i < number.length; i++) {
      if (i > 0 && i % 4 == 0) buf.write(' ');
      buf.write(number[i]);
    }
    return buf.toString();
  }
}
