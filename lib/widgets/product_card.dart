import 'package:groshop/core/gs_icons.dart';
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
import '../data/tracking/ads_tracker.dart';
import '../state/auth_provider.dart';
import '../state/cart_provider.dart';
import '../state/favorites_provider.dart';
import '../features/auth/ask_login.dart';

const _orange = Color(0xFFFF7A2B); // médailles (orange du logo)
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
const _dealRed = Color(0xFFF0401E); // remise par quantité (accueil)

/// Espacement vertical entre les lignes d'infos (avant : 3).
const _gap = 2.0;

/// Hauteur de ligne des textes d'infos (resserre l'interligne).
const _lh = 1.2;

String _price(double n) => n.toStringAsFixed(2).replaceAll('.', ',');
String _count(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

/// Où la carte est affichée : l'accueil met le prix en avant, la recherche a
/// son bouton panier sur la photo (mêmes cartes que le site mobile).
enum CardStyle { normal, home, search }

/// « 10 pièce » → « 10 pièces » (« pcs » reste tel quel).
String unitPlural(String unit, int qty) {
  const words = {'pièce', 'unité', 'boîte', 'carton', 'paquet', 'lot', 'sachet', 'bouteille', 'palette', 'paire'};
  final u = unit.trim();
  if (qty <= 1) return u;
  if (u.toLowerCase() == 'rouleau') return '${u}x';
  return words.contains(u.toLowerCase()) ? '${u}s' : u;
}

class ProductCard extends StatelessWidget {
  /// Dernière carte touchée : la fiche affiche tout de suite sa photo, son nom et son prix.
  static Product? tapped;

  final Product product;
  final CardStyle style;

  /// Bouton « Commander » sous la carte (page Catégories, recommandations).
  final bool orderButton;
  final bool showTrendingBadge;

  /// Affiche l'onglet « Nos Promos » sous l'image (produits en promo).
  /// Réservé aux cartes de la page Catégories.
  final bool promoTab;

  /// Largeur connue (rangée horizontale) : la carte prend la hauteur de la plus haute
  /// et son bouton « Commander » se cale en bas, au même niveau que les autres.
  final double? rowWidth;

  const ProductCard({
    super.key,
    required this.product,
    this.showTrendingBadge = false,
    this.promoTab = false,
    this.style = CardStyle.normal,
    this.orderButton = false,
    this.rowWidth,
  });

  @override
  Widget build(BuildContext context) => product.sponsored
      ? SponsoredWrap(campaignId: product.campaignId!, child: _card(context))
      : _card(context);

  Widget _card(BuildContext context) {
    final p = product;
    final home = style == CardStyle.home;
    final search = style == CardStyle.search;
    final (mn, mx) = p.priceRange;
    final showTab = promoTab && p.isPromo;
    // CARD_V36 (comme le site) : une seule étiquette sur la photo — Choix+, sinon la réduction.
    // L'onglet « DÉTAIL » garde sa place.
    final hasDiscount = p.discount != null && p.discount! > 0;
    final canTag = !search && !p.isRetail && !p.sponsored;
    final choiceOnPhoto = canTag && p.badgeChoice;
    final discountOnPhoto = canTag && !home && !p.badgeChoice && hasDiscount;

    return ContentDirection(child: GestureDetector(
      onTapDown: (_) => prefetchProduct(context, p.id.toString()),
      onTap: () {
        tapped = p;
        if (p.sponsored) ProviderScope.containerOf(context, listen: false).read(adsTrackerProvider).click(p.campaignId!);
        context.push(p.inMedical ? '/medical/produit/${p.id}' : '/produit/${p.id}');
      },
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: rowWidth == null ? MainAxisSize.min : MainAxisSize.max,
        children: [
          // ── Image (+ onglet promo en extension sous l'image) ──
          // La largeur est lue À L'INTÉRIEUR du carré de la photo (taille fixe) : quand une photo
          // arrive, seule sa case est recalculée, plus toute la liste (défilement fluide).
          Column(mainAxisSize: MainAxisSize.min, children: [
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: showTab
                      ? const BorderRadius.vertical(top: Radius.circular(12))
                      : BorderRadius.circular(search ? 8 : 12),
                  child: Stack(fit: StackFit.expand, children: [
                    // PERF_V117 : photo directe (rupture : la photo reste normale, seule l'étiquette « Rupture » le signale)
                    Container(
                          color: const Color(0xFFF7F8FA),
                          child: (p.primaryImage != null && p.primaryImage!.isNotEmpty)
                              ? (rowWidth != null
                                  ? _photo(context, p, rowWidth!)
                                  : LayoutBuilder(builder: (ctx, c) => _photo(ctx, p, c.maxWidth)))
                              : const _NoPhoto(),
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
                    if (search && p.isNew && !p.isRetail && !p.sponsored)
                      Positioned(top: 6, left: 6, child: _tag('Nouveau', _tagShipping, 10.5)),
                    if (search)
                      Positioned(right: 0, bottom: 0, child: QuickCartButton(product: p))
                    else
                      PositionedDirectional(end: 0, bottom: 0, child: FavoriteHeart(productId: p.id.toString(), image: p.primaryImage)),
                  ]),
                ),
              ),
              // Onglet « Nos Promos » : remonte de 3px pour se coller à l'image.
              if (showTab)
                LayoutBuilder(builder: (_, c) {
                  final tabH = (c.maxWidth * 0.10).clamp(15.0, 20.0); // ~1/10 de la hauteur d'image
                  return Transform.translate(offset: const Offset(0, -3), child: _promoTab(tabH, tabH * 0.32));
                }),
          ]),
          SizedBox(height: showTab ? 2 : 5),

          // ── Nom (2 lignes) : étiquettes pleines DEVANT le nom, comme le web ──
          Text.rich(
            TextSpan(children: [
              ..._titleBadges(p, showTab, choiceOnPhoto: choiceOnPhoto, discountOnPhoto: discountOnPhoto),
              TextSpan(text: p.name),
            ]),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.body(size: home ? 14 : 12.5, weight: FontWeight.w400, color: _ink).copyWith(height: home ? 1.25 : 1.2),
          ),
          const SizedBox(height: _gap),

          // ── Prix (16,00 TND) ──
          if (p.priceLocked)
            // Prix réservé aux comptes vérifiés : le backend renvoie 0 → ne pas l'afficher.
            // RESELLER_PRICE_V1 : « Prix réservé aux revendeurs » (cadenas + orange de la carte, sans fond)
            Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(GsIcons.lock, size: 14, color: _orange),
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
              text: '${_price(mn)}${p.isPriceRange ? (home || search ? ' – ${_price(mx)}' : '–${_price(mx)}') : ''} ',
              style: AppTheme.body(
                      size: home || search ? (p.isPriceRange ? 17 : 20) : (p.isPriceRange ? 15.5 : 19),
                      weight: FontWeight.w700, color: _ink)
                  .copyWith(height: 1.1, letterSpacing: home || search ? 0 : (p.isPriceRange ? -0.3 : -0.38)),
              children: [TextSpan(text: 'TND', style: AppTheme.body(size: 10.5, weight: FontWeight.w600, color: _ink))],
            )),
            if (home && hasDiscount)
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: '${_price(p.oldPrice!)} TND',
                    style: AppTheme.body(size: 13, color: _mute).copyWith(decoration: TextDecoration.lineThrough, height: _lh)),
                TextSpan(
                    text: ' -${p.discount}%',
                    style: AppTheme.body(size: 13, weight: FontWeight.w700, color: _dealRed).copyWith(height: _lh)),
              ]))
            else if (!home) ...[
              if (p.oldPrice != null && p.oldPrice! > mn)
                Text('${_price(p.oldPrice!)} TND',
                    style: AppTheme.body(size: 11, color: _faint).copyWith(decoration: TextDecoration.lineThrough, height: _lh)),
              if (hasDiscount && !discountOnPhoto) _tag('−${p.discount} %', _tagPromo, 10),
            ],
          ]),

          // ── Remise par quantité (accueil) / prix dégressif (recherche) ──
          if (home && !p.priceLocked && p.bulkDeal != null)
            Padding(
              padding: const EdgeInsets.only(top: _gap),
              child: Text('-${p.bulkDeal!.pct}% dès ${p.bulkDeal!.qty} pcs',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 13, weight: FontWeight.w700, color: _dealRed).copyWith(height: _lh)),
            ),
          if (search && !p.priceLocked && p.degressiveFrom != null)
            Padding(
              padding: const EdgeInsets.only(top: _gap),
              child: Text('Dégressif dès ${p.degressiveFrom} pcs',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 12, weight: FontWeight.w600, color: _tagTop).copyWith(height: _lh)),
            ),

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
                  if (home)
                    Text(p.isRetail ? 'Vente au détail' : 'Min. ${p.moq} ${unitPlural(p.unit, p.moq!)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 13, color: _ink).copyWith(height: _lh))
                  else
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: search ? 7 : 8, vertical: search ? 2 : 3),
                      decoration: BoxDecoration(
                          color: const Color(0xFFF2F3F6), borderRadius: BorderRadius.circular(search ? 6 : 999)),
                      child: Text(
                          p.isRetail
                              ? 'Vente au détail'
                              : search ? 'Min. ${p.moq} pcs' : 'Min. ${p.moq} ${unitPlural(p.unit, p.moq!)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 11.5, weight: search ? FontWeight.w600 : FontWeight.w500, color: _ink)
                              .copyWith(height: _lh)),
                    ),
                  if (p.soldCount != null && p.soldCount! > 0)
                    Text('${_count(p.soldCount!)} vendus',
                        maxLines: 1, style: AppTheme.body(size: 11.5, color: _mute).copyWith(height: _lh)),
                ],
              ),
            )
          else if ((p.soldCount ?? 0) > 0)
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
                      style: AppTheme.body(size: home ? 13 : 11.5, color: _mute).copyWith(height: _lh))),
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
                        child: Icon(GsIcons.gem, size: 9, color: _orange),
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
          if (search)
            Padding(
              padding: const EdgeInsets.only(top: _gap),
              child: Text('Livré par le fournisseur',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 11, color: _mute).copyWith(height: _lh)),
            ),
          if (orderButton && rowWidth != null) const Spacer(),
          if (orderButton) Padding(padding: const EdgeInsets.only(top: 6), child: OrderPill(product: p)),
        ],
      ),
    ));
  }

  Widget _photo(BuildContext context, Product p, double w) => CachedNetworkImage(
        cacheManager: AppImageCache.instance,
        imageUrl: p.primaryImage!,
        memCacheWidth: w.isFinite ? (w * MediaQuery.devicePixelRatioOf(context)).round().clamp(200, 900).toInt() : null,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        fit: BoxFit.cover,
        placeholder: (_, __) => const ColoredBox(color: Color(0xFFF7F8FA)),
        errorWidget: (_, __, ___) => const _NoPhoto(),
      );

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

