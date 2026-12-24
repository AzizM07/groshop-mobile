import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/content_direction.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../core/resellers.dart'; // PRODUCTPAGE_APP_V29
import '../../core/theme.dart';
import '../../data/api/business_api.dart';
import '../../data/api/analytics_api.dart';
import '../../data/api/products_api.dart';
import '../../data/api/supplier_api.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';
import '../../state/favorites_provider.dart'; // FAV_HEART_V36
import '../../data/models/product.dart';
import '../../data/models/product_detail.dart';
import '../../widgets/page_tracker.dart';
import '../../widgets/product_card.dart';
import '../../widgets/snow_cap.dart'; // SNOW_CAP_V1
import '../../widgets/native_ad_tile.dart'; // ⚠️ adapte le chemin si NativeAdTile est ailleurs
import '../messages/draft_chat_screen.dart';
import '../safety/safety_ui.dart';
import 'widgets/customization_sheet.dart';
import 'widgets/questions_section.dart';

// ── Palette lumineuse (orange GROSHOP + accents vifs) ──
const _orange = Color(0xFFFF7F02);
const _orangeTint = Color(0xFFFFF6EE);
const _ink = Color(0xFF17171A);
const _sub = Color(0xFF3A3A40);
const _mute = Color(0xFF5C5C62);
const _faint = Color(0xFF8A8A90);
const _line = Color(0xFFEFEFEC);
const _border = Color(0xFFDEDEDA);
const _chipBg = Color(0xFFF5F6F8);
const _green = Color(0xFF12B84F);
const _star = Color(0xFFFFB800);
const _pageBg = Color(0xFFF2F2EF);
/// Violet réservé à la personnalisation (comme le web).
const _purple = Color(0xFF6D3EF5);
const _purpleTint = Color(0xFFF3EEFF);
/// Espace gris entre deux sections blanches (bord à bord).
const _gap = 8.0;
/// Violet « Choix GROSHOP » et bleu du sceau vérifié (comme le web).
const _violet = Color(0xFF7C5CFF);
const _sealBlue = Color(0xFF1EA7FD);
/// Orange du site (fiche V29) et orange vif des valeurs chiffrées.
const _orangeWeb = Color(0xFFFF7A2B);
const _valueOrange = Color(0xFFFF5E00);

/// Rangées horizontales : largeur d'une carte produit.
const _cardW = 150.0;
/// Native ad insérée après chaque groupe de N produits dans les rangées.
const _adEvery = 15;
/// Ratio largeur / hauteur de la cellule pub (≈ hauteur d'une ProductCard).
const _adAspect = 0.62;

String _fmt(num n) {
  final s = n.toStringAsFixed(2);
  final p = s.split('.');
  final b = StringBuffer();
  for (var i = 0; i < p[0].length; i++) {
    if (i > 0 && (p[0].length - i) % 3 == 0) b.write(' ');
    b.write(p[0][i]);
  }
  return '${b.toString()},${p[1]}';
}

class ProductScreen extends ConsumerStatefulWidget {
  final String id;
  const ProductScreen({super.key, required this.id});
  @override
  ConsumerState<ProductScreen> createState() => _ProductScreenState();
}


const _frDays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const _frMonths = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

/// « samedi 19 décembre » (même format que le web).
String _frDate(DateTime d) => '${_frDays[d.weekday - 1]} ${d.day} ${_frMonths[d.month - 1]}';

/// « 05/12/2026 »
String _dmy(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso);
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

/// « Actif il y a 3 h » (même texte que le web).
String? _lastActiveLabel(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso);
  if (d == null) return null;
  final mins = DateTime.now().difference(d).inMinutes.clamp(0, 1 << 30);
  if (mins < 5) return "Actif à l'instant";
  if (mins < 60) return 'Actif il y a $mins min';
  final h = (mins / 60).round();
  if (h < 24) return 'Actif il y a $h h';
  return 'Actif il y a ${(h / 24).round()} j';
}

class _ProductScreenState extends ConsumerState<ProductScreen> with LangReload<ProductScreen> {
  @override
  void onLangChanged() { ProductsApi.clearCache(); _load(); }

  ProductDetail? _p;
  List<Product> _reco = const [];
  List<Product> _similar = const [];
  List<Review> _reviews = const [];
  bool _loading = true;
  String? _error;

  // Bannière de la boutique (lue depuis le profil public du fournisseur)
  String? _supplierBanner;

  // Vidéo produit (champs video_url / video_poster_url du détail)
  String? _videoUrl;
  String? _videoPoster;

  int _qty = 1;
  final _page = PageController();
  int _imgIndex = 0; // index dans la galerie (vidéo comprise)
  String? _imgOverride;
  final Map<String, Variant> _selected = {};
  bool _wishlisted = false, _added = false, _busy = false;
  bool _contacting = false; // ouverture de la conversation en cours

  // Tracking des clics (la vue + le temps passé sont gérés par PageTracker)
  late final AnalyticsApi _analytics;

  // Sections dépliables
  bool _descOpen = false;
  bool _allReviews = false;
  String _revFilter = 'all'; // all · 5 · 4 · photo
  final GlobalKey _reviewsKey = GlobalKey();
  final GlobalKey _techKey = GlobalKey();
  final GlobalKey _qaKey = GlobalKey();

  // Défilement : bascule status bar claire/sombre au scroll.
  final ScrollController _scroll = ScrollController();
  bool _collapsed = false;
  double _collapseAt = 300;

  bool get _hasVideo => _videoUrl != null && _videoUrl!.isNotEmpty;

  // Personnalisation (mêmes règles que le web)
  bool get _canCustomize => _p!.allowCustomization && !_p!.priceLocked;
  bool get _isQuote => _canCustomize && _p!.customizationMode == 'quote';
  bool get _mustCustomize =>
      _canCustomize && (_isQuote || (_p!.customizationMode == 'fixed' && _p!.customizationRequired));
  /// Photos du produit + photos des variantes (sans doublon), dans cet ordre.
  List<String> get _imgs {
    final out = <String>[...(_p?.images ?? const <String>[])];
    for (final g in (_p?.choiceGroups ?? const <ChoiceGroup>[])) {
      for (final v in g.variants) {
        final u = v.imageUrl;
        if (u != null && u.startsWith('http') && !out.contains(u)) out.add(u);
      }
    }
    return out;
  }

  int get _galleryCount => (_hasVideo ? 1 : 0) + _imgs.length;

