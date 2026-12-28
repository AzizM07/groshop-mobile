import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Page à retrouver après la connexion (panier, « Je cherche »…).
class AfterLogin {
  AfterLogin._();
  static String? _path;
  static DateTime _at = DateTime(2000);

  /// Ouvre la connexion ; une fois connecté, l'acheteur revient sur [back].
  static void open(BuildContext context, String back) {
    _path = back;
    _at = DateTime.now();
    context.push('/login');
  }

  /// Lu une seule fois par le routeur, oublié au bout de 30 minutes.
  static String? take() {
    final p = _path;
    _path = null;
    return DateTime.now().difference(_at).inMinutes < 30 ? p : null;
  }
}
