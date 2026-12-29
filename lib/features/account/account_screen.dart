// lib/features/account/account_screen.dart — GROSHOP
// ACCOUNT_CARDS_APP_V35 : page Compte en cartes blanches arrondies, comme le site
// (components/MobileAccount.jsx, ACCOUNT_CARDS_V35) : profil, compteurs, commande
// en cours (sinon panier), adresse manquante, mes commandes, Espace revendeurs,
// raccourcis, favoris, vendre sur GROSHOP, explorer plus (fil infini).
import 'package:groshop/core/gs_icons.dart';
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/content_direction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';
import 'account_switcher.dart';
import '../../core/links.dart';
import '../../core/resellers.dart';
import '../../core/theme.dart';
import '../../data/api/account_api.dart';
import '../../data/api/api_client.dart';
import '../../data/api/business_api.dart';
import '../../data/api/orders_api.dart';
import '../../data/api/products_api.dart';
import '../../data/api/support_api.dart';
import '../../data/models/followed_shop.dart';
import '../../data/models/product.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';
import '../../state/seen_store.dart';
import '../../widgets/product_card.dart';
import '../../widgets/neutral_refresh.dart';

const _orange = Color(0xFFFF7A2B);
const _ink = Color(0xFF0F1419);
const _mute = Color(0xFF6B7785);
const _faint = Color(0xFF9AA3AE);
const _line = Color(0xFFE8EAED);
const _bg = Color(0xFFF4F5F7);
const _green = Color(0xFF22C55E);

/// Fond orange très clair (icônes, boutons secondaires) et texte lisible dessus.
const _soft = Color(0xFFFFF1E8);
const _orangeText = Color(0xFFD4520A);

/// Rouge vif et lumineux des pastilles de notification (jamais foncé).
const _badgeRed = Color(0xFFFF3B30);

/// « Explorer plus » : fil infini, 10 produits par page.
const _recoPageSize = 10;

/// 1234.5 → « 1 234,50 » (espace fine insécable pour les milliers).
String _fmt(num n) {
  final parts = n.toStringAsFixed(2).split('.');
  final int = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '\u202F');
  return '$int,${parts[1]}';
}

/// Commande à montrer en haut : la plus avancée ; à égalité, la plus récente.
const _stepOf = {'pending': 0, 'confirmed': 0, 'call_confirmed': 0, 'in_production': 1, 'shipped': 2};