  /// Variante choisie : la galerie du haut défile jusqu'à sa photo et la page remonte.
  void _showVariantPhoto(String url) {
    final i = _imgs.indexOf(url);
    if (i < 0) return;
    final slide = i + (_hasVideo ? 1 : 0);
    _imgIndex = slide;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_page.hasClients) {
        _page.animateToPage(slide, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
      }
      if (_scroll.hasClients && _scroll.offset > 0) {
        _scroll.animateTo(0, duration: const Duration(milliseconds: 320), curve: Curves.easeOut);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _analytics = ref.read(analyticsApiProvider);
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _page.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final c = _scroll.offset > _collapseAt;
    if (c != _collapsed && mounted) setState(() => _collapsed = c);
  }

  /// Pose la fiche à l'écran. `keepChoices` : lors du rafraîchissement en arrière-plan,
  /// on ne touche pas à la quantité / aux variantes déjà choisies par l'acheteur.
  void _applyDetail(ProductDetail p, {required bool keepChoices}) {
    _p = p;
    _videoUrl = p.videoUrl;
    _videoPoster = p.videoPoster;
    _wishlisted = p.isFavorited;
    if (!keepChoices) {
      _qty = _moqOf(p);
      _selected.clear();
      for (final g in p.choiceGroups) {
        if (g.variants.isNotEmpty) _selected[g.id] = g.variants.first;
      }
    }
    _loading = false;
    _error = null;
  }

  Future<void> _load() async {
    final api = ref.read(productsApiProvider);
    // 1) Instantané : fiche préchargée (doigt posé sur la carte) ou vue récemment.
    final hit = api.cachedDetail(widget.id);
    if (hit != null && _p == null) {
      _applyDetail(hit, keepChoices: false);
      _similar = api.cachedSimilar(widget.id) ?? _similar;
      _reco = api.cachedReco(widget.id) ?? _reco;
      _reviews = api.cachedReviews(widget.id) ?? _reviews;
      if (mounted) setState(() {});
      _loadSupplierBanner(hit);
      _precacheGallery(hit);
    }
    // 2) Réseau (ou préchargement en cours) : on rafraîchit sans bloquer l'écran.
    try {
      final p = await api.detail(widget.id, force: hit != null);
      if (!mounted) return;
      final first = _p == null;
      setState(() => _applyDetail(p, keepChoices: !first));
      if (first) _loadSupplierBanner(p);
      _precacheGallery(p);
    } catch (_) {
      if (mounted && _p == null) setState(() { _error = 'Impossible de charger ce produit.'; _loading = false; });
      return;
    }
    // 3) Similaires / recommandations / avis arrivent chacun à leur tour, sans retarder la fiche.
    api.similar(widget.id, force: hit != null).then((v) { if (mounted) setState(() => _similar = v); }, onError: (_) {});
    api.recommendations(widget.id, force: hit != null).then((v) { if (mounted) setState(() => _reco = v); }, onError: (_) {});
    api.reviews(widget.id, force: hit != null).then((v) { if (mounted) setState(() => _reviews = v); }, onError: (_) {});
  }

  /// Charge en mémoire toutes les photos de la galerie : le glissé et les miniatures sont instantanés.
  void _precacheGallery(ProductDetail p) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final u in p.images.take(8)) {
        if (u.isEmpty) continue;
        precacheImage(CachedNetworkImageProvider(cacheManager: AppImageCache.instance, u), context, onError: (_, __) {});
      }
    });
  }

  /// Récupère la bannière de vitrine du fournisseur (même source que sa page boutique).
  Future<void> _loadSupplierBanner(ProductDetail p) async {
    final slug = p.supplierSlug;
    if (slug == null || slug.isEmpty) return;
    try {
      final profile = await ref.read(supplierApiProvider).publicProfile(slug);
      final url = profile?.store.bannerUrl;
      if (mounted && url != null && url.isNotEmpty) setState(() => _supplierBanner = url);
    } catch (_) {}
  }

  // ── Logique prix (portée du web) ──
  List<PriceTier> get _tiers {
    final p = _p!;
    final ids = _selected.values.map((v) => v.id).toList()..sort();
    final key = ids.join('|');
    if (key.isNotEmpty) {
      for (final c in p.variantCombos) {
        if (c.key == key && c.priceTiers.isNotEmpty) return c.priceTiers;
      }
    }
    return p.priceTiers;
  }

  int _moqOf(ProductDetail p) {
    if (p.priceTiers.isNotEmpty) return p.priceTiers.first.minQty;
    return p.moq;
  }

  int get _moq => _tiers.isNotEmpty ? _tiers.first.minQty : _p!.moq;

  PriceTier? get _activeTier {
    final t = _tiers;
    if (t.isEmpty) return null;
    for (final tier in t) {
      if (_qty >= tier.minQty && (tier.maxQty == null || _qty <= tier.maxQty!)) return tier;
    }
    return t.first;
  }

  double get _unitPrice => _activeTier?.price ?? (_tiers.isNotEmpty ? _tiers.first.price : _p!.basePrice);
  double get _oldPrice {
    final t = _activeTier;
    if (t != null && t.oldPrice > 0) return t.oldPrice;
    return _p!.oldPrice;
  }

  int get _disc => _oldPrice > _unitPrice ? ((1 - _unitPrice / _oldPrice) * 100).round() : 0;
  bool get _qtyValid => _qty >= _moq;

  /// Unité du produit, « pièce » si le fournisseur ne l'a pas renseignée.
  String _unit(ProductDetail p) {
    final u = '${p.unit}'.trim();
    return (u.isEmpty || u == 'null') ? 'pièce' : u;
  }

  /// Unité au pluriel si besoin : « pièce » → « pièces ».
  String _u(ProductDetail p, int n) {
    final u = _unit(p);
    if (n <= 1 || u.isEmpty || u.endsWith('s') || u.endsWith('x')) return u;
    return '${u}s';
  }

  /// Libellé d'un palier : « 1 pièce », « 2–9 pièces », « ≥ 10 pièces ».
  String _tierLabel(ProductDetail p, PriceTier t) {
    final max = t.maxQty;
    if (max == null) return '≥ ${t.minQty} ${_u(p, t.minQty)}';
    if (max == t.minQty) return '${t.minQty} ${_u(p, t.minQty)}';
    return '${t.minQty}–$max ${_u(p, max)}';
  }

  /// Événement produit (fire-and-forget).
  void _trackEvent(String type) {
    final p = _p;
    if (p != null) _analytics.productEvent(p.id, type);
  }

  // Ouvre la vitrine du fournisseur — garde-fou si le slug manque.
  void _openSupplier(ProductDetail p) {
    final slug = p.supplierSlug;
    if (slug == null || slug.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Boutique du fournisseur indisponible.')),
      );
      return;
    }
    context.push('/fournisseur/$slug');
  }

  /// « Contacter la boutique » : ouvre le fil BROUILLON (comme le web).
  /// Rien n'est créé en base ici : si une conversation existe déjà pour ce
  /// produit, le brouillon bascule dessus ; sinon elle naît au 1er message.
  void _contactSupplier() {
    final p = _p;
    if (p == null) return;
    final slug = p.supplierSlug;
    if (slug == null || slug.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Boutique du fournisseur indisponible.')),
      );
      return;
    }
    final user = ref.read(authProvider).valueOrNull?.user;
    if (user == null) {
      context.push('/login');
      return;
    }
    _trackEvent('contact_supplier');
    final old = _oldPrice;
    context.push('/messages/new', extra: ChatDraft(
      supplierSlug: slug,
      productId: p.id,
      supplierName: p.supplierName,
      productName: p.name,
      productImage: _imgOverride ?? (p.images.isNotEmpty ? p.images.first : null),
      price: _unitPrice,
      oldPrice: old > _unitPrice ? old : null,
      disc: _disc,
    ));
  }

  /// « Personnaliser » / « Demander un devis » : ouvre la feuille de perso.
  /// Mode fixed → ligne ajoutée au panier ; mode quote → devis + messagerie.
  Future<void> _openCustomize() async {
    final p = _p;
    if (p == null) return;
    final user = ref.read(authProvider).valueOrNull?.user;
    if (user == null) {
      context.push('/login');
      return;
    }
    _trackEvent('open_customize');
    final added = await CustomizationSheet.show(
      context,
      product: p,
      variantId: _selected.values.isNotEmpty ? _selected.values.first.id : null,
      variantIds: _selected.values.map((v) => v.id.toString()).toList(),
      unitBasePrice: _unitPrice,
      initialQty: _qty,
    );
    if (added == true && mounted) {
      _trackEvent('add_to_cart_customized');
      setState(() => _added = true);
      Future.delayed(const Duration(seconds: 2), () { if (mounted) setState(() => _added = false); });
    }
  }

  /// Photos d'un avis en plein écran (swipe + zoom).
  void _openPhotos(List<String> photos, int index) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      useSafeArea: false,
      builder: (_) => _PhotoLightbox(photos: photos, initial: index),
    );
  }

  Future<void> _toggleWishlist() async {
    final next = !_wishlisted;
    setState(() => _wishlisted = next);
    try {
      final api = ref.read(productsApiProvider);
      next ? await api.addFavorite(_p!.id) : await api.removeFavorite(_p!.id);
      ref.read(favoritesProvider.notifier).setLocal(_p!.id.toString(), next); // cœur des cartes à jour
    } catch (_) {
      if (mounted) setState(() => _wishlisted = !next);
    }
  }

  Future<void> _share() async {
    final url = 'https://groshop.tn/produit/${_p!.id}';
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lien du produit copié dans le presse-papier.')),
      );
    }
  }

  // ── Fenêtre « Ajouter au panier » : choix des variantes + quantité (comme sur le site) ──
  bool _hasChoices(ProductDetail p) => p.choiceGroups.any((g) => g.variants.isNotEmpty);

  void _onAddTap() {
    final p = _p;
    if (p == null) return;
    if (_hasChoices(p)) {
      _openBuySheet(p);
    } else {
      _addToCart();
    }
  }

  void _openBuySheet(ProductDetail p) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        void both(VoidCallback fn) {
          setState(fn);
          setSheet(() {});
        }

        final tiers = _tiers;
        final thumb = _imgOverride ?? (p.images.isNotEmpty ? p.images.first : null);
        final bottom = MediaQuery.viewPaddingOf(ctx).bottom;
        final groups = p.choiceGroups.where((g) => g.variants.isNotEmpty).toList();

        Widget tierView(PriceTier t) {
          final on = t == _activeTier;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text.rich(TextSpan(
                text: _fmt(t.price),
                style: AppTheme.body(size: 20, weight: FontWeight.w800, color: on ? _orange : _ink),
                children: [TextSpan(text: ' TND', style: AppTheme.body(size: 12, weight: FontWeight.w700, color: on ? _orange : _ink))])),
            Text(_tierLabel(p, t), style: AppTheme.body(size: 13, color: on ? _orange : _mute)),
          ]);
        }

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(4))),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: thumb != null ? _img(thumb) : const ColoredBox(color: _chipBg),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: tiers.isEmpty
                            ? Text('${_fmt(p.basePrice)} TND',
                                style: AppTheme.body(size: 20, weight: FontWeight.w800, color: _orange))
                            : Wrap(spacing: 18, runSpacing: 8, children: tiers.map(tierView).toList()),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, color: _ink),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ]),
                  for (final g in groups) ...[
                    const SizedBox(height: 18),
                    Text.rich(
                      TextSpan(
                          text: '${g.name} : ',
                          style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink),
                          children: [TextSpan(text: _selected[g.id]?.name ?? '', style: AppTheme.body(size: 15, color: _sub))]),
                    ),
                    const SizedBox(height: 10),
                    Wrap(spacing: 10, runSpacing: 10, children: g.variants.map((v) {
                      final on = _selected[g.id]?.id == v.id;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _trackEvent('select_variant');
                          both(() {
                            _selected[g.id] = v;
                            if (v.imageUrl != null) _showVariantPhoto(v.imageUrl!);
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                          decoration: BoxDecoration(
                            color: on ? _orangeTint : _chipBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: on ? _orange : _border, width: on ? 1.6 : 1),
                          ),
                          child: Text(v.name,
                              style: AppTheme.body(size: 15, weight: on ? FontWeight.w700 : FontWeight.w500,
                                  color: on ? _orange : _sub)),
                        ),
                      );
                    }).toList()),
                  ],
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                    decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(14)),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Quantité', style: AppTheme.body(size: 16, weight: FontWeight.w600, color: _ink)),
                          Text(p.isRetail ? 'Vente au détail' : 'MOQ $_moq ${_u(p, _moq)}', style: AppTheme.body(size: 13, color: _mute)),
                        ]),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: _border),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          _stepBtn(Icons.remove_rounded,
                              enabled: _qty > _moq,
                              onTap: () => both(() => _qty = (_qty - 1).clamp(_moq, 1 << 30))),
                          SizedBox(
                            width: 44,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('$_qty',
                                  textAlign: TextAlign.center,
                                  style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink)),
                            ),
                          ),
                          _stepBtn(Icons.add_rounded, enabled: true, onTap: () => both(() => _qty += 1)),
                        ]),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
            Container(
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEAEAE6)))),
              padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + bottom),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(
                    child: Text('Total · $_qty ${_u(p, _qty)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 15, color: _mute)),
                  ),
                  const SizedBox(width: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('${_fmt(_qty * _unitPrice)} TND',
                        style: AppTheme.body(size: 21, weight: FontWeight.w800, color: _ink)),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  _contactIcon(),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _mainBtn(
                      'Ajouter au panier',
                      Icons.shopping_cart_outlined,
                      () {
                        Navigator.of(ctx).pop();
                        _addToCart();
                      },
                      enabled: p.inStock && _qtyValid && !_busy,
                    ),
                  ),
                ]),
              ]),
            ),
          ]),
        );
      }),
    );
  }

  Future<void> _addToCart() async {
    if (!_qtyValid || !_p!.inStock || _busy) return;
    setState(() => _busy = true);
    try {
      final ok = await ref.read(cartProvider.notifier).add(_p!.id, _qty,
          variantId: _selected.values.isNotEmpty ? _selected.values.first.id : null,
          variantIds: _selected.values.map((v) => v.id.toString()).toList());
      if (ok && mounted) {
        _trackEvent('add_to_cart');
        setState(() => _added = true);
        Future.delayed(const Duration(seconds: 2), () { if (mounted) setState(() => _added = false); });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Impossible d'ajouter au panier.")));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Aller à une case de la galerie. Si une image de variante était affichée,
  /// le PageView est recréé : on attend la frame suivante avant de sauter.
  void _goToSlide(int i) {
    setState(() {
      _imgOverride = null;
      _imgIndex = i;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_page.hasClients) _page.jumpToPage(i);
    });
  }

  /// Tap sur « X avis » → descend jusqu'à la section Avis (sous la barre épinglée).
  void _scrollToReviews() => _scrollToKey(_reviewsKey);

  /// Descend jusqu'à une section (sous la barre épinglée).
  void _scrollToKey(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null || !_scroll.hasClients) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return;
    final y = box.localToGlobal(Offset.zero).dy;
    final barBottom = MediaQuery.paddingOf(context).top + 56;
    final target = (_scroll.offset + y - barBottom - 8).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  /// PageTracker : pageview dès que le produit est chargé + temps passé
  /// (arrière-plan / sortie de la fiche), comme usePageTracking côté web.
  @override
  Widget build(BuildContext context) => PageTracker(
        pageType: 'product_detail',
        productId: _p?.id,
        child: _content(context),
      );

  Widget _content(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: _orange)));
    }
    if (_error != null || _p == null) {
      return Scaffold(
        body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error ?? 'Produit introuvable.', style: AppTheme.body(color: _mute)),
          TextButton(onPressed: () => context.go('/'), child: const Text('Retour à l’accueil')),
        ])),
      );
    }

    final p = _p!;
    final canCustomize = p.allowCustomization && !p.priceLocked;
    final isQuote = canCustomize && p.customizationMode == 'quote';
    final mustCustomize = canCustomize && (isQuote || (p.customizationMode == 'fixed' && p.customizationRequired));

    final topPad = MediaQuery.paddingOf(context).top;
    final w = MediaQuery.sizeOf(context).width;
    _collapseAt = (w - kToolbarHeight - topPad - 8).clamp(80.0, double.infinity);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (_collapsed ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: _pageBg,
        body: CustomScrollView(
          controller: _scroll,
          slivers: [
            _imageAppBar(context, p),
            if (_galleryCount > 1) SliverToBoxAdapter(child: _thumbs(p)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(children: [
                  _card(p),
                  if (p.specs.isNotEmpty || p.description.trim().isNotEmpty) _summary(p),
                  _services(p),
                  _presentation(p),
                  _caracBlock(p),
                  KeyedSubtree(key: _techKey, child: _techFold(p)),
                  if (_similar.isNotEmpty) _row('Produits similaires', _similar, adKey: 'similar-ad'),
                  _reviewsSection(p),
                  KeyedSubtree(key: _qaKey, child: _qaSection(p)),
                  if (p.supplierName != null) _supplierCard(p),
                  if (_reco.isNotEmpty) _row('Produits qui peuvent vous plaire', _reco, adKey: 'reco-ad'),
                ]),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _bottomBar(p, isQuote: isQuote, mustCustomize: mustCustomize),
      ),
    );
  }

  // ── En-tête image plein cadre (style AliExpress) ──────────────────
  Widget _imageAppBar(BuildContext context, ProductDetail p) {
    final topPad = MediaQuery.paddingOf(context).top;
    final w = MediaQuery.sizeOf(context).width;
    final expanded = w; // hauteur de la galerie = largeur écran (carré plein cadre)
    const toolbar = 56.0;

    return SliverAppBar(
      pinned: true,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      toolbarHeight: toolbar,
      expandedHeight: expanded,
      flexibleSpace: LayoutBuilder(
        builder: (context, c) {
          final maxH = expanded;
          final minH = toolbar + topPad;
          final t = ((c.maxHeight - minH) / (maxH - minH)).clamp(0.0, 1.0);
          return _appBarContent(context, p, t, topPad);
        },
      ),
    );
  }

  String _counterLabel(ProductDetail p) {
    final onVideo = _hasVideo && _imgIndex == 0;
    final base = onVideo ? 'Vidéo · 1/$_galleryCount' : '${_imgIndex + 1} / $_galleryCount';
    return p.choiceGroups.isNotEmpty ? '$base  |  ${p.choiceGroups.first.name}' : base;
  }

  Widget _appBarContent(BuildContext context, ProductDetail p, double t, double topPad) {
    final showFloat = t > 0.5; // état déplié actif ?

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: _galleryFullBleed(p)),
        Positioned(
          top: 0, left: 0, right: 0, height: topPad + 64,
          child: IgnorePointer(
            child: Opacity(
              opacity: t,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x33000000), Color(0x00000000)],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: topPad + 6, left: 12, right: 12,
          child: Opacity(
            opacity: t,
            child: IgnorePointer(
              ignoring: !showFloat,
              child: Row(children: [
                _glassCircle(Icons.chevron_left_rounded, 26,
                    () => context.canPop() ? context.pop() : context.go('/')),
                const Spacer(),
                _glassCircle(Icons.search_rounded, 21, () => context.push('/recherche')),
                const SizedBox(width: 8),
                _glassCircle(Icons.share_outlined, 20, _share),
              ]),
            ),
          ),
        ),
        Positioned(
          bottom: 12, left: 12, right: 12,
          child: Opacity(
            opacity: t,
            child: IgnorePointer(
              ignoring: !showFloat,
              child: Row(children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: (_imgOverride == null && _galleryCount > 0)
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.92),
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 4, offset: Offset(0, 1))],
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (_hasVideo && _imgIndex == 0) ...[
                                const Icon(Icons.videocam_rounded, size: 14, color: _orange),
                                const SizedBox(width: 5),
                              ],
                              Flexible(
                                child: Text(
                                  _counterLabel(p),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.body(size: 12, weight: FontWeight.w600, color: _ink),
                                ),
                              ),
                            ]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(width: 10),
                _glassCircle(
                  _wishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  21,
                  _toggleWishlist,
                  color: _wishlisted ? _orange : _ink,
                ),
              ]),
            ),
          ),
        ),
        Opacity(
          opacity: 1 - t,
          child: IgnorePointer(
            ignoring: showFloat,
            child: Container(
              color: Colors.white,
              padding: EdgeInsets.only(top: topPad),
              child: Align(alignment: Alignment.topCenter, child: _collapsedBar(context, p)),
            ),
          ),
        ),
      ],
    );
  }

  /// Galerie : vidéo en premier (si présente), puis les photos.
  Widget _galleryFullBleed(ProductDetail p) {
    if (_imgOverride != null) return _img(_imgOverride!);
    if (_galleryCount == 0) return const ColoredBox(color: Color(0xFFF4F4F2));
    final offset = _hasVideo ? 1 : 0;
    return PageView.builder(
      controller: _page,
      onPageChanged: (i) {
        setState(() => _imgIndex = i);
        _trackEvent('view_image');
      },
      itemCount: _galleryCount,
      itemBuilder: (_, i) {
        if (_hasVideo && i == 0) {
          return _VideoSlide(
            url: _videoUrl!,
            poster: _videoPoster ?? (p.images.isNotEmpty ? p.images.first : null),
            active: _imgIndex == 0 && !_collapsed,
          );
        }
        return _img(_imgs[i - offset]);
      },
    );
  }

  /// Bouton rond blanc 44 px avec ombre douce (galerie).
  Widget _glassCircle(IconData icon, double size, VoidCallback onTap, {Color color = _ink}) => Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.92),
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 4, offset: Offset(0, 1))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Icon(icon, size: size, color: color)),
          ),
        ),
      );

  Widget _collapsedBar(BuildContext context, ProductDetail p) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 14, 8),
        child: Row(children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded, color: _ink, size: 28),
            onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          Expanded(child: SnowCap(height: 42, seed: 41, child: _searchPill(context))),
          const SizedBox(width: 12),
          Consumer(builder: (ctx, ref, _) {
            final n = ref.watch(cartProvider).count;
            return _cartIcon(ctx, n);
          }),
        ]),
      );

  /// Pastille de recherche comme sur le web : bordure dégradée orange → rose,
  /// loupe orange, texte, appareil photo (recherche par image).
  Widget _searchPill(BuildContext context) => Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(colors: [Color(0xFFFF9F43), Color(0xFFFF6F61), Color(0xFFEC4F9C)]),
        ),
        child: Container(
          height: 38,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
          child: Row(children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => context.push('/recherche'),
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: Row(children: [
                    const Icon(Icons.search_rounded, size: 18, color: _orange),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Rechercher des produits en gros',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 13.5, color: _faint)),
                    ),
                  ]),
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickImageSearch,
              child: const SizedBox(
                width: 40, height: 38,
                child: Icon(Icons.photo_camera_outlined, size: 18, color: Color(0xFF6B7785)),
              ),
            ),
          ]),
        ),
      );

  Widget _cartIcon(BuildContext context, int n) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.go('/panier'),
        child: SizedBox(
          width: 34, height: 40,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            const Icon(Icons.shopping_cart_outlined, size: 23, color: _ink),
            if (n > 0)
              Positioned(
                top: 2, right: -4,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(9)),
                  child: Text(n > 99 ? '99+' : '$n',
                      style: AppTheme.body(size: 10, weight: FontWeight.w800, color: Colors.white)),
                ),
              ),
          ]),
        ),
      );

  /// Recherche par image : galerie ou appareil photo, puis /visual-search.
  Future<void> _pickImageSearch() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 6),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choisir dans la galerie'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Prendre une photo'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          const SizedBox(height: 6),
        ]),
      ),
    );
    if (source == null) return;
    try {
      final x = await ImagePicker().pickImage(source: source, imageQuality: 85);
      if (x == null || !mounted) return;
      context.push('/visual-search', extra: x.path);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d’ouvrir l’image.')));
      }
    }
  }

  // ═══════════════════ ZONE SOUS L'IMAGE ═══════════════════
  // Nom → note · ventes · avis · stock → badges → prix (texte, sans carte)
  // → paliers orange → quantité + total → variantes.

  Widget _card(ProductDetail p) {
    // PRODUCTPAGE_APP_V29 : comme le site — titre · stock (point vert animé) · note · questions · réf.,
    // puis le grand prix, puis (si besoin) le bloc « Prix réservé aux revendeurs », les choix et la quantité.
    final count = p.ratingCount > 0 ? p.ratingCount : _reviews.length;
    final underline = AppTheme.body(size: 14, color: _ink)
        .copyWith(decoration: TextDecoration.underline, decorationColor: _ink);
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(p.name,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.body(size: 21, weight: FontWeight.w700, color: _ink).copyWith(height: 1.28, letterSpacing: -0.4)),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _StockLabel(inStock: p.inStock, size: 15.5),
          if (p.ratingAvg > 0 || count > 0)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text.raw(p.ratingAvg.toStringAsFixed(1).replaceAll('.', ','),
                  style: AppTheme.body(size: 14, weight: FontWeight.w800, color: _ink)),
              const SizedBox(width: 6),
              ...List.generate(5, (i) {
                final full = i < p.ratingAvg.floor();
                final half = !full && i < p.ratingAvg;
                return Icon(half ? Icons.star_half_rounded : Icons.star_rounded,
                    size: 15, color: (full || half) ? _star : const Color(0xFFE5E7EB));
              }),
              const SizedBox(width: 6),
              GestureDetector(onTap: _scrollToReviews, child: Text('$count avis', style: underline)),
            ])
          else
            Text("Pas encore d'avis", style: AppTheme.body(size: 14, color: _mute)),
          GestureDetector(onTap: () => _scrollToKey(_qaKey), child: Text('Poser une question', style: underline)),
          if (p.reference != null && p.reference!.isNotEmpty)
            Text.rich(TextSpan(children: [
              TextSpan(text: '${tr('Réf.')} '),
              TextSpan(text: p.reference!, style: AppTheme.body(size: 14, color: _ink)),
            ]), style: AppTheme.body(size: 14, color: _mute)),
        ]),
        if (p.badgeChoice)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _badge('Choix GROSHOP', _violet, Colors.white),
          ),
        if (p.priceLocked)
          _resellerLock(p)
        else if (_isQuote)
          _quoteBlock()
        else
          _priceHead(p),
        ...p.choiceGroups.map(_variantGroup),
        if (!p.priceLocked && !_isQuote) _buyBlock(p),
      ]),
    );
  }

  Widget _badge(String t, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
        child: Text(t, style: AppTheme.body(size: 11, weight: FontWeight.w700, color: fg)),
      );

  // RETAIL_V129 : bloc « Vente au détail » (violet clair) sous le prix
  Widget _retailBanner() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF3EEFF),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(color: Color(0xFF6D3EF5), shape: BoxShape.circle),
            child: const Icon(Icons.storefront_outlined, size: 16, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Vente au détail',
                    style: AppTheme.body(size: 14, weight: FontWeight.w700, color: const Color(0xFF5B2FD6))),
                const SizedBox(height: 1),
                Text("Le revendeur vend ce produit à l'unité.",
                    style: AppTheme.body(size: 12.5, weight: FontWeight.w400, color: const Color(0xFF6B5BA8))),
              ],
            ),
          ),
        ]),
      );

  // ── Prix : grand prix, ancien prix barré, « −X % », « par pièce · TVA incluse » ──
  Widget _priceHead(ProductDetail p) {
    final promo = _oldPrice > _unitPrice;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (p.isRetail) _retailBanner(),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text.raw('${_fmt(_unitPrice)} TND',
                  style: AppTheme.body(size: 35, weight: FontWeight.w700, color: _ink).copyWith(letterSpacing: -1.4, height: 1)),
              if (promo) ...[
                const SizedBox(width: 10),
                Text.raw(_fmt(_oldPrice),
                    style: AppTheme.body(size: 16, color: _faint)
                        .copyWith(decoration: TextDecoration.lineThrough, decorationColor: _faint)),
                if (_disc > 0) ...[
                  const SizedBox(width: 8),
                  Text.raw('−$_disc %', style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _valueOrange)),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text('par ${_unit(p)} · TVA incluse', style: AppTheme.body(size: 14, color: _mute)),
        if (_mustCustomize) ...[
          const SizedBox(height: 12),
          _customNote(p),
        ],
      ]),
    );
  }

  /// Prix selon la quantité · quantité · conseil « ajoutez N » · économie · personnalisation.
  Widget _buyBlock(ProductDetail p) {
    final t = _tiers;
    final sorted = [...t]..sort((a, b) => a.minQty.compareTo(b.minQty));
    PriceTier? next;
    for (final x in sorted) {
      if (x.minQty > _qty) {
        next = x;
        break;
      }
    }
    final saving = (_oldPrice - _unitPrice) * _qty;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (t.length > 1) ...[
          _tierRow(p, t),
          const SizedBox(height: 20),
        ],
        _qtyRow(p),
        if (next != null && _qtyValid && next.price < _unitPrice) ...[
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () => setState(() => _qty = next!.minQty),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(color: const Color(0xFFFFF4EC), borderRadius: BorderRadius.circular(12)),
              child: Text.raw(
                tr('Ajoutez {} {} et payez {} TND au lieu de {}.')
                    .replaceFirst('{}', '${next.minQty - _qty}')
                    .replaceFirst('{}', tr(_u(p, next.minQty - _qty)))
                    .replaceFirst('{}', _fmt(next.price))
                    .replaceFirst('{}', _fmt(_unitPrice)),
                style: AppTheme.body(size: 14, color: _ink).copyWith(height: 1.4),
              ),
            ),
          ),
        ],
        if (_oldPrice > _unitPrice && _qty > 0 && saving > 0) ...[
          const SizedBox(height: 10),
          Text('Vous économisez ${_fmt(saving)} TND',
              style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: const Color(0xFF1FB557))),
        ],
        if (_canCustomize && !_mustCustomize) ...[
          const SizedBox(height: 14),
          _customizeButton(p),
        ],
      ]),
    );
  }

  String _extraLabel(ProductDetail p) =>
      p.customizationExtra > 0 ? ' (+${_fmt(p.customizationExtra)} TND/${_unit(p)})' : '';

  /// Personnalisation obligatoire (mode fixed + required).
  Widget _customNote(ProductDetail p) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: _purpleTint, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          const Icon(Icons.auto_awesome, size: 14, color: _purple),
          const SizedBox(width: 6),
          Expanded(
            child: Text('Personnalisation obligatoire${_extraLabel(p)}',
                style: AppTheme.body(size: 12.5, weight: FontWeight.w600, color: _purple)),
          ),
        ]),
      );

  /// Personnalisation optionnelle : bouton secondaire violet.
  Widget _customizeButton(ProductDetail p) => SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _openCustomize,
          icon: const Icon(Icons.auto_awesome, size: 16, color: _purple),
          label: Text('Personnaliser${_extraLabel(p)}',
              style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _purple)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 46),
            side: const BorderSide(color: _purple, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            foregroundColor: _purple,
          ),
        ),
      );

  /// Mode devis : pas de prix ni de quantité, le fournisseur cote à la demande.
  Widget _quoteBlock() => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _purpleTint, borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.request_quote_outlined, size: 20, color: _purple),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Produit sur devis', style: AppTheme.body(size: 14.5, weight: FontWeight.w800, color: _purple)),
              const SizedBox(height: 3),
              Text('Décrivez votre personnalisation : la boutique vous enverra un prix dans la messagerie.',
                  style: AppTheme.body(size: 12.5, color: _sub).copyWith(height: 1.45)),
            ]),
          ),
        ]),
      );

  /// Paliers en sélecteur segmenté : piste grise, palier actif = carte blanche surélevée.
  /// Même largeur si ≤ 4, sinon la piste défile horizontalement.
  /// Prix selon la quantité : une case par palier, un appui règle la quantité (comme le site).
  Widget _tierRow(ProductDetail p, List<PriceTier> t) {
    final rows = [...t]..sort((a, b) => a.minQty.compareTo(b.minQty));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Prix selon la quantité', style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink)),
      const SizedBox(height: 8),
      LayoutBuilder(builder: (context, c) {
        final perRow = (c.maxWidth / 112).floor().clamp(1, rows.length);
        final w = (c.maxWidth - 8 * (perRow - 1)) / perRow;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < rows.length; i++)
            SizedBox(width: w, child: _tierChip(p, rows[i], rows.length > i + 1 ? rows[i + 1] : null)),
        ]);
      }),
    ]);
  }

  Widget _tierChip(ProductDetail p, PriceTier tier, [PriceTier? following]) {
    final on = tier == _activeTier;
    final from = tier.minQty;
    final to = tier.maxQty ?? (following != null ? following.minQty - 1 : 0);
    final u = tr(_u(p, to > 0 ? to : from));
    final range = to <= 0
        ? tr('{} {} et plus').replaceFirst('{}', '$from').replaceFirst('{}', u)
        : to <= from
            ? '$from $u'
            : tr('{} à {} {}').replaceFirst('{}', '$from').replaceFirst('{}', '$to').replaceFirst('{}', u);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _qty = tier.minQty);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? _orangeWeb : const Color(0xFFDDE1E6), width: on ? 2 : 1),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text.raw(range, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
              style: AppTheme.body(size: 12.5, color: _mute)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.raw('${_fmt(tier.price)} TND', style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink)),
          ),
        ]),
      ),
    );
  }

  /// Quantité : « Quantité » + « Min. N pièces », puis une pilule − N pièces +.
  Widget _qtyRow(ProductDetail p) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text('Quantité', style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink)),
        const Spacer(),
        Text(p.isRetail ? 'Vente à la pièce' : 'Min. $_moq ${_u(p, _moq)}',
            style: AppTheme.body(size: 13, color: _qtyValid ? _mute : _valueOrange)),
      ]),
      const SizedBox(height: 8),
      Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0xFFC9CED6)),
        ),
        child: Row(children: [
          _stepBtn(Icons.remove_rounded, enabled: _qty > _moq,
              onTap: () => setState(() => _qty = (_qty - 1).clamp(_moq, 1 << 30))),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic, children: [
                Text.raw('$_qty', style: AppTheme.body(size: 19, weight: FontWeight.w700, color: _ink)),
                const SizedBox(width: 6),
                Text(_u(p, _qty), style: AppTheme.body(size: 14, color: _mute)),
              ]),
            ),
          ),
          _stepBtn(Icons.add_rounded, enabled: true, onTap: () => setState(() => _qty = (_qty < _moq ? _moq : _qty) + 1)),
        ]),
      ),
    ]);
  }

  Widget _stepBtn(IconData icon, {required bool enabled, required VoidCallback onTap}) {
    return InkResponse(
      radius: 22,
      onTap: enabled
          ? () {
              HapticFeedback.selectionClick();
              onTap();
            }
          : null,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Icon(icon, size: 20, color: enabled ? _ink : _border),
      ),
    );
  }

  /// « Prix réservé aux revendeurs » (comme le site, ResellerLock) : nom de la boutique,
  /// cadenas orange, explication, puis « Contacter le fournisseur ».
  Widget _resellerLock(ProductDetail p) {
    final pending = ref.watch(proStatusProvider).valueOrNull == 'pending';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x1A0F1419), blurRadius: 30, offset: Offset(0, 8))],
      ),
      child: Column(children: [
        if ((p.supplierName ?? '').isNotEmpty) ...[
          Text.raw(p.supplierName!, textAlign: TextAlign.center,
              style: AppTheme.body(size: 30, weight: FontWeight.w700, color: _ink).copyWith(height: 1.1, letterSpacing: -0.9)),
          const SizedBox(height: 12),
        ],
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.lock_outline_rounded, size: 18, color: _orangeWeb),
          const SizedBox(width: 8),
          Flexible(
            child: Text('Prix réservé aux revendeurs', textAlign: TextAlign.center,
                style: AppTheme.body(size: 18, weight: FontWeight.w700, color: _orangeWeb).copyWith(height: 1.25)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(
          pending
              ? "Votre compte pro est en cours de vérification. Le prix s'affichera dès qu'il sera validé."
              : 'Vérifiez votre compte pro pour voir le prix et commander.',
          textAlign: TextAlign.center,
          style: AppTheme.body(size: 15, color: _mute).copyWith(height: 1.5),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton(
            onPressed: _contacting ? null : _contactSupplier,
            style: OutlinedButton.styleFrom(
              foregroundColor: _ink,
              side: const BorderSide(color: Color(0xFFC9CED6)),
              shape: const StadiumBorder(),
            ),
            child: Text(_contacting ? 'Ouverture…' : 'Contacter le fournisseur',
                style: AppTheme.body(size: 15.5, weight: FontWeight.w700, color: _ink)),
          ),
        ),
      ]),
    );
  }

  /// « Voir le prix » : connexion d'abord si besoin, puis la vérification du compte pro.
  Future<void> _openProVerification() async {
    final user = ref.read(authProvider).valueOrNull?.user;
    if (user == null) {
      context.push('/login');
      return;
    }
    await context.push(proVerifyPath);
    if (!mounted) return;
    ref.invalidate(proStatusProvider);
    _load(); // compte validé entre-temps → le prix s'affiche
  }

  // ── Variantes : vignettes 52 px (images) ou pastilles plates (texte) ──
  Widget _variantGroup(ChoiceGroup g) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text.rich(
              TextSpan(text: '${g.name} : ',
                  style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink),
                  children: [TextSpan(text: _selected[g.id]?.name ?? '', style: AppTheme.body(size: 14, color: _sub))]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (g.variants.length > 1)
            Text('${g.variants.length} options', style: AppTheme.body(size: 12, color: _mute)),
        ]),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: g.variants.map((v) {
            final on = _selected[g.id]?.id == v.id;
            void pick() => setState(() {
                  HapticFeedback.selectionClick();
                  _trackEvent('select_variant');
                  _selected[g.id] = v;
                  if (v.imageUrl != null) _showVariantPhoto(v.imageUrl!);
                });
            if (v.imageUrl != null) {
              return GestureDetector(
                onTap: pick,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  margin: const EdgeInsetsDirectional.only(end: 8),
                  width: 54,
                  height: 54,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: on ? _orange : _border, width: on ? 1.8 : 1),
                  ),
                  child: ClipRRect(borderRadius: BorderRadius.circular(7), child: _img(v.imageUrl!)),
                ),
              );
            }
            return GestureDetector(
              onTap: pick,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsetsDirectional.only(end: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: on ? _orangeTint : _chipBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: on ? _orange : Colors.transparent, width: 1.5),
                ),
                child: Text(v.name,
                    style: AppTheme.body(size: 13, weight: on ? FontWeight.w700 : FontWeight.w500,
                        color: on ? _orange : _sub)),
              ),
            );
          }).toList()),
        ),
      ]),
    );
  }

  // ═══════════════════ SECTIONS ═══════════════════

  Widget _section({required Widget child, Key? key, EdgeInsets padding = const EdgeInsets.fromLTRB(16, 14, 16, 16)}) =>
      Container(
        key: key,
        width: double.infinity,
        margin: const EdgeInsets.only(top: _gap),
        padding: padding,
        color: Colors.white,
        child: child,
      );

  Widget _img(String url) => CachedNetworkImage(cacheManager: AppImageCache.instance, 
        imageUrl: url, fit: BoxFit.cover, width: double.infinity, height: double.infinity,
        fadeInDuration: Duration.zero, fadeOutDuration: Duration.zero,
        placeholder: (_, __) => const ColoredBox(color: Color(0xFFF4F4F2)),
        errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF4F4F2)),
      );

  Widget _thumbs(ProductDetail p) {
    final offset = _hasVideo ? 1 : 0;
    return Container(
      height: 68, color: Colors.white,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        itemCount: _galleryCount,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final on = _imgOverride == null && i == _imgIndex;
          final isVideo = _hasVideo && i == 0;
          final poster = _videoPoster ?? (p.images.isNotEmpty ? p.images.first : null);
          return GestureDetector(
            onTap: () => _goToSlide(i),
            child: Container(
              width: 56, height: 56,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: on ? _orange : Colors.transparent, width: 2)),
              clipBehavior: Clip.antiAlias,
              child: isVideo
                  ? Stack(fit: StackFit.expand, children: [
                      if (poster != null) _img(poster) else const ColoredBox(color: Color(0xFF2C2C2A)),
                      const ColoredBox(color: Color(0x59000000)),
                      const Center(child: Icon(Icons.play_arrow_rounded, size: 26, color: Colors.white)),
                    ])
                  : _img(_imgs[i - offset]),
            ),
          );
        },
      ),
    );
  }

  // ── Services : livraison, retours, paiement (comme le web) ──
  Widget _serviceRow(IconData icon, String title, String? sub, {Color color = _sub, bool border = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          border: border ? const Border(bottom: BorderSide(color: Color(0xFFF2F4F7))) : null,
        ),
        child: Row(children: [
          Icon(icon, size: 24, color: color),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: AppTheme.body(size: 15, weight: FontWeight.w700, color: color == _sub ? _ink : color)),
              if (sub != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(sub, style: AppTheme.body(size: 13.5, color: _mute)),
                ),
            ]),
          ),
        ]),
      );

  Widget _services(ProductDetail p) {
    final locked = p.priceLocked || _isQuote;
    final free = p.shippingPrice <= 0;
    final qty = _qty < _moq ? _moq : _qty;
    final title = locked
        ? 'Livraison'
        : free
            ? 'Livraison offerte'
            : 'Frais de livraison pour $qty ${_u(p, qty)} : ${_fmt(p.shippingPrice)} TND';
    final eta = DateTime.now().add(Duration(days: p.deliveryDays));
    final city = (p.supplierCity != null && p.supplierCity!.trim().isNotEmpty) ? p.supplierCity!.trim() : 'Tunisie';

    return _section(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Column(children: [
        _serviceRow(Icons.local_shipping_outlined, title, 'Chez vous dès ${_frDate(eta)} · $city',
            color: (!locked && free) ? _green : _sub, border: true),
        if (p.returnsAccepted)
          _serviceRow(Icons.replay_rounded, 'Retours possibles', 'Selon les conditions du fournisseur', border: true),
        _serviceRow(Icons.lock_outline_rounded, 'Paiement sécurisé', 'Paiement à la livraison ou en ligne'),
      ]),
    );
  }

  // ── Carte boutique compacte (comme le site, ShopStrip) : bannière pâle fondue vers le blanc,
  // logo carré qui dépasse, nom + sceau, ville · note, puis « Voir la boutique » et « Contacter ».
  Widget _supplierCard(ProductDetail p) {
    final name = p.supplierName ?? '';
    final count = p.supplierRatingCount ?? 0;
    final place = <String?>[p.supplierCity, p.supplierWilaya]
        .where((e) => e != null && e.trim().isNotEmpty)
        .map((e) => e!.trim())
        .toSet()
        .join(', ');
    final banner = (_supplierBanner ?? p.supplierBanner ?? '').trim();
    final pics = banner.isNotEmpty ? [banner] : _imgs.take(4).toList();
    final logo = p.supplierLogo ?? '';

    Widget btn(IconData icon, String label, VoidCallback? onTap) => Expanded(
          child: SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                foregroundColor: _ink,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                side: const BorderSide(color: Color(0xFFC9CED6)),
                shape: const StadiumBorder(),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 16, color: _orangeWeb),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: _ink)),
                ),
              ]),
            ),
          ),
        );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: _gap),
      padding: const EdgeInsets.all(16),
      color: Colors.white,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE3E6EA)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: 76,
            child: pics.isEmpty
                ? const SizedBox()
                : ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (r) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black, Colors.black, Colors.transparent],
                      stops: [0, .35, 1],
                    ).createShader(r),
                    child: Opacity(
                      opacity: .45,
                      child: ColorFiltered(
                        colorFilter: const ColorFilter.matrix(<double>[
                          0.8425, 0.1788, 0.0180, 0, 0,
                          0.0533, 0.9680, 0.0180, 0, 0,
                          0.0533, 0.1788, 0.7680, 0, 0,
                          0, 0, 0, 1, 0,
                        ]), // saturation 0,75 (comme le site)
                        child: Row(children: [for (final u in pics) Expanded(child: SizedBox.expand(child: _img(u)))]),
                      ),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Le logo (68 px) dépasse de 30 px sur la bannière, comme le site.
                SizedBox(
                  width: 68,
                  height: 38,
                  child: OverflowBox(
                    alignment: Alignment.bottomCenter,
                    minHeight: 68,
                    maxHeight: 68,
                    child: Container(
                    width: 68,
                    height: 68,
                    padding: EdgeInsets.all(logo.isNotEmpty ? 4 : 0),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [BoxShadow(color: Color(0x240F1419), blurRadius: 16, offset: Offset(0, 4))],
                    ),
                    child: logo.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: CachedNetworkImage(
                              cacheManager: AppImageCache.instance,
                              imageUrl: logo,
                              fit: BoxFit.contain,
                              errorWidget: (_, __, ___) => const Icon(Icons.storefront_outlined, size: 30, color: Color(0xFF344054)),
                            ),
                          )
                        : const Icon(Icons.storefront_outlined, size: 30, color: Color(0xFF344054)),
                    ),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      GestureDetector(
                        onTap: () => _openSupplier(p),
                        behavior: HitTestBehavior.opaque,
                        child: Row(children: [
                          Flexible(
                            child: Text.raw(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: AppTheme.body(size: 19, weight: FontWeight.w700, color: _ink).copyWith(letterSpacing: -0.3)),
                          ),
                          if (p.supplierVerified) ...[
                            const SizedBox(width: 5),
                            const Icon(Icons.verified_rounded, size: 18, color: _sealBlue),
                          ],
                        ]),
                      ),
                      const SizedBox(height: 1),
                      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
                        Text(place.isNotEmpty ? place : 'Tunisie', style: AppTheme.body(size: 13.5, color: _mute)),
                        if (count > 0 && p.supplierRating != null) ...[
                          Text.raw('·', style: AppTheme.body(size: 13.5, color: _mute)),
                          const Icon(Icons.star_rounded, size: 14, color: _star),
                          Text.raw(p.supplierRating!.toStringAsFixed(1).replaceAll('.', ','),
                              style: AppTheme.body(size: 13.5, color: _mute)),
                          Text('($count avis)', style: AppTheme.body(size: 13.5, color: _mute)),
                        ],
                      ]),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 2),
              Row(children: [
                btn(Icons.storefront_outlined, 'Voir la boutique', () => _openSupplier(p)),
                const SizedBox(width: 8),
                btn(Icons.chat_bubble_outline_rounded, _contacting ? 'Ouverture…' : 'Contacter',
                    _contacting ? null : _contactSupplier),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  // ── Titre de section (18 px gras, comme le web) ──
  Widget _h(String t, {double bottom = 12}) => Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Text(t, style: AppTheme.body(size: 18, weight: FontWeight.w800, color: _ink).copyWith(letterSpacing: -0.2)),
      );

  // ── Résumé en une phrase + Points forts (une info par ligne), comme le site ──
  Widget _summary(ProductDetail p) {
    final specs = p.specs.where((s) => s.k.trim().isNotEmpty && s.v.trim().isNotEmpty).toList();
    final desc = p.description.replaceAll(RegExp(r'\s+'), ' ').trim();
    final shortName = p.name.split(RegExp(r'\s[-–—]\s')).first.trim();
    final items = specs.where((s) => s.v.length <= 70).take(6).toList();
    final base = AppTheme.body(size: 16, color: const Color(0xFF3A434E)).copyWith(height: 1.7);

    final Widget line = items.isEmpty
        ? Text.raw(desc, maxLines: 4, overflow: TextOverflow.ellipsis, style: base)
        : Text.rich(
            TextSpan(children: [
              TextSpan(text: shortName, style: const TextStyle(fontWeight: FontWeight.w700, color: _ink)),
              for (final s in items) ...[
                TextSpan(text: ' - ${s.k}\u00a0: '),
                TextSpan(
                  text: s.v,
                  style: TextStyle(fontWeight: FontWeight.w700, color: RegExp(r'\d').hasMatch(s.v) ? _valueOrange : _ink),
                ),
              ],
            ]),
            style: base,
          );

    const max = 6;
    return _section(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        line,
        if (specs.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Points forts',
              style: AppTheme.body(size: 22, weight: FontWeight.w700, color: _ink).copyWith(letterSpacing: -0.4)),
          const SizedBox(height: 12),
          Container(
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE3E6EA)))),
            child: Column(children: [
              for (final s in specs.take(max))
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE3E6EA)))),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 38,
                      child: Text.raw(s.k, style: AppTheme.body(size: 15.5, color: _mute).copyWith(height: 1.4)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 62,
                      child: Text.raw(s.v,
                          style: AppTheme.body(size: 15.5, weight: FontWeight.w700, color: _ink).copyWith(height: 1.4)),
                    ),
                  ]),
                ),
            ]),
          ),
          if (specs.length > max)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => _scrollToKey(_techKey),
                style: TextButton.styleFrom(foregroundColor: _ink, padding: const EdgeInsets.symmetric(vertical: 6)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Voir toute la fiche technique', style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink)),
                  const SizedBox(width: 4),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: _orangeWeb),
                ]),
              ),
            ),
        ],
      ]),
    );
  }

  // ── Présentation du produit : 3 lignes + « Lire la suite » ──
  Widget _presentation(ProductDetail p) {
    final hasDesc = p.description.trim().isNotEmpty;
    return _section(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Présentation du produit', bottom: 8),
        Text.raw(hasDesc ? p.description : tr('Aucune description fournie.'),
            maxLines: _descOpen ? null : 3,
            overflow: _descOpen ? TextOverflow.visible : TextOverflow.ellipsis,
            style: AppTheme.body(size: 15, color: hasDesc ? _sub : _faint).copyWith(height: 1.65)),
        if (p.description.length > 140)
          GestureDetector(
            onTap: () {
              if (!_descOpen) _trackEvent('view_description');
              setState(() => _descOpen = !_descOpen);
            },
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(_descOpen ? 'Réduire' : 'Lire la suite',
                    style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink)),
                const SizedBox(width: 4),
                Icon(_descOpen ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 18, color: _ink),
              ]),
            ),
          ),
      ]),
    );
  }

  // ── Caractéristiques : variantes, unité, commande minimale (comme la fiche du web) ──
  Widget _caracBlock(ProductDetail p) {
    final rows = <MapEntry<String, String>>[
      for (final g in p.choiceGroups.where((g) => g.variants.isNotEmpty))
        MapEntry(g.name, g.variants.map((v) => v.name).join(', ')),
      MapEntry('Unité', _unit(p)),
      MapEntry('Commande min.', '$_moq ${_unit(p)}'),
    ];
    return _section(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _h('Caractéristiques', bottom: 4),
        for (var i = 0; i < rows.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: i < rows.length - 1 ? const Border(bottom: BorderSide(color: Color(0xFFF2F4F7))) : null,
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: MediaQuery.sizeOf(context).width * 0.42 - 16,
                child: Text(rows[i].key, style: AppTheme.body(size: 14.5, color: _mute)),
              ),
              Expanded(
                child: Text(rows[i].value, style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: _ink)),
              ),
            ]),
          ),
      ]),
    );
  }

  // ── Descriptif technique : tableau des caractéristiques (ouvert par défaut) ──
  Widget _techFold(ProductDetail p) => _Fold(
        title: 'Descriptif technique',
        defaultOpen: true,
        onOpen: () => _trackEvent('view_description'),
        child: p.specs.isEmpty
            ? Text('Aucune caractéristique renseignée.', style: AppTheme.body(size: 14.5, color: _faint))
            : Container(
                decoration: BoxDecoration(
                  border: Border.all(color: _line),
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  for (var i = 0; i < p.specs.length; i++)
                    Container(
                      decoration: BoxDecoration(
                        border: i > 0 ? const Border(top: BorderSide(color: Color(0xFFF2F4F7))) : null,
                      ),
                      child: IntrinsicHeight(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(
                            flex: 44,
                            child: Container(
                              color: const Color(0xFFF9FAFB),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              child: Text(p.specs[i].k, style: AppTheme.body(size: 14, color: _mute)),
                            ),
                          ),
                          Expanded(
                            flex: 56,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              child: Text(p.specs[i].v,
                                  style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink)),
                            ),
                          ),
                        ]),
                      ),
                    ),
                ]),
              ),
      );

  // ── Avis : note globale, filtres, liste (comme le web) ──
  Widget _stars(int n, double size) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(5, (i) => Icon(
              i < n ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size,
              color: _star,
            )),
      );

  void _reportReview(String reviewId) {
    final loggedIn = ref.read(authProvider).valueOrNull?.isAuthenticated ?? false;
    if (!loggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Connexion requise.'),
          action: SnackBarAction(label: tr('Se connecter'), onPressed: () => context.push('/login')),
        ),
      );
      return;
    }
    showReportSheet(context, targetType: 'review', targetId: reviewId, title: 'Signaler cet avis');
  }

  Widget _reviewsSection(ProductDetail p) {
    final count = p.ratingCount > 0 ? p.ratingCount : _reviews.length;
    final filtered = _reviews.where((r) {
      switch (_revFilter) {
        case 'all': return true;
        case 'photo': return r.photos.isNotEmpty;
        default: return r.rating.round() == int.parse(_revFilter);
      }
    }).toList();
    final shown = _allReviews ? filtered : filtered.take(3).toList();
    final hasVerified = _reviews.any((r) => r.verified);
    const chips = [['all', 'Tous'], ['5', '★ 5'], ['4', '★ 4'], ['photo', 'Avec photo']];

    return _section(
      key: _reviewsKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Avis ($count)', bottom: 0),
        const SizedBox(height: 10),
        Row(children: [
          Text(p.ratingAvg.toStringAsFixed(1).replaceAll('.', ','),
              style: AppTheme.body(size: 30, weight: FontWeight.w900, color: _ink)),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _stars(p.ratingAvg.round(), 15),
            if (hasVerified)
              Text('✓ Achats vérifiés', style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _green)),
          ]),
        ]),
        if (_reviews.isNotEmpty) ...[
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final c in chips)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _revFilter = c[0];
                      _allReviews = false;
                    }),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _revFilter == c[0] ? _ink : Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _revFilter == c[0] ? _ink : const Color(0xFFD0D5DD), width: 1.5),
                      ),
                      child: Text(c[1],
                          style: AppTheme.body(
                              size: 13.5,
                              weight: FontWeight.w600,
                              color: _revFilter == c[0] ? Colors.white : const Color(0xFF344054))),
                    ),
                  ),
                ),
            ]),
          ),
        ],
        if (_reviews.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('Aucun avis pour le moment.', style: AppTheme.body(size: 14.5, color: _faint)),
          )
        else if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('Aucun avis pour ce filtre.', style: AppTheme.body(size: 14, color: _faint)),
          )
        else
          for (final r in shown)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF2F4F7)))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 34, height: 34,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFEAF4FF)),
                    child: Text(r.reviewerName.isEmpty ? '?' : r.reviewerName[0].toUpperCase(),
                        style: AppTheme.body(size: 15, weight: FontWeight.w800, color: const Color(0xFF1E7BD8))),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(r.reviewerName, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink)),
                  ),
                  const SizedBox(width: 8),
                  _stars(r.rating.round(), 12),
                  const Spacer(),
                  Text(_dmy(r.createdAt), style: AppTheme.body(size: 12.5, color: _faint)),
                  // ⭐ Déc. 2026 : signaler un avis (App Store 1.2)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _reportReview(r.id),
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(10, 4, 0, 4),
                      child: Icon(Icons.flag_outlined, size: 18, color: _faint),
                    ),
                  ),
                ]),
                if (r.label != null && r.label!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(r.label!, style: AppTheme.body(size: 12.5, color: _mute)),
                  ),
                if (r.comment.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text.raw(r.comment, style: AppTheme.body(size: 14.5, color: _ink).copyWith(height: 1.45)),
                  ),
                if (r.photos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (var i = 0; i < r.photos.length; i++)
                        GestureDetector(
                          onTap: () => _openPhotos(r.photos, i),
                          child: Container(
                            width: 64, height: 64,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: _line),
                              color: const Color(0xFFF7F8FA),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: _img(r.photos[i]),
                          ),
                        ),
                    ]),
                  ),
              ]),
            ),
        if (!_allReviews && filtered.length > 3)
          GestureDetector(
            onTap: () => setState(() => _allReviews = true),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Voir les ${filtered.length} avis',
                    style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink)),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: _ink),
              ]),
            ),
          ),
      ]),
    );
  }

  // ── Questions et réponses ──
  Widget _qaSection(ProductDetail p) => _section(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _h('Questions et réponses'),
          QuestionsSection(productId: p.id),
        ]),
      );

  /// Rangée horizontale sans hauteur imposée → plus d'overflow selon la taille des cartes.
  /// Une native ad est insérée après chaque groupe de [_adEvery] produits
  /// (jamais en fin de rangée). Si aucune pub n'est dispo, la cellule se referme.
  Widget _hScroll(List<Product> items, {required String adKey}) {
    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      children.add(Padding(
        padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 12),
        child: SizedBox(width: _cardW, child: ProductCard(product: items[i])),
      ));
      final endOfGroup = (i + 1) % _adEvery == 0;
      final notLast = i < items.length - 1;
      if (endOfGroup && notLast) {
        children.add(NativeAdTile(
          key: ValueKey('$adKey-$i'),
          width: _cardW,
          height: _cardW / _adAspect,
          margin: const EdgeInsets.only(left: 12),
        ));
      }
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _row(String title, List<Product> items, {required String adKey, bool sponsored = false}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: _gap),
        padding: const EdgeInsets.symmetric(vertical: 16),
        color: Colors.white,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(title, style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink)),
          ),
          const SizedBox(height: 12),
          _hScroll(items, adKey: adKey),
          if (sponsored) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('Sponsorisé', style: AppTheme.body(size: 11, color: _faint))),
        ]),
      );

  // ── Barre d'action sticky ──
  Widget _bottomBar(ProductDetail p, {required bool isQuote, required bool mustCustomize}) {
    Widget bar(List<Widget> children) => Container(
          decoration: const BoxDecoration(color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFEAEAE6)))),
          child: SafeArea(top: false, child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 12, 6),
            child: Row(children: children),
          )),
        );

    // CHAT_BAR_V37 (comme le site) : Boutique · Chat · bouton principal en pilule.
    final shop = _barIcon(Icons.storefront_outlined, 'Boutique', () => _openSupplier(p));
    final chat = _barIcon(Icons.chat_bubble_outline_rounded, 'Chat', _contactSupplier, busy: _contacting);
    if (p.priceLocked) {
      // Prix réservé aux revendeurs : Boutique · Chat · « Voir le prix » (vérification du compte pro)
      return bar([shop, chat, Expanded(child: _mainBtn('Voir le prix', Icons.lock_open_rounded, _openProVerification, pill: true))]);
    }
    if (mustCustomize) {
      return bar([
        shop,
        chat,
        Expanded(child: _mainBtn(isQuote ? 'Demander un devis' : 'Personnaliser', Icons.auto_awesome, _openCustomize, pill: true)),
      ]);
    }

    final String label;
    if (!p.inStock) {
      label = 'Indisponible';
    } else if (_busy) {
      label = 'Ajout…';
    } else if (_added) {
      label = '✓ Ajouté';
    } else {
      label = 'Ajouter au panier';
    }

    return bar([
      shop,
      chat,
      Expanded(child: _mainBtn(
        label,
        Icons.shopping_cart_outlined,
        _onAddTap,
        enabled: p.inStock && _qtyValid && !_busy,
        color: _added ? _green : (!p.inStock ? const Color(0xFFB9BEC7) : _orange),
        pill: true,
      )),
    ]);
  }

  /// Icône + petit texte dessous (Boutique, Chat), comme la barre du site.
  Widget _barIcon(IconData icon, String label, VoidCallback onTap, {bool busy = false}) => InkResponse(
        onTap: busy ? null : onTap,
        radius: 30,
        child: SizedBox(
          width: 54,
          height: 50,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            busy
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: _orange))
                : Icon(icon, size: 23, color: _ink),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: AppTheme.body(size: 11.5, color: _mute)),
          ]),
        ),
      );

  Widget _contactIcon() => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: _border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _contacting ? null : _contactSupplier,
          child: SizedBox(
            width: 46, height: 46,
            child: _contacting
                ? const Center(
                    child: SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: _orange)))
                : const Icon(Icons.chat_bubble_outline_rounded, size: 22, color: _ink),
          ),
        ),
      );

  Widget _mainBtn(String t, IconData i, VoidCallback onTap, {bool enabled = true, Color color = _orange, bool pill = false}) => GestureDetector(
        onTap: enabled ? onTap : null,
        child: Opacity(opacity: enabled ? 1 : 0.6, child: Container(
          height: pill ? 50 : 46,
          margin: pill ? const EdgeInsetsDirectional.only(start: 6) : null,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(pill ? 25 : 12)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(i, size: 19, color: Colors.white),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(t, maxLines: 1,
                    style: AppTheme.body(size: 16, weight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ]),
        )),
      );
}