/// Photo absente ou introuvable : une petite icône grise, comme le site.
class _NoPhoto extends StatelessWidget {
  const _NoPhoto();
  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: Color(0xFFF7F8FA),
        child: Center(child: Icon(GsIcons.image, size: 30, color: Color(0xFFC0C6CC))),
      );
}

/// Ajout au panier en un geste, partagé par le bouton de la photo et « Commander ».
mixin _QuickAdd<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool busy = false, done = false;

  Future<void> quickAdd(Product p) async {
    if (busy) return;
    if (p.priceLocked) {
      context.push('/produit/${p.id}');
      return;
    }
    setState(() => busy = true);
    var ok = false;
    try {
      ok = await ref.read(cartProvider.notifier).add(p.id, p.moq ?? 1);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      busy = false;
      done = ok;
    });
    if (ok) {
      Future.delayed(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => done = false);
      });
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Impossible d'ajouter au panier.")));
    }
  }
}

/// Bouton panier orange posé sur la photo (recherche) ; passe au ✓ vert une fois ajouté.
class QuickCartButton extends ConsumerStatefulWidget {
  final Product product;
  const QuickCartButton({super.key, required this.product});
  @override
  ConsumerState<QuickCartButton> createState() => _QuickCartButtonState();
}

class _QuickCartButtonState extends ConsumerState<QuickCartButton> with _QuickAdd {
  @override
  Widget build(BuildContext context) {
    if (ref.watch(authProvider).valueOrNull?.isSupplier ?? false) return const SizedBox.shrink();
    return Semantics(
      button: true,
      label: tr('Ajouter au panier'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => quickAdd(widget.product),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: done
                    ? const [Color(0xFF00A85A), Color(0xFF00A85A), Color(0xFF00A85A)]
                    : const [Color(0xFFFFA938), Color(0xFFFF8A00), Color(0xFFFF7A00)],
                stops: const [0, .6, 1],
              ),
              boxShadow: [
                BoxShadow(
                    color: done ? const Color(0x5900A85A) : const Color(0x61FF7A00),
                    blurRadius: 12, offset: const Offset(0, 4)),
              ],
            ),
            child: Opacity(
              opacity: busy ? .6 : 1,
              child: done
                  ? const Icon(GsIcons.check, size: 21, color: Colors.white)
                  : const CustomPaint(size: Size(24, 24), painter: _CartPlusPainter()),
            ),
          ),
        ),
      ),
    );
  }
}

