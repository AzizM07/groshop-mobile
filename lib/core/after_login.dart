import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Page à retrouver après la connexion (panier, « Je cherche »…).
class AfterLogin {
  AfterLogin._();
  static String? _path;
  static DateTime _at = DateTime(2000);

  /// Ouvre la connexion ; une fois connecté, l'acheteur revient sur [back].
  static void open(BuildContext context, String back) {
    remember(back);
    context.push('/login');
  }

  /// Le routeur envoie lui-même vers la connexion (page réservée) : on y reviendra.
  static void remember(String back) {
    _path = back;
    _at = DateTime.now();
  }

  /// Connexion fermée sans se connecter : la prochaine n'a pas à ramener là.
  static void forget() => _path = null;

  /// Où aller une fois connecté : la page demandée, sinon l'accueil du compte.
  /// (Pas l'espace acheteur pour un fournisseur.)
  static String home(String? back, bool isSupplier) {
    if (back != null && (!isSupplier || back.startsWith('/je-cherche'))) return back;
    return isSupplier ? '/supplier' : '/';
  }

  /// Lu une seule fois par le routeur, oublié au bout de 30 minutes.
  static String? take() {
    final p = _path;
    _path = null;
    return DateTime.now().difference(_at).inMinutes < 30 ? p : null;
  }
}
