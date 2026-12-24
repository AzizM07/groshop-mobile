import 'package:groshop/core/prefetch.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/content_direction.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../data/models/product.dart';
import '../state/auth_provider.dart';
import '../state/favorites_provider.dart';

const _orange = Color(0xFFFF7F02); // médailles (orange du logo)
const _ink = Color(0xFF0F1419);
const _mute = Color(0xFF6B7785);
const _faint = Color(0xFF9AA3AE);
const _sealBlue = Color(0xFF2C6BFF);

// Couleurs des étiquettes (mêmes valeurs que ProductBadges.jsx du web)
const _tagPromo = Color(0xFFFF0F5B);
const _tagTrend = Color(0xFFFF6A00);
const _tagChoice = Color(0xFF2C6BFF);
const _tagShipping = Color(0xFF00A85A);
const _tagTop = Color(0xFFFF8A00);
const _tagOut = Color(0xFF8A94A0);
const _tagRetail = Color(0xFF6D3EF5); // RETAIL_V129 : « Détail » (violet)
const _tagPhotoDiscount = Color(0xFFE5322D); // CARD_V36 : réduction posée sur la photo
const _heartOn = Color(0xFFE5322D);

/// RETAIL_V129 : onglet « DÉTAIL » collé en haut à gauche de la photo.
class _RetailTab extends StatelessWidget {
  const _RetailTab();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
        decoration: const BoxDecoration(
          color: _tagRetail,
          borderRadius: BorderRadius.only(bottomRight: Radius.circular(10)),
        ),
        child: Text('DÉTAIL',
            maxLines: 1,
            style: AppTheme.body(size: 10, weight: FontWeight.w800, color: Colors.white)
                .copyWith(letterSpacing: 0.3, height: 1.2)),
      );
}
/// Nombre maximum d'étiquettes devant le nom.
const _maxTitleBadges = 2;
const _star = Color(0xFFFFCE00);
const _starOff = Color(0xFFE3E6EA);

/// Espacement vertical entre les lignes d'infos (avant : 3).
const _gap = 2.0;

/// Hauteur de ligne des textes d'infos (resserre l'interligne).
const _lh = 1.2;

