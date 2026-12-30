import 'package:groshop/core/gs_icons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/links.dart';
import '../auth/ask_login.dart';
import '../../core/theme.dart';
import '../../data/api/supplier_api.dart';
import '../../data/api/account_api.dart' show accountApiProvider;
import '../../state/auth_provider.dart';
import '../../data/models/product.dart';
import '../../data/models/supplier_profile_models.dart';
import '../../widgets/product_card.dart';
import '../messages/chat_screen.dart' show ChatHint;
import 'package:groshop/core/i18n/i18n.dart';

// ── Palette identique à la page produit (orange GROSHOP mobile + accents vifs) ──
const _orange = Color(0xFFFF8A00);
const _orangeTint = Color(0xFFFFF4EA);
const _ink = Color(0xFF17171A);
const _sub = Color(0xFF3A3A40);
const _mute = Color(0xFF5C5C62);
const _faint = Color(0xFF8A8A90);
const _line = Color(0xFFEFEFEC);
const _border = Color(0xFFDEDEDA);
const _chipBg = Color(0xFFF5F6F8);
const _green = Color(0xFF12B84F);
const _blue = Color(0xFF1E88FF);
const _star = Color(0xFFFFB800);
const _pink = Color(0xFFF0145A);
const _violet = Color(0xFF8B5CF6);
const _starOff = Color(0xFFE5E7EB);
const _bg = Color(0xFFF2F2EF);
const _gap = 8.0;
const _tabsH = 50.0;

String _fmtCount(int n) {
  if (n >= 1000) {
    final v = n / 1000;
    return '${v.toStringAsFixed(n >= 10000 ? 0 : 1).replaceAll('.', ',')} K';
  }
  return '$n';
}

class SupplierProfileScreen extends ConsumerStatefulWidget {
  final String slug;
  const SupplierProfileScreen({super.key, required this.slug});
  @override
  ConsumerState<SupplierProfileScreen> createState() => _SupplierProfileScreenState();
}

class _SupplierProfileScreenState extends ConsumerState<SupplierProfileScreen> {
  SupplierProfile? _sp;
  List<Product> _products = const [];
  String _query = '';
  String? _cat; // catégorie sélectionnée (null = toutes)
  int _shown = 20; // « Voir plus » par paquets de 20
  int _bannerIdx = 0;
  bool _loading = true;
  bool _notFound = false;

  bool _following = false;
  bool _followBusy = false;
  int _followers = 0;
  bool _contacting = false;
  bool _copied = false;
  int _tab = 0; // 0 Accueil · 1 Produits · 2 Profil · 3 Avis

  final _scroll = ScrollController();
  final _tabsKey = GlobalKey();

  double _topPad = 0, _bannerH = 170;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = ref.read(supplierApiProvider);
    try {
      final profile = await api.publicProfile(widget.slug);
      if (profile == null) {
        if (mounted) setState(() { _notFound = true; _loading = false; });
        return;
      }
      final products =
          await api.publicProducts(widget.slug, pageSize: 200).catchError((_) => <Product>[]);
      if (!mounted) return;
      setState(() {
        _sp = profile;
        _products = products;
        _following = profile.isFollowing;
        _followers = profile.followersCount;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { _notFound = true; _loading = false; });
    }
  }

