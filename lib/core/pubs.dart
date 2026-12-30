import 'package:flutter/widgets.dart';

/// Publicités de l'app (Unity LevelPlay, avec Meta). COUPÉES : aucun SDK de pub n'est dans l'app,
/// ni sur Android ni sur iPhone, et [carte] reste vide.
///
/// Allumer : `node scripts/pubs.mjs on` à la racine du projet. Couper : `node scripts/pubs.mjs off`.
abstract final class Pubs {
  // Clés publiques, visibles dans toute app publiée : ce ne sont pas des mots de passe.
  static const cleAndroid = '2a8a9cbcd';
  static const cleIos = '2ab6814f5';

  // Emplacement « Native » de LevelPlay. Vide = l'emplacement par défaut de l'app.
  static const emplacementAndroid = 'Home_Screen';
  static const emplacementIos = '';

  // Pour mémoire, à régler dans les tableaux de bord et non dans le code :
  //   LevelPlay iOS, bloc « Native Feed iOS » : ngvq1id9j4193y75
  //   Meta iOS, app groshop-ios : 1834654852000477
  //   Meta iOS, placement native_feed_ios : 1834654852000477_1848633000602662

  /// Une carte pub sur toute la largeur. Null tant que les pubs sont coupées.
  static Widget Function()? carte;
}
