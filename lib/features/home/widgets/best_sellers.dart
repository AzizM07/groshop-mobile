import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme.dart';
import '../../../data/api/products_api.dart';
import '../../../data/models/product.dart';

// ═══════════════ Réglages rapides ═══════════════

/// Nombre de produits dans la ligne horizontale.
const _maxItems = 12;

/// Combien de cartes tiennent sur la largeur de l'écran (2.2 = deux cartes
/// entières + le début de la 3e, pour montrer qu'on peut faire défiler).
const _cardsPerScreen = 2.2;

const _gap = 12.0;
const _sidePad = 16.0;
const _radius = 16.0;

const _ink = Color(0xFF0F1419);
const _muted = Color(0xFF6B7280);
const _star = Color(0xFFF5A623);
const _moqBlue = Color(0xFF2563EB);
const _imgBg = Color(0xFFF5F5F5);
const _flame = Color(0xFFFF7A00);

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
    final cardW = ((screenW - _sidePad - _gap * 2) / _cardsPerScreen).clamp(140.0, 220.0).toDouble();
    // Hauteur de la ligne = photo + textes (suit la taille de police du téléphone).
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4).toDouble();
    final rowH = cardW + 126 * textScale;

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Titre ──
          InkWell(
            onTap: () => context.push('/tendances'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(_sidePad, 2, 8, 2),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _sidePad),
            child: Text('Les plus commandés en ce moment',
                style: AppTheme.body(size: 13.5, color: _muted)),
          ),
          const SizedBox(height: 12),

          // ── Cartes ──
          SizedBox(
            height: rowH,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: _sidePad),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(width: _gap),
              itemBuilder: (_, i) => BestSellerCard(product: list[i], width: cardW),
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

    final meta = <String>[
      if (rating != null && rating > 0) rating.toStringAsFixed(1).replaceAll('.', ','),
      if (sold > 0) _soldLabel(sold),
    ].join(' · ');

    return SizedBox(
      width: width,
      child: InkWell(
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
                    ? CachedNetworkImage(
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
              style: AppTheme.body(size: 14, color: _ink).copyWith(height: 1.35),
            ),
            const SizedBox(height: 4),

            // Prix — jamais « 0,00 » quand le prix est réservé aux comptes vérifiés
            if (p.priceLocked)
              Text('Prix réservé',
                  maxLines: 1,
                  style: AppTheme.body(size: 15, weight: FontWeight.w700, color: const Color(0xFF00A3C4)))
            else
              Text.rich(
                TextSpan(
                  text: mn == mx ? formatTnd(mn) : '${formatTnd(mn)} – ${formatTnd(mx)}',
                  style: AppTheme.body(size: mn == mx ? 19 : 16, weight: FontWeight.w700, color: _ink)
                      .copyWith(height: 1.2, letterSpacing: -0.2),
                  children: [
                    TextSpan(
                      text: ' TND',
                      style: AppTheme.body(size: 12, weight: FontWeight.w500, color: _muted),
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
                        style: AppTheme.body(size: 13, color: _muted)),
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
                        style: AppTheme.body(size: 13, color: _moqBlue)),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
