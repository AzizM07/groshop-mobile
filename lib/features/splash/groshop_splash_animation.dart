import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

/// Animation du logo GROSHOP, affichée par splash_screen.dart.
///
/// Joue une seule fois puis reste sur le logo complet : si le préchargement
/// de l'accueil est plus long, l'écran garde le logo affiché.
/// Ne navigue jamais : c'est splash_screen.dart qui décide quand continuer.
/// SPLASH_ANIM_V2 : si l'animation ne se charge pas, on affiche le logo fixe (comme avant).
class GroshopSplashAnimation extends StatelessWidget {
  const GroshopSplashAnimation({super.key});

  /// Durée minimale à attendre pour voir l'animation en entier.
  static const Duration duration = Duration(milliseconds: 3100);

  @override
  Widget build(BuildContext context) {
    // Pleine largeur : le chariot entre par le bord gauche de l'écran.
    return SizedBox.expand(
      child: Lottie.asset(
        'assets/animations/groshop_splash.json',
        repeat: false,
        fit: BoxFit.contain,
        frameRate: FrameRate.max,
        errorBuilder: (_, __, ___) => const _FallbackLogo(),
      ),
    );
  }
}

class _FallbackLogo extends StatelessWidget {
  const _FallbackLogo();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Image.asset(
          'assets/images/logo.png',
          width: 130,
          height: 130,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}
