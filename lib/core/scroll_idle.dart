import 'dart:async';

/// Sait si l'utilisateur est en train de faire défiler une liste, pour garder
/// les travaux d'arrière-plan (préchargements) pour les moments de pause.
class ScrollIdle {
  ScrollIdle._();
  static final _since = Stopwatch();

  /// À appeler à chaque mouvement de la liste.
  static void touch() => _since
    ..reset()
    ..start();

  static bool get moving => _since.isRunning && _since.elapsedMilliseconds < 700;

  /// Attend que la liste soit immobile (8 s au maximum).
  static Future<void> wait() async {
    for (var i = 0; moving && i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }
}