  /// Change d'onglet ; si les onglets sont déjà collés en haut, remonte au début du contenu.
  void _goTo(int i) {
    setState(() => _tab = i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final ctx = _tabsKey.currentContext;
      if (ctx == null) return;
      final box = ctx.findRenderObject();
      if (box is! RenderBox) return;
      final dy = box.localToGlobal(Offset.zero).dy;
      if (dy < _topPad) {
        final target = (_scroll.offset + dy - _topPad)
            .clamp(0.0, _scroll.position.maxScrollExtent);
        _scroll.jumpTo(target);
      }
    });
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _share() async {
    await Clipboard.setData(ClipboardData(text: shopWebUrl(widget.slug)));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(milliseconds: 1800), () { if (mounted) setState(() => _copied = false); });
  }

  Future<void> _contact() async {
    if (_contacting) return;
    HapticFeedback.selectionClick();
    setState(() => _contacting = true); // retour visuel immédiat (spinner sur le bouton)
    final api = ref.read(supplierApiProvider);
    final sp = _sp;
    try {
      final id = await api.startConversation(widget.slug);
      if (!mounted) return;
      if (id != null && id.isNotEmpty) {
        // Nom + logo transmis → l'en-tête du chat s'affiche instantanément.
        context.push('/messages/$id',
            extra: ChatHint(
              name: sp?.companyName ?? '',
              logoUrl: sp?.store.logoUrl,
              slug: widget.slug,
            ));
      } else {
        context.push('/dashboard/messages');
      }
    } on DioException catch (e) {
      if (!mounted) return;
      if (e.response?.statusCode == 401) {
        setState(() => _contacting = false);
        if (await askLogin(context, reason: 'contact', image: sp?.store.logoUrl, expired: true) && mounted) return _contact();
      } else {
        _snack("Impossible d'ouvrir la messagerie pour le moment.");
      }
    } catch (_) {
      if (mounted) _snack("Impossible d'ouvrir la messagerie pour le moment.");
    } finally {
      if (mounted) setState(() => _contacting = false);
    }
  }

  /// Pas connecté : il se connecte sur place, puis la boutique est suivie.
  Future<void> _followAfterLogin({bool expired = false}) async {
    if (!await askLogin(context, reason: 'follow', image: _sp?.store.logoUrl, expired: expired) || !mounted) return;
    try {
      await ref.read(accountApiProvider).followShop(_sp!.id);
      if (!mounted) return;
      setState(() {
        if (!_following) _followers += 1;
        _following = true;
      });
      _snack('Vous suivez cette boutique');
    } catch (_) {
      if (mounted) _snack("Impossible de modifier l'abonnement pour le moment.");
    }
  }

  Future<void> _toggleFollow() async {
    if (_followBusy || _sp == null) return;
    HapticFeedback.selectionClick();
    // Suivre une boutique : réservé aux utilisateurs connectés.
    if (!(ref.read(authProvider).valueOrNull?.isAuthenticated ?? false)) return _followAfterLogin();
    final was = _following;
    setState(() {
      _followBusy = true;
      _following = !was;
      _followers = (_followers + (was ? -1 : 1)).clamp(0, 1 << 30).toInt();
    });
    try {
      final api = ref.read(accountApiProvider);
      if (was) {
        await api.unfollowShop(_sp!.id);
      } else {
        await api.followShop(_sp!.id);
      }
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _following = was;
        _followers = (_followers + (was ? 1 : -1)).clamp(0, 1 << 30).toInt();
      });
      if (e.response?.statusCode == 401) {
        if (!was) _followAfterLogin(expired: true);
      } else {
        _snack("Impossible de modifier l'abonnement pour le moment.");
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _following = was;
        _followers = (_followers + (was ? 1 : -1)).clamp(0, 1 << 30).toInt();
      });
      _snack("Impossible de modifier l'abonnement pour le moment.");
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    _topPad = MediaQuery.paddingOf(context).top;
    _bannerH = (MediaQuery.sizeOf(context).height * 0.22).clamp(150.0, 200.0);

    if (_loading) {
      return const Scaffold(
        backgroundColor: _bg,
        body: Center(child: CircularProgressIndicator(color: _orange)),
      );
    }
    if (_notFound || _sp == null) {
      return Scaffold(
        backgroundColor: _bg,
        body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Ce fournisseur est introuvable.', style: AppTheme.body(size: 15, color: _sub)),
          const SizedBox(height: 6),
          TextButton(onPressed: () => context.go('/'),
              child: Text('Retour à l’accueil', style: AppTheme.body(weight: FontWeight.w700, color: _orange))),
        ])),
      );
    }

    final sp = _sp!;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          top: true,
          bottom: false,
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(child: _bannerAndIdentity(sp)),
              SliverToBoxAdapter(child: SizedBox(key: _tabsKey, height: 0)),
              SliverPersistentHeader(
                pinned: true,
                delegate: _TabsHeaderDelegate(
                  active: _tab,
                  labels: const ['Accueil', 'Produits', 'Profil', 'Avis'],
                  counts: [
                    '',
                    '${sp.totalProducts > 0 ? sp.totalProducts : _products.length}',
                    '',
                    '${sp.ratingCount}',
                  ],
                  onTap: _goTo,
                ),
              ),
              SliverToBoxAdapter(child: _tabBody(sp)),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }

  // ── Bannière courte + bloc identité (logo à cheval) ──
  Widget _bannerAndIdentity(SupplierProfile sp) {
    final store = sp.store;
    final hasBanner = store.bannerUrl != null && store.bannerUrl!.isNotEmpty;
    final banners = store.banners;
    return Column(children: [
      SizedBox(
        height: _bannerH,
        child: Stack(fit: StackFit.expand, children: [
          banners.length > 1
              ? PageView.builder(
                  itemCount: banners.length,
                  onPageChanged: (i) => setState(() => _bannerIdx = i),
                  itemBuilder: (_, i) => CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: banners[i], fit: BoxFit.cover,
                      fadeInDuration: const Duration(milliseconds: 150),
                      placeholder: (_, __) => const ColoredBox(color: Color(0xFFE9E9E6)),
                      errorWidget: (_, __, ___) => _bannerFallback()),
                )
              : hasBanner
                  ? CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: store.bannerUrl!, fit: BoxFit.cover,
                      fadeInDuration: const Duration(milliseconds: 150),
                      placeholder: (_, __) => const ColoredBox(color: Color(0xFFE9E9E6)),
                      errorWidget: (_, __, ___) => _bannerFallback())
                  : banners.length == 1
                      ? CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: banners.first, fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => _bannerFallback())
                      : _bannerFallback(),
          const IgnorePointer(child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: [Color(0x33000000), Color(0x00000000), Color(0x99000000)],
                stops: [0.0, 0.35, 1.0],
              ),
            ),
          )),
          Positioned(
            top: 10, left: 12, right: 12,
            child: Row(children: [
              _glassCircle(GsIcons.chevronLeft, 26,
                  () => context.canPop() ? context.pop() : context.go('/')),
              const Spacer(),
              _glassCircle(GsIcons.search, 20, () => _goTo(1)),
              const SizedBox(width: 8),
              _glassCircle(_copied ? GsIcons.check : GsIcons.share2, 20, _share,
                  color: _copied ? _green : _ink),
            ]),
          ),
          if (banners.length > 1)
            Positioned(left: 0, right: 0, bottom: 6, child: IgnorePointer(
              child: Row(mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(banners.length, (i) => AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _bannerIdx ? 16 : 6, height: 6,
                        decoration: BoxDecoration(
                            color: i == _bannerIdx ? Colors.white : Colors.white54,
                            borderRadius: BorderRadius.circular(3)),
                      ))),
            )),
          if (store.heroTitle != null)
            Positioned(left: 16, right: 16, bottom: 14, child: IgnorePointer(child: Text(
              store.heroTitle!,
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: AppTheme.body(size: 14, weight: FontWeight.w700, color: Colors.white).copyWith(
                  height: 1.35, shadows: const [Shadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 1))]),
            ))),
        ]),
      ),
      _identityBlock(sp),
    ]);
  }

  /// Sans bannière : dégradé orange lumineux plutôt qu'un gris plat.
  Widget _bannerFallback() => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFFFF9A3D), _orange],
          ),
        ),
      );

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

  Widget _identityBlock(SupplierProfile sp) {
    final store = sp.store;
    final place = ['${sp.city}', sp.wilaya].where((e) => e.trim().isNotEmpty).map((e) => e.trim()).toSet().join(', ');
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // logo qui chevauche la bannière + pastille de statut
        SizedBox(
          height: 52,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: 0, top: -34,
              child: Container(
                width: 84, height: 84,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x24000000), blurRadius: 10, offset: Offset(0, 3))],
                ),
                clipBehavior: Clip.antiAlias,
                child: store.logoUrl != null && store.logoUrl!.isNotEmpty
                    ? CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: store.logoUrl!, memCacheWidth: 320, fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => _logoFallback(sp.companyName))
                    : _logoFallback(sp.companyName),
              ),
            ),
            Positioned(
              left: 96, right: 0, bottom: 4,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: sp.ratingCount > 0
                    ? Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                        _stars(sp.ratingAvg, 15),
                        Text(sp.ratingAvg.toStringAsFixed(1),
                            style: AppTheme.body(size: 13, weight: FontWeight.w700, color: _ink)),
                        GestureDetector(
                          onTap: () => _goTo(3),
                          child: Text('${sp.ratingCount} avis',
                              style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _blue)
                                  .copyWith(decoration: TextDecoration.underline, decorationColor: _blue)),
                        ),
                      ])
                    : Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: _orangeTint, borderRadius: BorderRadius.circular(999)),
                        child: Text('Nouveau vendeur',
                            style: AppTheme.body(size: 12, weight: FontWeight.w700, color: _orange)),
                      ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Flexible(child: Text(sp.companyName, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: AppTheme.body(size: 22, weight: FontWeight.w800, color: _ink))),
          if (sp.verified) const Padding(padding: EdgeInsetsDirectional.only(start: 6),
              child: Icon(Icons.verified_rounded, size: 21, color: _blue)),
        ]),
        if (place.isNotEmpty) ...[
          const SizedBox(height: 3),
          Row(children: [
            const Icon(GsIcons.mapPin, size: 14, color: _mute),
            const SizedBox(width: 3),
            Flexible(child: Text(place,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 13.5, color: _mute))),
          ]),
        ],
        const SizedBox(height: 12),
        _statsStrip(sp),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _followBtn(height: 46)),
          const SizedBox(width: 10),
          Expanded(child: _filledBtn('Contacter', GsIcons.messageCircle, _contact, height: 46, loading: _contacting)),
        ]),
      ]),
    );
  }

  Widget _logoFallback(String name) =>
      const Center(child: Icon(GsIcons.store, size: 30, color: _ink));

  /// 5 étoiles avec demi-étoile (même rendu que la page produit).
  Widget _stars(double v, double size) => Row(mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final full = i < v.floor();
        final half = !full && i < v;
        return Icon(half ? Icons.star_half_rounded : Icons.star_rounded,
            size: size, color: (full || half) ? _star : _starOff);
      }));

  // ── Stats sur une seule ligne ──
  Widget _statsStrip(SupplierProfile sp) {
    final years = _years(sp.createdAt);
    Widget cell(String value, String label, Color color) => Expanded(child: Column(children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: AppTheme.body(size: 17, weight: FontWeight.w800, color: color)),
          ),
          const SizedBox(height: 2),
          Text(label, style: AppTheme.body(size: 12, color: _mute)),
        ]));
    final divider = Container(width: 1, height: 30, color: _line);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border.all(color: _line), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        cell('${sp.totalProducts > 0 ? sp.totalProducts : _products.length}', 'Produits', _orange),
        divider,
        cell(_fmtCount(_followers), 'Abonnés', _blue),
        divider,
        cell(years != null ? '$years ${years > 1 ? 'ans' : 'an'}' : '—', 'Ancienneté', _green),
      ]),
    );
  }

  int? _years(String createdAt) {
    if (createdAt.isEmpty) return null;
    final dt = DateTime.tryParse(createdAt);
    if (dt == null) return null;
    final y = DateTime.now().year - dt.year;
    return y < 1 ? 1 : y;
  }

  // ── Section blanche bord à bord (comme la page produit) ──
  Widget _section({required List<Widget> children, Color color = Colors.white}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: _gap),
        padding: const EdgeInsets.only(bottom: 16),
        color: color,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  // ── Section produits (comme la vitrine web mobile : meilleures ventes, promos, filtres, recherche) ──
  List<String> get _cats {
    final seen = <String>[];
    for (final p in _products) {
      final c = p.categoryName;
      if (c != null && c.trim().isNotEmpty && !seen.contains(c)) seen.add(c);
    }
    return seen;
  }

  List<Product> get _filtered {
    final q = _query.trim().toLowerCase();
    return _products.where((p) {
      if (_cat != null && p.categoryName != _cat) return false;
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) return false;
      return true;
    }).toList();
  }

  Widget _row(String small, String title, List<Product> items,
          {Color accent = _orange, Color bg = Colors.white}) => _section(color: bg, children: [
        _sectionTitle(small, title, '', accent: accent),
        SizedBox(
          height: 300,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => SizedBox(width: 160, child: ProductCard(product: items[i])),
          ),
        ),
      ]);

  // ── Contenu de l'onglet actif ──
  Widget _tabBody(SupplierProfile sp) {
    switch (_tab) {
      case 1:
        return _productsTab();
      case 2:
        return _profileSection(sp);
      case 3:
        return _reviewsSection(sp);
      default:
        return _homeTab(sp);
    }
  }

  // ── Accueil : promos, meilleures ventes, catégories, aperçu catalogue, accès profil ──
  Widget _homeTab(SupplierProfile sp) {
    final best = [..._products]..sort((a, b) => (b.soldCount ?? 0).compareTo(a.soldCount ?? 0));
    final bestList = best.where((p) => (p.soldCount ?? 0) > 0).take(10).toList();
    final promo = _products.where((p) => (p.discount ?? 0) > 0).take(10).toList();
    final preview = _products.take(4).toList();
    final hasProfile = sp.store.description != null || sp.store.mission != null;
    return Column(children: [
      if (promo.length >= 2) _row('Bonnes affaires', 'Promotions', promo, accent: _pink, bg: const Color(0xFFFFF3F6)),
      if (bestList.length >= 4) _row('Populaires', 'Meilleures ventes', bestList, accent: _green, bg: const Color(0xFFF0FAF3)),
      _section(children: [
        _sectionTitle('Catalogue', 'Tous les produits', ''),
        if (preview.isEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('Aucun produit pour le moment.', style: AppTheme.body(size: 13.5, color: _mute)))
        else
          Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 0), child: _masonry(preview)),
        if (_products.length > preview.length)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: _outlineBtn('Voir les ${_products.length} produits', () => _goTo(1)),
          ),
      ]),
      _section(children: [
        InkWell(
          onTap: () => _goTo(2),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text("Profil de l'entreprise", style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink)),
                const SizedBox(height: 2),
                Text(hasProfile ? "Histoire, mission et coulisses de ce fournisseur."
                    : 'Ce fournisseur n’a pas encore complété son profil.',
                    style: AppTheme.body(size: 13, color: _mute)),
              ])),
              const Icon(GsIcons.chevronRight, size: 22, color: _mute),
            ]),
          ),
        ),
      ]),
    ]);
  }

  // ── Produits : recherche, catégories, grille ──
  Widget _productsTab() {
    final list = _filtered;
    final visible = list.take(_shown).toList();
    final cats = _cats;
    return _section(children: [
      _sectionTitle('Catalogue', 'Tous les produits',
          '${list.length} produit${list.length > 1 ? 's' : ''} disponible${list.length > 1 ? 's' : ''} en gros.'),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: TextField(
          onChanged: (v) => setState(() { _query = v; _shown = 20; }),
          style: AppTheme.body(size: 14, color: _ink),
          decoration: InputDecoration(
            isDense: true,
            hintText: tr('Rechercher dans cette boutique'),
            hintStyle: AppTheme.body(size: 14, color: _faint),
            prefixIcon: const Icon(GsIcons.search, size: 20, color: _mute),
            filled: true, fillColor: _chipBg,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
      ),
      if (cats.length > 1)
        SizedBox(
          height: 50,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            children: [
              _catChip('Tout', _cat == null, () => setState(() { _cat = null; _shown = 20; })),
              for (final c in cats)
                _catChip(c, _cat == c, () => setState(() { _cat = c; _shown = 20; })),
            ],
          ),
        ),
      if (_products.isEmpty)
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text('Aucun produit pour le moment.', style: AppTheme.body(size: 13.5, color: _mute)))
      else if (visible.isEmpty)
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text('Aucun produit ne correspond à votre recherche.',
                style: AppTheme.body(size: 13.5, color: _mute)))
      else
        Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 0), child: _masonry(visible)),
      if (visible.length < list.length)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: _outlineBtn('Voir plus (${list.length - visible.length})', () => setState(() => _shown += 20)),
        ),
    ]);
  }

  Widget _infoRow(String label, String value, {Color valueColor = _ink}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: AppTheme.body(size: 14, color: _mute)),
          const SizedBox(width: 12),
          Flexible(child: Text(value, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: AppTheme.body(size: 14, weight: FontWeight.w700, color: valueColor))),
        ]),
      );

  Widget _catChip(String t, bool on, VoidCallback onTap) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            height: 34,
            decoration: BoxDecoration(
              color: on ? _orange : _chipBg,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Text(t, style: AppTheme.body(size: 13, weight: FontWeight.w700, color: on ? Colors.white : _ink)),
          ),
        ),
      );

  Widget _masonry(List<Product> items) {
    final left = <Widget>[], right = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      final card = Padding(padding: const EdgeInsets.only(bottom: 14),
          child: ProductCard(product: items[i]));
      (i.isEven ? left : right).add(card);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: left)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: right)),
    ]);
  }

  // ── Section profil / à propos ──
  Widget _profileSection(SupplierProfile sp) {
    final store = sp.store;
    final years = _years(sp.createdAt);
    final place = ['${sp.city}', sp.wilaya].where((e) => e.trim().isNotEmpty).map((e) => e.trim()).toSet().join(', ');
    final hasAny = store.description != null || store.mission != null ||
        store.aboutImages.isNotEmpty || store.certifications.isNotEmpty;
    return _section(children: [
      _sectionTitle('Qui sommes-nous', "Profil de l'entreprise",
          "Découvrez l'histoire, la mission et les coulisses de ce fournisseur.", accent: _blue),
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(children: [
            if (place.isNotEmpty) _infoRow('Localisation', place),
            if (years != null) _infoRow('Sur GROSHOP depuis', '$years ${years > 1 ? 'ans' : 'an'}'),
            _infoRow('Statut', sp.verified ? 'Vérifié' : 'Non vérifié', valueColor: sp.verified ? _blue : _mute),
            _infoRow('Catalogue',
                '${sp.totalProducts > 0 ? sp.totalProducts : _products.length} produits'),
          ])),
      Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!hasAny)
              Text('Ce fournisseur n’a pas encore complété son profil.',
                  style: AppTheme.body(size: 13.5, color: _mute)),
            if (store.description != null)
              Text(store.description!, style: AppTheme.body(size: 13.5, color: _sub).copyWith(height: 1.65)),
            if (store.mission != null) ...[
              const SizedBox(height: 16),
              Text('Notre mission', style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink)),
              const SizedBox(height: 6),
              Text(store.mission!, style: AppTheme.body(size: 13.5, color: _sub).copyWith(height: 1.65)),
            ],
            if (store.aboutImages.isNotEmpty) ...[
              const SizedBox(height: 16),
              SizedBox(height: 120, child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: store.aboutImages.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: store.aboutImages[i], memCacheWidth: 560, width: 160, height: 120, fit: BoxFit.cover,
                      placeholder: (_, __) => const ColoredBox(color: Color(0xFFF2F3F5)),
                      errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF2F3F5))),
                ),
              )),
            ],
            if (store.certifications.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: store.certifications.map((c) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(8)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(GsIcons.award, size: 14, color: _orange),
                  const SizedBox(width: 5),
                  Text(c, style: AppTheme.body(size: 12, weight: FontWeight.w700, color: _ink)),
                ]),
              )).toList()),
            ],
          ])),
    ]);
  }

  // ── Section avis ──
  Widget _reviewsSection(SupplierProfile sp) {
    final reviews = sp.reviews;
    return _section(children: [
      _sectionTitle('Témoignages', 'Avis clients',
          'Ce que disent les professionnels qui font confiance à ce fournisseur.', accent: _violet),
      if (reviews.isEmpty)
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text('Aucun avis pour le moment.', style: AppTheme.body(size: 13.5, color: _mute)))
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (sp.ratingCount > 0)
              Row(children: [
                Text(sp.ratingAvg.toStringAsFixed(1),
                    style: AppTheme.body(size: 28, weight: FontWeight.w800, color: _ink)),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _stars(sp.ratingAvg, 15),
                  Text('${sp.ratingCount} avis', style: AppTheme.body(size: 12, color: _mute)),
                ]),
              ]),
            ...reviews.take(20).map(_reviewTile),
          ]),
        ),
    ]);
  }

  Widget _reviewTile(SupplierReview r) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.only(top: 12),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: _line))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(radius: 17, backgroundColor: _orange,
                backgroundImage: r.avatarUrl.isNotEmpty ? CachedNetworkImageProvider(cacheManager: AppImageCache.instance, r.avatarUrl) : null,
                child: r.avatarUrl.isEmpty
                    ? Text(r.authorName.isNotEmpty ? r.authorName[0].toUpperCase() : '?',
                        style: AppTheme.body(size: 14, weight: FontWeight.w700, color: Colors.white))
                    : null),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.authorName, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _ink)),
              const SizedBox(height: 2),
              Row(children: [
                _stars(r.rating, 13),
                if (r.city.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Flexible(child: Text(r.city, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 12, color: _mute))),
                ],
              ]),
            ])),
          ]),
          if (r.productName.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6),
              child: Text('Sur : ${r.productName}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 12, color: _mute))),
          if (r.text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(r.text, style: AppTheme.body(size: 13.5, color: _ink).copyWith(height: 1.5))),
          if (r.images.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10),
              child: SizedBox(height: 72, child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: r.images.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: r.images[i], memCacheWidth: 300, width: 72, height: 72, fit: BoxFit.cover,
                      placeholder: (_, __) => const ColoredBox(color: Color(0xFFF2F3F5)),
                      errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF2F3F5))),
                ),
              ))),
        ]),
      );

  // ── Barre d'action fixe (même hauteur que la page produit) ──
  Widget _bottomBar() => Container(
        decoration: const BoxDecoration(color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFEAEAE6)))),
        child: SafeArea(top: false, child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(children: [
            Expanded(child: _outlineBtn('Catalogue', () => _goTo(1))),
            const SizedBox(width: 10),
            Expanded(child: _filledBtn('Contacter', GsIcons.messageCircle, _contact, height: 46, loading: _contacting)),
          ]),
        )),
      );

  // ── Petits helpers UI ──
  Widget _sectionTitle(String small, String title, String subtitle, {Color accent = _orange}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(small.toUpperCase(),
              style: AppTheme.body(size: 11.5, weight: FontWeight.w800, color: accent).copyWith(letterSpacing: 1)),
          const SizedBox(height: 4),
          Text(title, style: AppTheme.body(size: 19, weight: FontWeight.w800, color: _ink)),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: AppTheme.body(size: 13, color: _mute).copyWith(height: 1.45)),
          ],
        ]),
      );

  Widget _filledBtn(String t, IconData i, VoidCallback onTap, {double height = 46, bool loading = false}) => Material(
        color: _orange,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: loading ? null : onTap,
          child: SizedBox(
            height: height,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              loading
                  ? const SizedBox(
                      width: 17, height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : Icon(i, size: 17, color: Colors.white),
              const SizedBox(width: 6),
              Flexible(child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(t, style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
              )),
            ]),
          ),
        ),
      );

  Widget _outlineBtn(String t, VoidCallback onTap) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: _border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Center(child: Text(t, style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink))),
          ),
        ),
      );

  Widget _followBtn({double height = 44}) => Material(
        color: _following ? _orangeTint : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: _following ? _orange : _border, width: _following ? 1.5 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _toggleFollow,
          child: SizedBox(
            height: height,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(_following ? GsIcons.check : GsIcons.userPlus,
                  size: 17, color: _following ? _orange : _ink),
              const SizedBox(width: 6),
              Text(_following ? 'Abonné' : 'Suivre',
                  style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: _following ? _orange : _ink)),
            ]),
          ),
        ),
      );
}