Map<String, dynamic>? _pickActiveOrder(List<Map<String, dynamic>>? orders) {
  final list = (orders ?? const []).where((o) => _stepOf.containsKey(o['status'])).toList();
  if (list.isEmpty) return null;
  DateTime at(Map o) => DateTime.tryParse('${o['created_at'] ?? ''}') ?? DateTime(2000);
  list.sort((a, b) {
    final s = _stepOf[b['status']]! - _stepOf[a['status']]!;
    return s != 0 ? s : at(b).compareTo(at(a));
  });
  return list.first;
}

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});
  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> with WidgetsBindingObserver, LangReload<AccountScreen> {
  @override
  void onLangChanged() => _load();

  List<Map<String, dynamic>>? _orders, _toReview;
  List<Product>? _favorites;
  List<FollowedShop>? _shops;
  int? _addressCount; // null = inconnu (erreur ou chargement)
  SeenStore? _seen;
  int _supportUnread = 0;

  // « Explorer plus » : fil infini
  List<Product>? _reco; // null = 1er chargement
  int _recoPage = 0;
  bool _recoMore = true;
  bool _recoLoading = false;

  // ── Rafraîchissement automatique ────────────────────────────────
  GoRouter? _router;
  String? _myPath; // chemin de cet écran (ex. /compte), lu une seule fois
  bool _away = false; // l'utilisateur est sur un autre onglet / une page poussée
  bool _refreshing = false; // évite les rafraîchissements en double
  StreamSubscription<RemoteMessage>? _pushSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    // Notif reçue app ouverte (réponse support, commande expédiée…) → badges à jour.
    // FAST_START_V1 : Firebase démarre en arrière-plan ; on n'écoute que s'il est prêt.
    if (Firebase.apps.isNotEmpty) _pushSub = FirebaseMessaging.onMessage.listen((_) => _refreshCounts());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_router == null) {
      _router = GoRouter.of(context);
      _myPath = GoRouterState.of(context).matchedLocation;
      _router!.routerDelegate.addListener(_onRouteChanged);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router?.routerDelegate.removeListener(_onRouteChanged);
    _pushSub?.cancel();
    super.dispose();
  }

  String? get _currentPath => _router?.routerDelegate.currentConfiguration.uri.path;

  bool get _isVisible => _currentPath == _myPath;

  /// Retour sur l'onglet Compte → on recharge les compteurs.
  void _onRouteChanged() {
    if (!_isVisible) {
      _away = true;
      return;
    }
    if (_away) {
      _away = false;
      _refreshCounts();
    }
  }

  /// App remise au premier plan pendant que l'écran Compte est affiché.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isVisible) _refreshCounts();
  }

  void _safeSet(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  /// Chargement complet (ouverture + pull-to-refresh).
  Future<void> _load() {
    _reco = null;
    _recoPage = 0;
    _recoMore = true;
    return Future.wait([
      _loadSeen(),
      _loadOrders(),
      _loadFavorites(),
      _loadShops(),
      _loadAddresses(),
      _loadSupportUnread(),
      _loadMoreReco(),
    ]);
  }

  /// Rechargement léger : compteurs et badges uniquement.
  Future<void> _refreshCounts() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      await Future.wait([_loadOrders(), _loadFavorites(), _loadShops(), _loadAddresses(), _loadSupportUnread()]);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _loadSeen() => ref
      .read(seenStoreProvider.future)
      .then((s) => _safeSet(() => _seen = s))
      .catchError((_) {});

  Future<void> _loadOrders() {
    final orders = ref.read(ordersApiProvider);
    return Future.wait([
      orders.list().then((d) => _safeSet(() => _orders = d)).catchError((_) => _safeSet(() => _orders ??= [])),
      orders.toReview().then((d) => _safeSet(() => _toReview = d)).catchError((_) => _safeSet(() => _toReview = [])),
    ]);
  }

  /// Réponses du centre d'aide non lues (poll `peek=1` : ne les marque pas lues).
  Future<void> _loadSupportUnread() => ref
      .read(supportApiProvider)
      .unreadCount()
      .then((n) => _safeSet(() => _supportUnread = n))
      .catchError((_) {});

  Future<void> _loadShops() => ref
      .read(accountApiProvider)
      .followedShops()
      .then((d) => _safeSet(() => _shops = d))
      .catchError((_) => _safeSet(() => _shops = <FollowedShop>[]));

  Future<void> _loadFavorites() async {
    try {
      final d = await ref.read(accountApiProvider).favorites();
      _safeSet(() => _favorites = d);
    } catch (_) {
      _safeSet(() => _favorites = <Product>[]);
    }
  }

  /// Nombre d'adresses enregistrées (pour la carte « Ajouter une adresse »).
  Future<void> _loadAddresses() async {
    try {
      final r = await ref.read(dioProvider).get('/auth/addresses/');
      final code = r.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        _safeSet(() => _addressCount = null);
        return;
      }
      final d = r.data;
      final list = d is List ? d : (d is Map ? (d['results'] ?? d['addresses'] ?? const []) : const []);
      _safeSet(() => _addressCount = list is List ? list.length : null);
    } catch (_) {
      _safeSet(() => _addressCount = null);
    }
  }

  /// Page suivante du fil « Explorer plus » (sans doublons).
  Future<void> _loadMoreReco() async {
    if (_recoLoading || !_recoMore) return;
    _recoLoading = true;
    final next = _recoPage + 1;
    try {
      final d = await ref.read(productsApiProvider).recommendedPage(page: next, pageSize: _recoPageSize);
      _safeSet(() {
        final seen = {for (final p in _reco ?? const <Product>[]) p.id};
        _reco = [...?_reco, ...d.items.where((p) => seen.add(p.id))];
        _recoPage = next;
        _recoMore = d.hasMore && d.items.isNotEmpty;
      });
    } catch (_) {
      _safeSet(() {
        _reco ??= <Product>[];
        _recoMore = false;
      });
    } finally {
      _recoLoading = false;
    }
  }

  // ── Navigation ──────────────────────────────────────────────────

  /// Ouvre la page Commandes (sur un onglet précis si [tab]).
  Future<void> _openOrders([String? tab]) async {
    if (tab == null || tab == 'delivered') _markSeen('orders:delivered', _deliveredIds);
    await context.push(tab == null ? '/commandes' : '/commandes?tab=$tab');
    if (mounted) _refreshCounts();
  }

  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) _refreshCounts();
  }

  /// Ouvre la page Favoris (l'utilisateur a pu en retirer là-bas).
  Future<void> _openFavoris() async {
    _markSeen('favoris:promo', _promoFavIds);
    await _open('/favoris');
  }

  Future<void> _openPro() async {
    await context.push(proVerifyPath);
    if (mounted) ref.invalidate(proStatusProvider);
  }

  // ── Badges « nouveau » ──────────────────────────────────────────

  Iterable<String> get _deliveredIds =>
      (_orders ?? const []).where((o) => o['status'] == 'delivered').map((o) => '${o['id']}');

  /// Favoris actuellement en promo (ancien prix > prix actuel).
  Iterable<String> get _promoFavIds =>
      (_favorites ?? const <Product>[]).where((p) => p.oldPrice != null && p.oldPrice! > p.basePrice).map((p) => p.id);

  int get _newPromos => (_seen == null || _favorites == null) ? 0 : _seen!.unseen('favoris:promo', _promoFavIds);

  /// Nouveaux produits publiés par les boutiques suivies.
  int get _newShopProducts => (_shops ?? const <FollowedShop>[]).fold(0, (a, s) => a + s.newProductsCount);

  Future<void> _markSeen(String key, Iterable<String> ids) async {
    await _seen?.markSeen(key, ids.toList());
    _safeSet(() {});
  }

  int _countBy(bool Function(Map) f) => (_orders ?? const []).where(f).length;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).valueOrNull?.user;
    if (user == null) {
      return Scaffold(
        backgroundColor: _bg,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text('Connectez-vous pour accéder à votre compte.', textAlign: TextAlign.center,
                  style: AppTheme.body(size: 15, color: _ink)),
            ),
            const SizedBox(height: 12),
            _pill('Se connecter', () => context.go('/login')),
          ]),
        ),
      );
    }

    final isSupplier = user.isSupplier;
    final proStatus = isSupplier ? null : ref.watch(proStatusProvider).valueOrNull;
    final cart = ref.watch(cartProvider);
    final name = user.fullName.isNotEmpty ? user.fullName : user.email.split('@').first;
    final accountLabel = isSupplier
        ? 'Compte fournisseur'
        : proStatus == 'verified'
            ? 'Compte pro vérifié'
            : 'Compte client';

    // Un client qui a déjà commandé a forcément une adresse : on ne la redemande pas.
    final needsAddress = _orders != null && _addressCount != null && _orders!.isEmpty && _addressCount == 0;
    final activeOrder = _pickActiveOrder(_orders);
    final cartImages = <String>{
      for (final i in cart.items)
        if ((i.imageUrl ?? '').isNotEmpty) i.imageUrl!,
    }.take(2).toList();

    final statuses = [
      ('En attente', GsIcons.wallet,
          _countBy((o) => o['status'] == 'pending' || o['status'] == 'confirmed' || o['status'] == 'call_confirmed'), 'pending'),
      ('Production', GsIcons.package, _countBy((o) => o['status'] == 'in_production'), 'in_production'),
      ('Expédiées', GsIcons.truck, _countBy((o) => o['status'] == 'shipped'), 'shipped'),
      ('À évaluer', GsIcons.star, (_toReview ?? const []).length, 'review'),
      ('Livrées', GsIcons.circleCheck, _countBy((o) => o['status'] == 'delivered'), 'delivered'),
    ];

    // Police système très agrandie → on plafonne à 1.3× sur cet écran.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            _header(name, accountLabel, verified: !isSupplier && proStatus == 'verified'),
            Expanded(
              child: NeutralRefresh(
                onRefresh: () {
                  ref.invalidate(proStatusProvider);
                  return _load();
                },
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (_recoMore && !_recoLoading && _reco != null && n.metrics.extentAfter < 500) _loadMoreReco();
                    return false;
                  },
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                        sliver: SliverList.list(children: [
                      // ═══ COMPTEURS ═══
                      _card(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        child: IntrinsicHeight(
                          child: Row(children: [
                            _stat(_orders == null ? '–' : '${_orders!.length}', 'Commandes', () => _openOrders()),
                            const VerticalDivider(width: 1, thickness: 1, color: _line),
                            _stat(_favorites == null ? '–' : '${_favorites!.length}', 'Favoris', _openFavoris),
                            const VerticalDivider(width: 1, thickness: 1, color: _line),
                            _stat('${cart.count}', 'Panier', () => context.go('/panier')),
                          ]),
                        ),
                      ),

                      // ═══ COMMANDE EN COURS, sinon LE PANIER ═══
                      if (activeOrder != null)
                        _gap(_OrderTracking(order: activeOrder, onTrack: () => _openOrders(_tabOf(activeOrder))))
                      else if (cart.count > 0)
                        _gap(_card(
                          child: Row(children: [
                            if (cartImages.isNotEmpty) ...[
                              _stackedImages(cartImages),
                              const SizedBox(width: 12),
                            ],
                            Expanded(child: _rowText('${cart.count} articles', 'dans votre panier')),
                            const SizedBox(width: 10),
                            _pill('Commander', () => context.go('/panier')),
                          ]),
                        )),

                      // ═══ ADRESSE MANQUANTE ═══
                      if (needsAddress)
                        _gap(_card(
                          child: Row(children: [
                            const Icon(GsIcons.mapPin, size: 26, color: _ink),
                            const SizedBox(width: 12),
                            Expanded(child: _rowText('Ajouter une adresse', 'Pour la livraison')),
                            const SizedBox(width: 10),
                            _pill('Ajouter', () => _open('/adresses'), soft: true),
                          ]),
                        )),

                      // ═══ MES COMMANDES ═══
                      _gap(_card(
                        child: Column(children: [
                          _cardTitle('Mes commandes', 'Voir tout', () => _openOrders()),
                          const SizedBox(height: 12),
                          Row(children: [
                            for (final s in statuses)
                              Expanded(child: _iconTile(s.$2, s.$1, s.$3, () => _openOrders(s.$4))),
                          ]),
                        ]),
                      )),

                      // ═══ ESPACE REVENDEURS ═══
                      if (!isSupplier) _gap(_resellerCard(proStatus)),

                      // ═══ RACCOURCIS ═══
                      _gap(Row(children: [
                        Expanded(child: _shortcut(GsIcons.history, 'Historique', () => _open('/historique'))),
                        const SizedBox(width: 10),
                        Expanded(child: _shortcut(GsIcons.store, 'Boutiques', () => _open('/boutiques-suivies'), count: _newShopProducts)),
                        const SizedBox(width: 10),
                        Expanded(child: _shortcut(GsIcons.mapPin, 'Adresses', () => _open('/adresses'))),
                        const SizedBox(width: 10),
                        Expanded(child: _shortcut(GsIcons.headphones, 'Aide', () => _open('/assistance'), count: _supportUnread)),
                      ])),

                      // ═══ JE CHERCHE ═══
                      if (!isSupplier)
                        _gap(GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _open('/je-cherche'),
                          child: _card(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                            child: Row(children: [
                              const Icon(GsIcons.megaphone, size: 25, color: _orange),
                              const SizedBox(width: 12),
                              Expanded(child: _rowText('Je cherche', 'Demandez un produit, recevez des prix')),
                              const _Chevron(size: 20, color: _mute),
                            ]),
                          ),
                        )),

                      // ═══ FAVORIS ═══
                      if (_favorites != null && _favorites!.isNotEmpty)
                        _gap(_card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _cardTitle('Favoris', 'Voir tout', _openFavoris, count: _newPromos),
                            const SizedBox(height: 12),
                            LayoutBuilder(builder: (context, c) {
                              final favs = _favorites!.take(8).toList();
                              final w = favs.length < 3 ? (c.maxWidth - 12) / 2 : 138.0;
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  for (var i = 0; i < favs.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 12),
                                    _favCard(favs[i], w),
                                  ],
                                ]),
                              );
                            }),
                          ]),
                        )),

                      // ═══ VENDRE SUR GROSHOP (fournisseur : MON ESPACE FOURNISSEUR) ═══
                      _gap(GestureDetector(
                        onTap: () => isSupplier ? context.go('/supplier') : openExternal(context, '/devenir-fournisseur'),
                        behavior: HitTestBehavior.opaque,
                        child: _card(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          child: Row(children: [
                            const Icon(GsIcons.store, size: 25, color: _ink),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(isSupplier ? 'Mon espace fournisseur' : 'Vendre sur GROSHOP',
                                  maxLines: 2, overflow: TextOverflow.ellipsis,
                                  style: AppTheme.body(size: 17, weight: FontWeight.w700, color: _ink)),
                            ),
                            const _Chevron(size: 20, color: _mute),
                          ]),
                        ),
                      )),

                      // ═══ EXPLORER PLUS (fil infini) ═══
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text('Explorer plus', style: AppTheme.body(size: 19, weight: FontWeight.w700, color: _ink)),
                      ),
                      const SizedBox(height: 10),
                      if (_reco == null)
                        const SizedBox(height: 120, child: Center(child: _Spinner()))
                      else if (_reco!.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Center(child: Text('Aucune recommandation', style: AppTheme.body(size: 12, color: _faint))),
                        ),
                        ]),
                      ),
                      // Seules les cartes visibles sont construites : le défilement reste fluide.
                      if ((_reco ?? const []).isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          sliver: SliverMasonryGrid.count(
                            crossAxisCount: 2,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 10,
                            childCount: _reco!.length,
                            itemBuilder: (_, i) => ProductCard(product: _reco![i]),
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: SizedBox(
                            height: 56,
                            child: _recoMore && (_reco ?? const []).isNotEmpty ? const Center(child: _Spinner(size: 18)) : null),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  String _tabOf(Map<String, dynamic> o) => switch (o['status']) {
        'in_production' => 'in_production',
        'shipped' => 'shipped',
        _ => 'pending',
      };

  // ── Blocs ──────────────────────────────────────────────────────

  /// Profil : seul en-tête de la page (reste en haut quand on fait défiler).
  Widget _header(String name, String label, {required bool verified}) => Container(
        decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: _line))),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(color: _soft, shape: BoxShape.circle),
            child: const Icon(GsIcons.user, size: 27, color: _orange),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => showAccountSwitcher(context),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: Text.raw(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 18.5, weight: FontWeight.w700, color: _ink).copyWith(height: 1.25)),
                ),
                const SizedBox(width: 5),
                Icon(GsIcons.chevronDown, size: 18, color: _mute, semanticLabel: tr('Changer de compte')),
              ]),
              const SizedBox(height: 1),
              Row(children: [
                if (verified) ...[
                  const Icon(GsIcons.circleCheck, size: 15, color: _green),
                  const SizedBox(width: 5),
                ],
                Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 14, color: _mute))),
              ]),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: _bg,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => context.push('/parametres'),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(GsIcons.settings, size: 22, color: _ink, semanticLabel: tr('Paramètres')),
              ),
            ),
          ),
        ]),
      );

  Widget _resellerCard(String? status) {
    final sub = switch (status) {
      'verified' => 'Vous voyez les prix réservés',
      'pending' => 'En cours de vérification',
      'rejected' => 'Demande refusée, à corriger',
      _ => 'Pour voir les prix réservés',
    };
    final Widget action = switch (status) {
      'verified' => const Icon(GsIcons.circleCheck, size: 26, color: _green),
      'pending' => _pill('Voir', _openPro, soft: true),
      'rejected' => _pill('Corriger', _openPro),
      _ => _pill('Vérifier', _openPro),
    };
    return _card(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(children: [
        Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [Color(0xFFF2466F), Color(0xFFC23BE0)]),
            ),
            child: const Icon(GsIcons.package, size: 23, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(child: _rowText('Espace revendeurs', sub, subColor: status == 'rejected' ? const Color(0xFFD92D20) : _mute)),
          const SizedBox(width: 10),
          action,
        ]),
        const SizedBox(height: 12),
        const Divider(height: 1, thickness: 1, color: _line),
        InkWell(
          onTap: () => context.push(resellerHome),
          child: SizedBox(
            height: 44,
            child: Row(children: [
              Expanded(child: Text.raw(resellerNames, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 15, color: _mute))),
              const _Chevron(size: 18, color: _mute),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _favCard(Product p, double w) => GestureDetector(
        onTap: () => context.push('/produit/${p.id}'),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: w,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 1,
                child: Stack(fit: StackFit.expand, children: [
                  const ColoredBox(color: _bg, child: Icon(GsIcons.package, size: 26, color: _faint)),
                  if ((p.primaryImage ?? '').isNotEmpty)
                    CachedNetworkImage(
                      cacheManager: AppImageCache.instance,
                      imageUrl: p.primaryImage!,
                      memCacheWidth: 520,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.favorite_rounded, size: 17, color: _badgeRed),
                    ),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            Text.raw(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 14.5, color: _ink).copyWith(height: 1.3)),
            const SizedBox(height: 2),
            if (p.priceLocked)
              Text('Prix réservé', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _orangeText))
            else
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: _fmt(p.priceRange.$1)),
                    TextSpan(text: ' TND', style: AppTheme.body(size: 12, weight: FontWeight.w700, color: _ink)),
                  ]),
                  maxLines: 1,
                  style: AppTheme.body(size: 17, weight: FontWeight.w700, color: _ink),
                ),
              ),
          ]),
        ),
      );

  // ── Petits éléments ────────────────────────────────────────────

  Widget _gap(Widget child) => Padding(padding: const EdgeInsets.only(top: 10), child: child);

  /// Carte blanche arrondie.
  Widget _card({required Widget child, EdgeInsetsGeometry padding = const EdgeInsets.all(16)}) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: child,
      );

  Widget _rowText(String title, String sub, {Color subColor = _mute}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: AppTheme.body(size: 17, weight: FontWeight.w700, color: _ink).copyWith(height: 1.25)),
        const SizedBox(height: 2),
        Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 14, color: subColor).copyWith(height: 1.3)),
      ]);

  Widget _pill(String label, VoidCallback onTap, {bool soft = false}) => Material(
        color: soft ? _soft : _orange,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 19),
            alignment: Alignment.center,
            child: Text(label, maxLines: 1,
                style: AppTheme.body(size: 16, weight: FontWeight.w700, color: soft ? _orangeText : Colors.white)),
          ),
        ),
      );

  Widget _cardTitle(String title, String more, VoidCallback onMore, {int count = 0}) => Row(children: [
        Expanded(
          child: Row(children: [
            Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 19, weight: FontWeight.w700, color: _ink).copyWith(height: 1.25))),
            if (count > 0) ...[const SizedBox(width: 8), _Badge(count: count)],
          ]),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: onMore,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            height: 32,
            child: Row(children: [
              Text(more, style: AppTheme.body(size: 15, color: _mute)),
              const SizedBox(width: 2),
              const _Chevron(size: 17, color: _mute),
            ]),
          ),
        ),
      ]);

  Widget _stat(String value, String label, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.raw(value, maxLines: 1, style: AppTheme.body(size: 25, weight: FontWeight.w700, color: _ink).copyWith(height: 1.15)),
            ),
            const SizedBox(height: 1),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 14, color: _mute)),
          ]),
        ),
      );

  /// Icône dans un carré doux + libellé (2 lignes au plus) + pastille éventuelle.
  Widget _iconTile(IconData icon, String label, int count, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: const Color(0xFFF6F7F9), borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: _BadgeIcon(icon: icon, count: count),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, style: AppTheme.body(size: 12, color: _ink).copyWith(height: 1.2)),
          ),
        ]),
      );

  Widget _shortcut(IconData icon, String label, VoidCallback onTap, {int count = 0}) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 15, 4, 13),
            child: Column(children: [
              _BadgeIcon(icon: icon, count: count, size: 25),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: AppTheme.body(size: 14, weight: FontWeight.w500, color: _ink)),
              ),
            ]),
          ),
        ),
      );

  Widget _stackedImages(List<String> urls) => SizedBox(
        width: 46.0 + (urls.length - 1) * 30,
        height: 46,
        child: Stack(children: [
          for (var k = 0; k < urls.length; k++)
            PositionedDirectional(
              start: k * 30.0,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: k > 0 ? Border.all(color: Colors.white, width: 2.5) : null,
                  color: _bg,
                ),
                clipBehavior: Clip.antiAlias,
                child: CachedNetworkImage(
                  cacheManager: AppImageCache.instance,
                  imageUrl: urls[k],
                  memCacheWidth: 200,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
        ]),
      );
}