// ═══════ Case vidéo de la galerie ═══════
/// Affiche l'affiche (poster) avec un bouton lecture. Le lecteur ne se charge
/// qu'au premier tap (pas de téléchargement inutile), puis tap = pause / lecture.
/// Se met en pause dès qu'on quitte la case ou qu'on fait défiler la page.
class _VideoSlide extends StatefulWidget {
  final String url;
  final String? poster;
  final bool active;
  const _VideoSlide({required this.url, this.poster, required this.active});

  @override
  State<_VideoSlide> createState() => _VideoSlideState();
}

class _VideoSlideState extends State<_VideoSlide> {
  VideoPlayerController? _c;
  bool _loading = false;
  bool _failed = false;
  bool _muted = false;

  @override
  void didUpdateWidget(covariant _VideoSlide old) {
    super.didUpdateWidget(old);
    if (!widget.active && (_c?.value.isPlaying ?? false)) {
      _c!.pause();
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_loading) return;
    final c = _c;
    if (c == null) {
      setState(() {
        _loading = true;
        _failed = false;
      });
      final ctrl = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      try {
        await ctrl.initialize();
        await ctrl.setLooping(true);
        if (!mounted) {
          ctrl.dispose();
          return;
        }
        _c = ctrl;
        await ctrl.play();
      } catch (_) {
        ctrl.dispose();
        _failed = true;
      }
      if (mounted) setState(() => _loading = false);
      return;
    }
    c.value.isPlaying ? await c.pause() : await c.play();
    if (mounted) setState(() {});
  }

