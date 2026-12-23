import 'package:groshop/core/prefetch.dart';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/content_direction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme.dart';
import '../../../data/api/products_api.dart';
import '../../../data/models/product.dart';
import '../../../widgets/product_card.dart'; // TREND_CARDS_APP_V114

// ═══════════════ Réglages rapides ═══════════════

/// Nombre de produits dans la ligne horizontale.
const _maxItems = 12;

/// Combien de cartes tiennent sur la largeur de l'écran (2.2 = deux cartes
/// entières + le début de la 3e, pour montrer qu'on peut faire défiler).
const _cardsPerScreen = 2.3;

const _gap = 12.0;
const _sidePad = 16.0;
const _radius = 16.0;

const _ink = Color(0xFF0F1419);
const _muted = Color(0xFF6B7280);
const _star = Color(0xFFF5A623);
const _moqBlue = Color(0xFF2563EB);
const _imgBg = Color(0xFFF5F5F5);
const _flame = Color(0xFFFF7F02);

/// 1234.5 → « 1 234,50 »
String formatTnd(num? n) {
  final v = n ?? 0;
  final parts = v.toStringAsFixed(2).split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    if (i != 0 && (intPart.length - i) % 3 == 0) buf.write(' ');
    buf.write(intPart[i]);
  }
  return '${buf.toString()},${parts[1]}';
}

String _unitLabel(String unit, int qty) {
  final u = unit.trim().toLowerCase();
  if (u.isEmpty || u == 'pcs' || u == 'pc' || u == 'piece' || u == 'pièce') {
    return qty > 1 ? 'pièces' : 'pièce';
  }
  return unit;
}

String _soldLabel(int sold) =>
    sold >= 1000 ? '${(sold / 1000).toStringAsFixed(1).replaceAll('.', ',')}k vendus' : '$sold vendus';

/// Section « Best Sellers » de l'accueil : une ligne horizontale de cartes
/// (grande photo arrondie, nom sur 2 lignes, prix, note · ventes, minimum
/// de commande). Données : [trendingProvider].
class BestSellers extends ConsumerWidget {
  const BestSellers({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(trendingProvider).valueOrNull ?? const <Product>[];
    if (items.isEmpty) return const SizedBox.shrink();
    final list = items.take(_maxItems).toList();

    final screenW = MediaQuery.sizeOf(context).width;
    final cardW = ((screenW - _sidePad - _gap * 2) / _cardsPerScreen).clamp(160.0, 220.0).toDouble(); // >= 160 : la ligne d'étoiles de la carte ne déborde jamais
    // Aucune hauteur fixe : la ligne prend la hauteur de ses cartes (photo + textes),
    // quelle que soit la taille de police du téléphone → jamais de débordement.

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Titre ──
          InkWell(
            onTap: () => context.push('/tendances'),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(_sidePad, 0, 8, 0),
              child: Row(
                children: [
                  const Icon(Icons.local_fire_department_rounded, size: 24, color: _flame),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Best Sellers',
                        style: AppTheme.body(size: 20, weight: FontWeight.w700, color: _ink)),
                  ),
                  const SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(Icons.chevron_right_rounded, size: 24, color: _ink),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),

          // ── Cartes ──
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: _sidePad),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < list.length; i++) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  SizedBox(width: cardW, child: ProductCard(product: list[i])),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte produit verticale (aussi utilisée par l'écran Tendances).
class BestSellerCard extends StatelessWidget {
  final Product product;
  final double width;
  const BestSellerCard({super.key, required this.product, required this.width});

  @override
  Widget build(BuildContext context) {
    final p = product;
    final (mn, mx) = p.priceRange;
    final sold = p.soldCount ?? 0;
    final rating = p.ratingAvg;
    final moq = p.moq ?? 0;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    // Petites cartes (accueil : ~3 par écran) → textes un peu plus petits
    final small = width < 150;

    final meta = <String>[
      if (rating != null && rating > 0) rating.toStringAsFixed(1).replaceAll('.', ','),
      if (sold > 0) _soldLabel(sold),
    ].join(' · ');

    return ContentDirection(child: SizedBox(
      width: width,
      child: InkWell(
        onTapDown: (_) => prefetchProduct(context, p.id.toString()),
        onTap: () => context.push('/produit/${p.id}'),
        borderRadius: BorderRadius.circular(_radius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Photo carrée arrondie
            ClipRRect(
              borderRadius: BorderRadius.circular(_radius),
              child: Container(
                width: width,
                height: width,
                color: _imgBg,
                child: (p.primaryImage ?? '').isNotEmpty
                    ? CachedNetworkImage(cacheManager: AppImageCache.instance, 
                        imageUrl: p.primaryImage!,
                        fit: BoxFit.cover,
                        memCacheWidth: math.min(800, (width * dpr).round()),
                        fadeInDuration: const Duration(milliseconds: 150),
                        placeholder: (_, __) => const SizedBox.shrink(),
                        errorWidget: (_, __, ___) => const Center(
                          child: Icon(Icons.image_not_supported_outlined, color: Color(0xFF9AA3AE)),
                        ),
                      )
                    : const Center(
                        child: Icon(Icons.image_not_supported_outlined, color: Color(0xFF9AA3AE)),
                      ),
              ),
            ),
            const SizedBox(height: 8),

            // Nom (2 lignes max)
            Text(
              p.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.body(size: small ? 12 : 14, color: _ink).copyWith(height: 1.3),
            ),
            const SizedBox(height: 4),

            // Prix — jamais « 0,00 » quand le prix est réservé aux comptes vérifiés
            if (p.priceLocked)
              // RESELLER_PRICE_V1 : même rendu que la carte produit (cadenas + orange, sans fond)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.lock_outline_rounded, size: small ? 13 : 15, color: const Color(0xFFFF7F02)),
                const SizedBox(width: 4),
                Flexible(
                  child: Text('Prix réservé aux revendeurs',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: small ? 11.5 : 13, weight: FontWeight.w600, color: const Color(0xFFFF7F02)).copyWith(height: 1.2)),
                ),
              ])
            else
              Text.rich(
                TextSpan(
                  text: mn == mx ? formatTnd(mn) : '${formatTnd(mn)} – ${formatTnd(mx)}',
                  style: AppTheme.body(size: small ? (mn == mx ? 15 : 12.5) : (mn == mx ? 19 : 16), weight: FontWeight.w700, color: _ink)
                      .copyWith(height: 1.2, letterSpacing: -0.2),
                  children: [
                    TextSpan(
                      text: ' TND',
                      style: AppTheme.body(size: small ? 10 : 12, weight: FontWeight.w500, color: _muted),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),

            // Note · ventes
            if (meta.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  if (rating != null && rating > 0) ...[
                    const Icon(Icons.star_rounded, size: 16, color: _star),
                    const SizedBox(width: 3),
                  ] else if (sold > 0) ...[
                    const Icon(Icons.local_fire_department_rounded, size: 15, color: _flame),
                    const SizedBox(width: 3),
                  ],
                  Flexible(
                    child: Text(meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: small ? 11 : 13, color: _muted)),
                  ),
                ],
              ),
            ],

            // Minimum de commande
            if (!p.priceLocked && moq > 1) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.inventory_2_outlined, size: 15, color: _moqBlue),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text('Min. $moq ${_unitLabel(p.unit, moq)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: small ? 11 : 13, color: _moqBlue)),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    ));
  }
}