/// Colonnes gauche/droite en alternance, sans hauteur imposée.
/// Commande en cours : photo, étape actuelle, « Suivre », puis 4 étapes.
class _OrderTracking extends StatefulWidget {
  final Map<String, dynamic> order;
  final VoidCallback onTrack;
  const _OrderTracking({required this.order, required this.onTrack});
  @override
  State<_OrderTracking> createState() => _OrderTrackingState();
}

class _OrderTrackingState extends State<_OrderTracking> with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    _wave.repeat();
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final waiting = o['status'] == 'pending';
    final step = _stepOf[o['status']] ?? 0;
    final items = <Map>[
      for (final so in (o['sub_orders'] is List ? o['sub_orders'] as List : const []))
        if (so is Map && so['status'] != 'cancelled')
          for (final it in (so['items'] is List ? so['items'] as List : const []))
            if (it is Map) it,
    ];
    final first = items.isEmpty ? null : items.first;
    final img = '${first?['product_image'] ?? ''}';
    final pname = '${first?['product_name'] ?? ''}';
    final more = items.length - 1;
    final steps = [waiting ? 'En attente' : 'Confirmée', 'Production', 'En route', 'Livrée'];
    final reduce = MediaQuery.of(context).disableAnimations;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 58,
              height: 58,
              child: Stack(fit: StackFit.expand, children: [
                const ColoredBox(color: _bg, child: Icon(GsIcons.package, size: 24, color: _faint)),
                if (img.isNotEmpty)
                  CachedNetworkImage(
                    cacheManager: AppImageCache.instance,
                    imageUrl: img,
                    memCacheWidth: 260,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const SizedBox.shrink(),
                  ),
              ]),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(steps[step], style: AppTheme.body(size: 19, weight: FontWeight.w700, color: _ink).copyWith(height: 1.25)),
              const SizedBox(height: 2),
              Text.raw(
                '${more > 0 ? '+$more · ' : ''}${pname.isNotEmpty ? pname : '${o['reference'] ?? ''}'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 14, color: _mute),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Material(
            color: _orange,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: widget.onTrack,
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 19),
                alignment: Alignment.center,
                child: Text('Suivre', style: AppTheme.body(size: 16, weight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 18),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var k = 0; k < steps.length; k++)
            Expanded(child: _step(k, steps[k], step: step, waiting: waiting, reduce: reduce)),
        ]),
      ]),
    );
  }

  Widget _step(int k, String label, {required int step, required bool waiting, required bool reduce}) {
    final reached = !waiting && k <= step;
    final current = k == step;
    final color = reached ? _green : const Color(0xFFE3E6EA);
    final dot = current && waiting ? _orange : color;
    Color lineOf(int i) => (!waiting && i <= step) ? _green : const Color(0xFFE3E6EA);
    return Column(children: [
      SizedBox(
        height: 24,
        width: double.infinity,
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          // traits vers les étapes voisines (la ligne passe derrière les ronds ; Row suit le sens arabe)
          Row(children: [
            Expanded(child: k > 0 ? Container(height: 3, color: lineOf(k)) : const SizedBox()),
            Expanded(child: k < 3 ? Container(height: 3, color: lineOf(k + 1)) : const SizedBox()),
          ]),
          if (current && !reduce)
            AnimatedBuilder(
              animation: _wave,
              builder: (_, __) => Transform.scale(
                scale: 1 + .9 * _wave.value,
                child: Opacity(
                  opacity: .45 * (1 - _wave.value),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: waiting ? _orange : _green),
                  ),
                ),
              ),
            ),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
            child: reached
                ? Icon(current && k == 2 ? GsIcons.truck : GsIcons.check, size: 14, color: Colors.white)
                : null,
          ),
        ]),
      ),
      const SizedBox(height: 7),
      Text(label, textAlign: TextAlign.center, maxLines: 2,
          style: AppTheme.body(size: 12.5, weight: current ? FontWeight.w700 : FontWeight.w400, color: current ? _ink : _mute)
              .copyWith(height: 1.2)),
    ]);
  }
}

