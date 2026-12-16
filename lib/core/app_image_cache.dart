import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Cache disque des photos de l'app (produits, bannières, catégories).
/// Le cache par défaut de Flutter ne garde que 200 fichiers : l'accueil en charge davantage en quelques
/// écrans, donc la bannière et les pastilles du début étaient effacées et retéléchargées à chaque ouverture.
/// Ici : 800 fichiers, gardés 30 jours.
class AppImageCache {
  AppImageCache._();
  static final CacheManager instance = CacheManager(
    Config(
      'groshopImages',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 800,
    ),
  );
}