String _price(double n) => n.toStringAsFixed(2).replaceAll('.', ',');
String _count(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

class ProductCard extends StatelessWidget {
  final Product product;
  final bool showTrendingBadge;

  /// Affiche l'onglet « Nos Promos » sous l'image (produits en promo).
  /// Réservé aux cartes de la page Catégories.
  final bool promoTab;

  const ProductCard({
    super.key,
    required this.product,
    this.showTrendingBadge = false,
    this.promoTab = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = product;
    final (mn, mx) = p.priceRange;
    final showTab = promoTab && p.isPromo;
    // CARD_V36 (comme le site) : une seule étiquette sur la photo — Choix+, sinon la réduction.
    // L'onglet « DÉTAIL » garde sa place.
    final hasDiscount = p.discount != null && p.discount! > 0;
    final choiceOnPhoto = !p.isRetail && p.badgeChoice;
    final discountOnPhoto = !p.isRetail && !p.badgeChoice && hasDiscount;

    return ContentDirection(child: GestureDetector(
      onTapDown: (_) => prefetchProduct(context, p.id.toString()),
      onTap: () => context.push('/produit/${p.id}'),
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Image (+ onglet promo en extension sous l'image) ──
          LayoutBuilder(builder: (ctx, c) {
            final w = c.maxWidth;
            final tabH = (w * 0.10).clamp(15.0, 20.0); // ~1/10 de la hauteur d'image
            final dip = tabH * 0.32;                   // profondeur du creux concave
            return Column(mainAxisSize: MainAxisSize.min, children: [
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: showTab
                      ? const BorderRadius.vertical(top: Radius.circular(12))
                      : BorderRadius.circular(12),
                  child: Stack(fit: StackFit.expand, children: [
                    // PERF_V117 : photo directe (rupture : la photo reste normale, seule l'étiquette « Rupture » le signale)
                    Container(
                          color: const Color(0xFFF7F8FA),
                          child: (p.primaryImage != null && p.primaryImage!.isNotEmpty)
                              ? CachedNetworkImage(cacheManager: AppImageCache.instance, 
                                  imageUrl: p.primaryImage!,
                                  memCacheWidth: w.isFinite ? (w * MediaQuery.devicePixelRatioOf(ctx)).round().clamp(200, 900).toInt() : null,
                                  fadeInDuration: Duration.zero,
                                  fadeOutDuration: Duration.zero,
                                  fit: BoxFit.cover,
                                  placeholder: (_, __) => const ColoredBox(color: Color(0xFFF7F8FA)),
                                  errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF7F8FA)),
                                )
                              : const ColoredBox(color: Color(0xFFF7F8FA)),
                    ),
                    if (p.isRetail) const Positioned(top: 0, left: 0, child: _RetailTab()),
                    if (choiceOnPhoto || discountOnPhoto)
                      PositionedDirectional(
                        top: 7,
                        start: 7,
                        child: choiceOnPhoto
                            ? _tag('Choix', _tagChoice, 12.5, plus: true)
                            : _tag('−${p.discount} %', _tagPhotoDiscount, 12.5),
                      ),
                    PositionedDirectional(end: 0, bottom: 0, child: FavoriteHeart(productId: p.id.toString())),
                  ]),
                ),
              ),
              // Onglet « Nos Promos » : remonte de 3px pour se coller à l'image.
              if (showTab)
                Transform.translate(offset: const Offset(0, -3), child: _promoTab(tabH, dip)),
            ]);
          }),
          SizedBox(height: showTab ? 2 : 5),

          // ── Nom (2 lignes) : étiquettes pleines DEVANT le nom, comme le web ──
          Text.rich(
            TextSpan(children: [
              ..._titleBadges(p, showTab, choiceOnPhoto: choiceOnPhoto, discountOnPhoto: discountOnPhoto),
              TextSpan(text: p.name),
            ]),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.body(size: 12.5, weight: FontWeight.w400, color: _ink).copyWith(height: 1.2),
          ),
          const SizedBox(height: _gap),

          // ── Prix (16,00 TND) ──
          if (p.priceLocked)
            // Prix réservé aux comptes vérifiés : le backend renvoie 0 → ne pas l'afficher.
            // RESELLER_PRICE_V1 : « Prix réservé aux revendeurs » (cadenas + orange de la carte, sans fond)
            Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.lock_outline_rounded, size: 14, color: _orange),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text('Prix réservé aux revendeurs',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 12, weight: FontWeight.w600, color: _orange).copyWith(height: 1.2)),
              ),
            ])
          else
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 5, children: [
            Text.rich(TextSpan(
              // CARD_V36 : prix plus grand (19, ou 15,5 pour une fourchette), comme le site
              text: '${_price(mn)}${p.isPriceRange ? '–${_price(mx)}' : ''} ',
              style: AppTheme.body(size: p.isPriceRange ? 15.5 : 19, weight: FontWeight.w700, color: _ink)
                  .copyWith(height: 1.1, letterSpacing: p.isPriceRange ? -0.3 : -0.38),
              children: [TextSpan(text: 'TND', style: AppTheme.body(size: 10.5, weight: FontWeight.w600, color: _ink))],
            )),
            if (p.oldPrice != null && p.oldPrice! > mn)
              Text('${_price(p.oldPrice!)} TND',
                  style: AppTheme.body(size: 11, color: _faint).copyWith(decoration: TextDecoration.lineThrough, height: _lh)),
            if (hasDiscount && !discountOnPhoto) _tag('−${p.discount} %', _tagPromo, 10),
          ]),

          // ── Étoiles + note + (avis) ──
          if (p.ratingAvg != null && (p.reviewCount ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.only(top: _gap),
              child: Row(children: [
                ...List.generate(5, (i) => Icon(Icons.star, size: 12,
                    color: i < p.ratingAvg!.round() ? _star : _starOff)),
                const SizedBox(width: 4),
                Text(p.ratingAvg!.toStringAsFixed(1),
                    style: AppTheme.body(size: 11, weight: FontWeight.w600, color: _ink).copyWith(height: _lh)),
                if (p.reviewCount != null && p.reviewCount! > 0)
                  Flexible(
                    child: Text(' · ${_count(p.reviewCount!)} avis', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 10.5, color: _mute).copyWith(height: _lh)),
                  ),
              ]),
            ),

          // ── MOQ + vendus : pastille « Min. N » (CARD_V36, comme le site) ──
          if (p.moq != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 3,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: const Color(0xFFF2F3F6), borderRadius: BorderRadius.circular(999)),
                    child: Text(p.isRetail ? 'Vente au détail' : 'Min. ${p.moq} ${p.unit}',
                        maxLines: 1,
                        style: AppTheme.body(size: 11.5, weight: FontWeight.w500, color: _ink).copyWith(height: _lh)),
                  ),
                  if (p.soldCount != null && p.soldCount! > 0)
                    Text('${_count(p.soldCount!)} vendus',
                        maxLines: 1, style: AppTheme.body(size: 11.5, color: _mute).copyWith(height: _lh)),
                ],
              ),
            )
          else if (p.soldCount != null)
            Padding(padding: const EdgeInsets.only(top: _gap),
                child: Text('${_count(p.soldCount!)} vendus',
                    style: AppTheme.body(size: 11.5, color: _mute).copyWith(height: _lh))),

          // ── Fournisseur + sceau bleu ✓ + médailles ◆ + années (comme le web) ──
          if (p.supplierName != null || p.supplierVerified || p.supplierMedals > 0 || (p.yearsActive ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.only(top: _gap),
              child: Row(children: [
                if (p.supplierName != null)
                  Flexible(child: Text(p.supplierName!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 11.5, color: _mute).copyWith(height: _lh))),
                if (p.supplierVerified)
                  const Padding(
                    padding: EdgeInsetsDirectional.only(start: 4),
                    child: Icon(Icons.verified, size: 12, color: _sealBlue),
                  ),
                if (p.supplierMedals > 0)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(p.supplierMedals.clamp(0, 5), (_) => const Padding(
                        padding: EdgeInsetsDirectional.only(end: 1),
                        child: Icon(Icons.diamond, size: 9, color: _orange),
                      )),
                    ),
                  ),
                if ((p.yearsActive ?? 0) > 0)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: Text('${p.yearsActive} ${p.yearsActive! > 1 ? 'ans' : 'an'}',
                        style: AppTheme.body(size: 11, color: _mute).copyWith(height: _lh)),
                  ),
              ]),
            ),
        ],
      ),
    ));
  }

  // Onglet « Nos Promos » : petite extension sous l'image, bord haut concave.
  Widget _promoTab(double h, double dip) => ClipPath(
        clipper: _PromoTabClipper(dip),
        child: Container(
          height: h,
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xFFFF3D7F), Color(0xFFFF2E4D)],
            ),
          ),
          alignment: const Alignment(0, 0.4),
          child: Text('Nos Promos', style: AppTheme.body(size: 10, weight: FontWeight.w600, color: Colors.white)),
        ),
      );

  /// Étiquette pleine (texte blanc gras, coins à peine arrondis) ; `size` = taille du texte.
  Widget _tag(String t, Color bg, double size, {bool plus = false}) => Container(
        padding: EdgeInsets.symmetric(horizontal: size * 0.38 * 1.25),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * 0.22 * 1.25)),
        child: Text.rich(
          TextSpan(
            text: t,
            style: AppTheme.body(size: size, weight: FontWeight.w700, color: Colors.white).copyWith(height: 1.3),
            children: [
              if (plus) TextSpan(text: '+', style: TextStyle(color: const Color(0xFFFFE45C), fontSize: size)),
            ],
          ),
        ),
      );

  /// Étiquettes devant le nom : 2 au maximum, dans l'ordre de priorité du web
  /// (Rupture › Promo › Top ventes › Choix+ › Livraison offerte › Tendance).
  List<InlineSpan> _titleBadges(Product p, bool showTab, {bool choiceOnPhoto = false, bool discountOnPhoto = false}) {
    final list = <Widget>[
      // RUPTURE_LABEL_OFF : plus d'étiquette « Rupture » sur les cartes
      if (p.badgeFlash && !showTab && !discountOnPhoto) _tag('Promo', _tagPromo, 10),
      if (p.isTopSeller) _tag('Top ventes', _tagTop, 10),
      if (p.badgeChoice && !choiceOnPhoto) _tag('Choix', _tagChoice, 10, plus: true),
      if (p.isFreeShipping) _tag('Livraison offerte', _tagShipping, 10),
      if (showTrendingBadge) _tag('Tendance', _tagTrend, 10),
    ];
    return [
      for (final w in list.take(_maxTitleBadges)) ...[
        WidgetSpan(alignment: PlaceholderAlignment.middle, child: w),
        const TextSpan(text: ' '),
      ],
    ];
  }
}

