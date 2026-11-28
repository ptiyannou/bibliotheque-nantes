import 'package:material_ui/material_ui.dart';

/// Couleurs de l'icône : violet du site des bibliothèques et jaune.
/// Utilisées très discrètement : fonds à peine teintés, accents légers.
abstract final class BiblioColors {
  static const violet = Color(0xFF6B2F5A);
  static const jaune = Color(0xFFF6CF5E);

  /// Fond d'écran : blanc à peine teinté de violet.
  static const fondClair = Color(0xFFFBF8FA);

  /// Fond d'écran sombre : violet très profond, presque noir.
  static const fondSombre = Color(0xFF1A1418);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final base = ColorScheme.fromSeed(
    seedColor: BiblioColors.violet,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
  );
  final scheme = base.copyWith(
    // Le violet de l'icône pour les boutons et accents principaux.
    primary: dark ? const Color(0xFFE8B6D8) : BiblioColors.violet,
    onPrimary: dark ? const Color(0xFF3E1033) : Colors.white,
    primaryContainer: dark ? const Color(0xFF55234A) : const Color(0xFFF3E3EE),
    onPrimaryContainer: dark
        ? const Color(0xFFFFD8F0)
        : const Color(0xFF3E1033),
    // Le jaune, en touche douce (bandeaux, pastilles « bientôt »).
    tertiary: dark ? BiblioColors.jaune : const Color(0xFF7A5900),
    tertiaryContainer: dark ? const Color(0xFF4A3B10) : const Color(0xFFFDF1CF),
    onTertiaryContainer: dark
        ? const Color(0xFFFDE7A6)
        : const Color(0xFF3D2C00),
    secondaryContainer: dark
        ? const Color(0xFF3D2E39)
        : const Color(0xFFF2E8EF),
    onSecondaryContainer: dark
        ? const Color(0xFFF0DCEA)
        : const Color(0xFF4A2541),
    surface: dark ? BiblioColors.fondSombre : BiblioColors.fondClair,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: dark ? const Color(0xFF251D23) : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: dark ? const Color(0xFF3A2E37) : const Color(0xFFEDE3EA),
        ),
      ),
    ),
    // Initiales des cartes sur une pastille jaune pâle, clin d'œil à l'icône.
    // (voir HomeScreen)
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      elevation: 1,
    ),
  );
}