/// Panier avec un « + » (même dessin que le site).
class _CartPlusPainter extends CustomPainter {
  const _CartPlusPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
        Path()
          ..moveTo(2.2, 3.6)
          ..lineTo(4.1, 3.6)
          ..quadraticBezierTo(4.95, 3.6, 5.1, 4.4)
          ..lineTo(7.1, 14.5)
          ..quadraticBezierTo(7.5, 16, 8.9, 16)
          ..lineTo(17.4, 16)
          ..quadraticBezierTo(18.8, 16, 19.2, 14.7)
          ..lineTo(20.6, 10.5),
        line);
    final dot = Paint()..color = Colors.white;
    canvas.drawCircle(const Offset(9.4, 20), 1.45, dot);
    canvas.drawCircle(const Offset(17, 20), 1.45, dot);
    line.strokeWidth = 2.3;
    canvas.drawLine(const Offset(14.2, 3.4), const Offset(14.2, 10.4), line);
    canvas.drawLine(const Offset(10.7, 6.9), const Offset(17.7, 6.9), line);
  }

  @override
  bool shouldRepaint(covariant _CartPlusPainter old) => false;
}

/// Bouton « Commander » sous la carte (page Catégories, recommandations), comme le site.
class OrderPill extends ConsumerStatefulWidget {
  final Product product;
  const OrderPill({super.key, required this.product});
  @override
  ConsumerState<OrderPill> createState() => _OrderPillState();
}