/// FAV_HEART_V36 : cœur des favoris en bas de la photo (comme le site).
/// Visiteur → page de connexion. Caché pour les comptes fournisseurs.
class FavoriteHeart extends ConsumerWidget {
  const FavoriteHeart({super.key, required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider).valueOrNull;
    if (auth?.isSupplier ?? false) return const SizedBox.shrink();
    final logged = auth?.user != null;
    final on = logged && ref.watch(favoritesProvider).contains(productId);
    return Semantics(
      button: true,
      toggled: on,
      label: tr('Favori'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!logged) {
            context.push('/login');
            return;
          }
          ref.read(favoritesProvider.notifier).toggle(productId);
        },
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x290F1419), blurRadius: 6, offset: Offset(0, 1))],
              ),
              child: Icon(on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  size: 17, color: on ? _heartOn : _ink),
            ),
          ),
        ),
      ),
    );
  }
}

// Découpe : bord haut concave (creux au centre) + coins bas arrondis.
class _PromoTabClipper extends CustomClipper<Path> {
  final double dip;
  const _PromoTabClipper(this.dip);

  @override
  Path getClip(Size s) {
    const r = 3.0;
    return Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(s.width / 2, dip, s.width, 0)
      ..lineTo(s.width, s.height - r)
      ..quadraticBezierTo(s.width, s.height, s.width - r, s.height)
      ..lineTo(r, s.height)
      ..quadraticBezierTo(0, s.height, 0, s.height - r)
      ..close();
  }

  @override
  bool shouldReclip(covariant _PromoTabClipper old) => old.dip != dip;
}