  Future<void> _toggleMute() async {
    final c = _c;
    if (c == null) return;
    _muted = !_muted;
    await c.setVolume(_muted ? 0 : 1);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final ready = c != null && c.value.isInitialized;
    final playing = ready && c!.value.isPlaying;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF111111)),
          if (ready)
            Center(child: AspectRatio(aspectRatio: c!.value.aspectRatio, child: VideoPlayer(c)))
          else if (widget.poster != null)
            CachedNetworkImage(cacheManager: AppImageCache.instance, 
              imageUrl: widget.poster!,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => const SizedBox.shrink(),
            ),
          if (!playing) const ColoredBox(color: Color(0x33000000)),
          if (_loading)
            const Center(child: CircularProgressIndicator(color: Colors.white))
          else if (_failed)
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                child: Text('Vidéo indisponible · toucher pour réessayer',
                    textAlign: TextAlign.center,
                    style: AppTheme.body(size: 12.5, weight: FontWeight.w600, color: Colors.white)),
              ),
            )
          else if (!playing)
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.92),
                  shape: BoxShape.circle,
                  boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 4))],
                ),
                child: const Icon(Icons.play_arrow_rounded, size: 38, color: _orange),
              ),
            ),
          if (ready)
            Positioned(
              right: 14,
              top: MediaQuery.paddingOf(context).top + 56,
              child: GestureDetector(
                onTap: _toggleMute,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                  child: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, size: 18, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════ Section repliable bord à bord (style AliExpress) ═══════
/// Bande blanche pleine largeur, séparée de la précédente par un espace gris.
class _Fold extends StatefulWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final bool defaultOpen;
  final VoidCallback? onOpen;
  const _Fold({required this.title, required this.child, this.trailing, this.defaultOpen = false, this.onOpen});

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> {
  late bool _open = widget.defaultOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: _gap),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () {
              if (!_open) widget.onOpen?.call();
              setState(() => _open = !_open);
            },
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 15, 12, 15),
              child: Row(children: [
                Expanded(
                  child: Text(widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 18, weight: FontWeight.w800, color: _ink).copyWith(letterSpacing: -0.2)),
                ),
                if (widget.trailing != null) ...[
                  const SizedBox(width: 8),
                  Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerEnd, child: widget.trailing!)),
                ],
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: _mute),
                ),
              ]),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: widget.child)
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