// ── En-tête collant des onglets (scroll-spy) ──
class _TabsHeaderDelegate extends SliverPersistentHeaderDelegate {
  final int active;
  final List<String> labels;
  final List<String> counts;
  final void Function(int) onTap;
  _TabsHeaderDelegate({required this.active, required this.labels, required this.counts, required this.onTap});

  @override
  double get minExtent => _tabsH;
  @override
  double get maxExtent => _tabsH;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      height: _tabsH,
      decoration: const BoxDecoration(color: Colors.white,
          border: Border(bottom: BorderSide(color: _line))),
      child: Row(children: List.generate(labels.length, (i) {
        final on = i == active;
        return Expanded(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(i),
          child: Stack(alignment: Alignment.center, fit: StackFit.expand, children: [
            Padding(padding: const EdgeInsetsDirectional.only(start: 4, end: 4, bottom: 3), child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(labels[i], style: AppTheme.body(
                  size: 14, weight: on ? FontWeight.w800 : FontWeight.w600, color: on ? _ink : _mute)),
              if (counts[i].isNotEmpty && counts[i] != '0') ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                      color: on ? _orange : _chipBg, borderRadius: BorderRadius.circular(999)),
                  child: Text(counts[i], style: AppTheme.body(
                      size: 11, weight: FontWeight.w700, color: on ? Colors.white : _mute)),
                ),
              ],
            ])))),
            Positioned(bottom: 0, left: 0, right: 0, child: Center(child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: on ? 28 : 0, height: 3,
              decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(2)),
            ))),
          ]),
        ));
      })),
    );
  }

  @override
  bool shouldRebuild(covariant _TabsHeaderDelegate old) =>
      old.active != active || old.counts.join(',') != counts.join(',');
}