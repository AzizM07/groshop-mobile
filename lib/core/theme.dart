import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design system GROSHOP — calqué sur le web (orange logo #FF7A2B, DM Sans, Fraunces).
class AppColors {
  AppColors._();

  // Orange de marque
  static const Color primary     = Color(0xFFFF7A2B);
static const Color primarySoft = Color(0x14FF7A2B);   // ⬅️ ~8% de FF7A2B
  static const Color primaryDark = Color(0xFFFF4500);

  // Neutres froids (repris de l'admin)
  static const Color text   = Color(0xFF0A0A2A);
  static const Color muted  = Color(0xFF8A8FA3);
  static const Color border = Color(0xFFECEEF2);
  static const Color panel  = Color(0xFFF7F8FA);
  static const Color soft   = Color(0xFFF2F4F7);
  static const Color white  = Color(0xFFFFFFFF);

  // États
  static const Color success = Color(0xFF12B76A);
  static const Color danger  = Color(0xFFE5484D);
}

class AppTheme {
  AppTheme._();

  /// Styles déjà calculés : GoogleFonts refait tout le calcul à chaque appel, et une seule
  /// carte produit en demande une dizaine. Les garder en mémoire rend le défilement fluide.
  static final _styles = <(double, FontWeight, Color, double), TextStyle>{};
  static TextStyle _style(double size, FontWeight weight, Color color, double height) {
    if (_styles.length > 600) _styles.clear();
    return _styles[(size, weight, color, height)] ??=
        GoogleFonts.dmSans(fontSize: size, fontWeight: weight, color: color, height: height);
  }

  static TextStyle display({
    double size = 28,
    FontWeight weight = FontWeight.w700, // max = w900, w1000 n'existe pas
    Color? color,
  }) =>
      _style(size, weight, color ?? AppColors.text, 1.15);

  static TextStyle body({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color? color,
  }) =>
      _style(size, weight, color ?? AppColors.text, 1.4);

  /// Comme le site : aucun espacement ajouté entre les lettres (Material en met par défaut).
  static TextTheme _tight(TextTheme t) {
    TextStyle? z(TextStyle? s) => s?.copyWith(letterSpacing: 0);
    return t.copyWith(
      displayLarge: z(t.displayLarge), displayMedium: z(t.displayMedium), displaySmall: z(t.displaySmall),
      headlineLarge: z(t.headlineLarge), headlineMedium: z(t.headlineMedium), headlineSmall: z(t.headlineSmall),
      titleLarge: z(t.titleLarge), titleMedium: z(t.titleMedium), titleSmall: z(t.titleSmall),
      bodyLarge: z(t.bodyLarge), bodyMedium: z(t.bodyMedium), bodySmall: z(t.bodySmall),
      labelLarge: z(t.labelLarge), labelMedium: z(t.labelMedium), labelSmall: z(t.labelSmall),
    );
  }

  static ThemeData get light {
    final base = ThemeData(brightness: Brightness.light, useMaterial3: true);
    return base.copyWith(
      // PAGE_TRANSITION_V116 : glissement opaque (pas de fondu/zoom) -> aucune page « fantôme » transparente pendant le retour
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
      scaffoldBackgroundColor: AppColors.white,
      primaryColor: AppColors.primary,
      colorScheme: base.colorScheme.copyWith(
        primary: AppColors.primary,
        secondary: AppColors.primaryDark,
        surface: AppColors.white,
        error: AppColors.danger,
      ),
      textTheme: _tight(GoogleFonts.dmSansTextTheme(base.textTheme)).apply(
        bodyColor: AppColors.text,
        displayColor: AppColors.text,
        // Comme le site : pas d’espacement ajouté entre les lettres (Material en met par défaut)
        letterSpacingFactor: 0,
      ),
      dividerColor: AppColors.border,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.white,
        surfaceTintColor: AppColors.white,
        foregroundColor: AppColors.text,
        elevation: 0,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
    );
  }
}