// ═══════ Lightbox photos d'avis ═══════
/// Plein écran noir : swipe entre les photos, pinch pour zoomer, compteur.
class _PhotoLightbox extends StatefulWidget {
  final List<String> photos;
  final int initial;
  const _PhotoLightbox({required this.photos, required this.initial});

  @override
  State<_PhotoLightbox> createState() => _PhotoLightboxState();
}

class _PhotoLightboxState extends State<_PhotoLightbox> {
  late final PageController _pc = PageController(initialPage: widget.initial);
  late int _i = widget.initial;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Material(
      color: Colors.black,
      child: Stack(children: [
        PageView.builder(
          controller: _pc,
          itemCount: widget.photos.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) => InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Center(
              child: CachedNetworkImage(cacheManager: AppImageCache.instance, 
                imageUrl: widget.photos[i],
                fit: BoxFit.contain,
                placeholder: (_, __) => const CircularProgressIndicator(color: Colors.white),
                errorWidget: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 40),
              ),
            ),
          ),
        ),
        Positioned(
          top: top + 10, left: 16,
          child: widget.photos.length > 1
              ? Text('${_i + 1} / ${widget.photos.length}',
                  style: AppTheme.body(size: 14, weight: FontWeight.w600, color: Colors.white))
              : const SizedBox.shrink(),
        ),
        Positioned(
          top: top + 4, right: 8,
          child: IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 26),
          ),
        ),
      ]),
    );
  }
}