/// Animation Lottie du bloc « Vendre sur GROSHOP ».
/// Fichier introuvable → icône boutique.
/// Flèche « suite », retournée en arabe.
class _Chevron extends StatelessWidget {
  final double size;
  final Color color;
  const _Chevron({this.size = 18, this.color = _mute});
  @override
  Widget build(BuildContext context) =>
      Icon(I18n.isRtl ? GsIcons.chevronLeft : GsIcons.chevronRight, size: size, color: color);
}

class _Spinner extends StatelessWidget {
  final double size;
  const _Spinner({this.size = 20});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: const CircularProgressIndicator(strokeWidth: 2, color: _orange),
      );
}

class _Badge extends StatelessWidget {
  final int count;
  const _Badge({required this.count});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        constraints: const BoxConstraints(minWidth: 17),
        height: 17,
        decoration: BoxDecoration(color: _badgeRed, borderRadius: BorderRadius.circular(9)),
        alignment: Alignment.center,
        child: Text.raw(count > 99 ? '99+' : '$count',
            style: AppTheme.body(size: 10, weight: FontWeight.w700, color: Colors.white).copyWith(height: 1)),
      );
}

/// Icône avec pastille rouge vif pleine (nombre blanc) en haut à droite ; rien si [count] = 0.
class _BadgeIcon extends StatelessWidget {
  final IconData icon;
  final int count;
  final double size;
  const _BadgeIcon({required this.icon, required this.count, this.size = 24});

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        Icon(icon, size: size, color: _ink),
        if (count > 0) PositionedDirectional(top: -6, end: -9, child: _Badge(count: count)),
      ]);
}