class _OrderPillState extends ConsumerState<OrderPill> with _QuickAdd {
  static const _o = Color(0xFFFF7A2B);
  static const _g = Color(0xFF0F9D58);
  @override
  Widget build(BuildContext context) {
    if (ref.watch(authProvider).valueOrNull?.isSupplier ?? false) return const SizedBox.shrink();
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => quickAdd(widget.product),
        child: Container(
          height: 32,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: done ? _g : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: done ? _g : _o, width: 1.5),
          ),
          child: Text(busy ? 'Ajout…' : done ? '✓ Ajouté' : 'Commander',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.body(size: 12, weight: FontWeight.w600, color: done ? Colors.white : _o).copyWith(height: 1.2)),
        ),
      ),
    );
  }
}

/// FAV_HEART_V36 : cœur des favoris en bas de la photo (comme le site).
/// Visiteur → il se connecte sur place, puis le favori est ajouté. Caché pour les comptes fournisseurs.
class FavoriteHeart extends ConsumerWidget {
  const FavoriteHeart({super.key, required this.productId, this.image});

  final String productId;
  final String? image;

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
        onTap: () async {
          if (!logged) {
            final box = ProviderScope.containerOf(context, listen: false);
            final messenger = ScaffoldMessenger.maybeOf(context);
            if (!await askLogin(context, reason: 'fav', image: image)) return;
            final ok = await box.read(favoritesProvider.notifier).addAfterLogin(productId);
            saySaved(messenger, ok ? 'Ajouté à vos favoris' : 'Une erreur est survenue. Réessayez.');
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
              child: Icon(on ? Icons.favorite_rounded : GsIcons.heart,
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