// ═══════ « En stock » : point vert animé, sans fond (comme le site, StockLabel) ═══════
class _StockLabel extends StatefulWidget {
  final bool inStock;
  final double size;
  const _StockLabel({required this.inStock, this.size = 16});
  @override
  State<_StockLabel> createState() => _StockLabelState();
}

class _StockLabelState extends State<_StockLabel> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (widget.inStock) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant _StockLabel old) {
    super.didUpdateWidget(old);
    if (widget.inStock && !_c.isAnimating) _c.repeat();
    if (!widget.inStock && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.inStock ? const Color(0xFF22C55E) : const Color(0xFFDC2626);
    final still = MediaQuery.of(context).disableAnimations || !widget.inStock;
    Widget dot(double scale, double opacity) => Transform.scale(
          scale: scale,
          child: Opacity(
            opacity: opacity,
            child: Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          ),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 9,
        height: 9,
        child: still
            ? dot(1, 1)
            : AnimatedBuilder(
                animation: _c,
                builder: (_, __) {
                  final v = _c.value;
                  final ease = 1 - (1 - v) * (1 - v); // ease-out
                  final pulse = 1 + .2 * (v < .5 ? v * 2 : (1 - v) * 2);
                  return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                    dot(1 + 2 * ease, .35 * (1 - ease)),
                    dot(pulse, 1),
                  ]);
                },
              ),
      ),
      const SizedBox(width: 9),
      Text(widget.inStock ? 'En stock' : 'Hors stock',
          style: AppTheme.body(size: widget.size, weight: FontWeight.w700, color: color)),
    ]);
  }
}
