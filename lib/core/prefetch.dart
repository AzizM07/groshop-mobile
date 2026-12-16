import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/api/products_api.dart';

/// Précharge une fiche produit dès que le doigt touche la carte (avant même le tap complet) :
/// données + toutes les photos de la galerie, pour que tout soit déjà là à l'ouverture.
void prefetchProduct(BuildContext context, String id) {
  try {
    final api = ProviderScope.containerOf(context, listen: false).read(productsApiProvider);
    api.prefetch(id);
    api.detail(id).then((p) {
      if (!context.mounted) return;
      for (final u in p.images.take(6)) {
        if (u.isEmpty) continue;
        precacheImage(CachedNetworkImageProvider(cacheManager: AppImageCache.instance, u), context, onError: (_, __) {});
      }
    }, onError: (_) {});
  } catch (_) {}
}
