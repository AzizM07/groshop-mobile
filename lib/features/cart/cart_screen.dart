import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import '../../core/theme.dart';
import '../../data/api/api_client.dart' show dioProvider;
import '../../data/api/products_api.dart' show recommendedProvider;
import '../../data/models/cart.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';
import '../../widgets/product_card.dart';
import '../checkout/checkout_screen.dart' show CheckoutLine;
import '../../widgets/neutral_refresh.dart';

const _orange = Color(0xFFFF7F02);
const _ink = Color(0xFF1A1A1A);
const _mute = Color(0xFF7A7A7A);
const _faint = Color(0xFFA0A0A0);
const _line = Color(0xFFEDEDED);
const _soft = Color(0xFFFFF0E8);
const _green = Color(0xFF05C46B);
const _red = Color(0xFFDC2626);
const _bg = Colors.white;

/// Animation du panier vide (même fichier que le web : « Add to basket.json »).
/// ⚠️ À copier dans assets/lottie/ SANS espaces dans le nom, et à déclarer
/// dans pubspec.yaml (tes Lottie y sont listés un par un).
const _basketLottie = 'assets/lottie/add_to_basket.json';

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

/// Adresse de livraison affichée en haut du panier (défaut, sinon la 1re).
/// null = aucune adresse enregistrée (ou erreur) → « Ajouter une adresse ».
final _deliveryAddressProvider = FutureProvider.autoDispose<String?>((ref) async {
  try {
    final r = await ref.read(dioProvider).get('/auth/addresses/');
    final d = r.data;
    final list = (d is List ? d : (d is Map ? (d['results'] ?? const []) : const []));
    final maps = (list as List).whereType<Map>().toList();
    if (maps.isEmpty) return null;
    final a = maps.firstWhere((m) => m['is_default'] == true, orElse: () => maps.first);
    final city = (a['city'] ?? '').toString().trim();
    final region = (a['region'] ?? '').toString().trim();
    if (city.isEmpty && region.isEmpty) return null;
    if (city.isEmpty || city.toLowerCase() == region.toLowerCase()) return region.isEmpty ? city : region;
    return region.isEmpty ? city : '$city, $region';
  } catch (_) {
    return null;
  }
});

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});
  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  // static : la sélection survit si l'écran est reconstruit (changement d'onglet, de compte…) ;
  // « Tout » décoché + ajout d'un produit ne recoche donc PAS les anciens articles.
  static final Set<String> _selected = {};
  static final Set<String> _known = {};

  void _syncSelection(List<CartItem> items) {
    // Les nouveaux articles sont sélectionnés par défaut ; ceux que
    // l'utilisateur a décochés restent décochés (« Tout » décoche vraiment tout).
    final ids = items.map((i) => i.id).toSet();
    _selected.removeWhere((id) => !ids.contains(id));
    _known.removeWhere((id) => !ids.contains(id));
    for (final id in ids) {
      if (_known.add(id)) _selected.add(id);
    }
  }

  /// Envoie SEULEMENT les articles cochés vers l'écran de commande.
  /// cart_item_id est transmis pour garder devis / perso / prix négocié.
  void _goToCheckout(List<CartItem> items) {
    final lines = items
        .where((it) => _selected.contains(it.id))
        .map((it) => CheckoutLine(
              cartItemId: it.id,
              productId: it.productId.toString(),
              quantity: it.quantity,
            ))
        .toList();
    if (lines.isEmpty) return;
    // Invité : il se connecte d'abord ; son panier est fusionné au login.
    if (!(ref.read(authProvider).valueOrNull?.isAuthenticated ?? false)) {
      context.push('/login');
      return;
    }
    context.push('/checkout', extra: lines);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider).valueOrNull;
    final cart = ref.watch(cartProvider);

    // Invité → même écran que le web (animation + Se connecter / Créer un compte).
    final isGuestUser = auth == null || !auth.isAuthenticated;
    if (isGuestUser && cart.items.isEmpty && !cart.loading) {
      return _EmptyCart(
        isGuest: true,
        onLogin: () => context.push('/login'),
        onSignup: () => context.push('/signup'),
        onDiscover: () => context.go('/'),
      );
    }
    if (cart.loading && cart.items.isEmpty) {
      return const Scaffold(backgroundColor: _bg, body: Center(child: CircularProgressIndicator(color: _orange)));
    }
    if (cart.items.isEmpty) {
      return _EmptyCart(
        isGuest: false,
        onLogin: () => context.push('/login'),
        onSignup: () => context.push('/signup'),
        onDiscover: () => context.go('/'),
      );
    }

    _syncSelection(cart.items);

    // groupe par fournisseur
    final groups = <String, List<CartItem>>{};
    for (final it in cart.items) {
      groups.putIfAbsent(it.supplier?.id ?? 'unknown', () => []).add(it);
    }

    double total = 0, savings = 0;
    int selCount = 0;
    for (final it in cart.items) {
      if (!_selected.contains(it.id)) continue;
      total += it.lineTotal;
      savings += it.lineSavings;
      selCount++;
    }
    final allSelected = _selected.length == cart.items.length;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          _titleBar(cart.items.length),
          Expanded(
            child: NeutralRefresh(
              onRefresh: () {
                ref.invalidate(_deliveryAddressProvider);
                return ref.read(cartProvider.notifier).refresh();
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                children: [
                  _selectAll(allSelected, cart.items),
                  ...groups.entries.map((e) => _supplierGroup(e.value)),
                ],
              ),
            ),
          ),
          _actionBar(total, savings, selCount, allSelected, cart.items),
        ]),
      ),
    );
  }

  Widget _titleBar(int n) => Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('Panier ($n)', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 20, weight: FontWeight.w600, color: _ink)),
            ),
            GestureDetector(
              onTap: () => _confirmClear(),
              behavior: HitTestBehavior.opaque,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.delete_outline, size: 16, color: _mute),
                const SizedBox(width: 4),
                Text('Vider', maxLines: 1, style: AppTheme.body(size: 12.5, color: _mute)),
              ]),
            ),
          ]),
          const SizedBox(height: 2),
          _addressLine(),
        ]),
      );

  /// Petite ligne « Livrer à … » → ouvre les adresses de livraison.
  Widget _addressLine() {
    final addr = ref.watch(_deliveryAddressProvider);
    final label = addr.when(
      data: (v) => v,
      loading: () => null,
      error: (_, __) => null,
    );
    final loading = addr.isLoading;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        await context.push('/dashboard/addresses');
        if (mounted) ref.invalidate(_deliveryAddressProvider);
      },
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.location_on_outlined, size: 14, color: _mute),
        const SizedBox(width: 4),
        Flexible(
          child: loading
              ? Text('Adresse de livraison', maxLines: 1, style: AppTheme.body(size: 12.5, color: _faint))
              : label == null
                  ? Text('Ajouter une adresse de livraison', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 12.5, weight: FontWeight.w500, color: _ink))
                  : Text.rich(
                      TextSpan(text: 'Livrer à ', style: AppTheme.body(size: 12.5, color: _mute), children: [
                        TextSpan(text: label, style: AppTheme.body(size: 12.5, weight: FontWeight.w600, color: _ink)),
                      ]),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 2),
        const Icon(Icons.chevron_right_rounded, size: 16, color: _faint),
      ]),
    );
  }

  Widget _selectAll(bool all, List<CartItem> items) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 4, 0, 2),
        child: GestureDetector(
          onTap: () => setState(() => all ? _selected.clear() : _selected.addAll(items.map((i) => i.id))),
          behavior: HitTestBehavior.opaque,
          child: Row(children: [
            _check(all, 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text('Tout sélectionner', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 13, weight: FontWeight.w500, color: _ink)),
            ),
          ]),
        ),
      );

  Widget _supplierGroup(List<CartItem> items) {
    final sup = items.first.supplier;
    final ids = items.map((i) => i.id).toList();
    final all = ids.every(_selected.contains);
    return Container(
      margin: const EdgeInsets.only(top: 4),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFF1F1F1)))),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          // PANIER_LIENS_V101 : toute la ligne ouvre la page du fournisseur
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: (sup?.slug ?? '').isNotEmpty ? () => context.push('/fournisseur/${sup!.slug}') : null,
            child: Row(children: [
            GestureDetector(
              onTap: () => setState(() => all ? ids.forEach(_selected.remove) : _selected.addAll(ids)),
              child: _check(all, 22)),
            const SizedBox(width: 10),
            // Logo de la boutique s'il existe, sinon simple icône boutique noire (sans fond).
            (sup?.logoUrl != null && sup!.logoUrl!.isNotEmpty)
                ? Container(width: 30, height: 30,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle,
                        border: Border.all(color: _line)),
                    clipBehavior: Clip.antiAlias,
                    child: CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: sup.logoUrl!, fit: BoxFit.contain,
                        placeholder: (_, __) => const SizedBox.shrink(),
                        errorWidget: (_, __, ___) =>
                            const Icon(Icons.storefront_outlined, size: 16, color: _ink)))
                : const SizedBox(width: 30, height: 30,
                    child: Icon(Icons.storefront_outlined, size: 22, color: _ink)),
            const SizedBox(width: 8),
            Flexible(child: Text(sup?.name ?? 'Fournisseur', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink))),
            const Icon(Icons.chevron_right, size: 15, color: _faint),
          ]),
          ),
        ),
        ...items.map((it) => Column(children: [
          _row(it),
        ])),
      ]),
    );
  }

  Widget _row(CartItem it) {
    final sel = _selected.contains(it.id);
    final unit = (it.unit ?? '').trim().isEmpty ? 'pièce' : it.unit!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/produit/${it.productId}'),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        GestureDetector(
            onTap: () => setState(() => sel ? _selected.remove(it.id) : _selected.add(it.id)),
            behavior: HitTestBehavior.opaque,
            child: Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: _check(sel, 20))),
        GestureDetector(
          onTap: () => context.push('/produit/${it.productId}'),
          child: ClipRRect(borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 88, height: 88,
              child: (it.imageUrl != null && it.imageUrl!.isNotEmpty)
                  ? CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: it.imageUrl!, fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF6F6F6)))
                  : const ColoredBox(color: Color(0xFFF6F6F6), child: Icon(Icons.inventory_2_outlined, color: _faint)))),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(it.name, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: AppTheme.body(size: 13.5, weight: FontWeight.w500, color: _ink).copyWith(height: 1.25)),
          if (it.variantName != null) Padding(padding: const EdgeInsets.only(top: 2),
              child: Text(it.variantName!, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 12, color: _faint))),
          const SizedBox(height: 4),

          // ── Prix à gauche, quantité à droite (même ligne) ──
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${_fmt(it.lineTotal)} TND', maxLines: 1,
                      style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink)),
                  if (it.oldPrice > it.unitPrice) Padding(padding: const EdgeInsetsDirectional.only(start: 5, bottom: 1),
                      child: Text(_fmt(it.oldPrice), maxLines: 1,
                          style: AppTheme.body(size: 11, color: const Color(0xFFBBBBBB)).copyWith(decoration: TextDecoration.lineThrough))),
                ]),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: Container(
              decoration: BoxDecoration(border: Border.all(color: _line), borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _stepBtn(Icons.remove, it.quantity > it.moq, () => ref.read(cartProvider.notifier).setQty(it.id, it.quantity - 1)),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 22, maxWidth: 40),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('${it.quantity}', maxLines: 1, textAlign: TextAlign.center,
                        style: AppTheme.body(size: 13.5, weight: FontWeight.w600, color: _ink)),
                  ),
                ),
                _stepBtn(Icons.add, true, () => ref.read(cartProvider.notifier).setQty(it.id, it.quantity + 1)),
              ]),
            ),
            ),
          ]),
          Text('${_fmt(it.unitPrice)} / $unit${it.quantity <= it.moq ? ' · MOQ ${it.moq}' : ''}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: AppTheme.body(size: 11, color: _faint)),
          const SizedBox(height: 2),

          // ── Livraison à gauche, corbeille à droite ──
          Row(children: [
            const Icon(Icons.local_shipping_outlined, size: 13, color: _green),
            const SizedBox(width: 5),
            Expanded(
              child: Text('Livraison sous ${it.deliveryDays ?? '2–5'} jours',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 11.5, color: _green)),
            ),
            GestureDetector(
                onTap: () => ref.read(cartProvider.notifier).remove(it.id),
                behavior: HitTestBehavior.opaque,
                child: const Padding(padding: EdgeInsetsDirectional.fromSTEB(10, 2, 2, 2),
                    child: Icon(Icons.delete_outline, size: 18, color: Color(0xFFB5B5B5)))),
          ]),
        ])),
      ]),
      ),
    );
  }

  Widget _actionBar(double total, double savings, int selCount, bool all, List<CartItem> items) => Container(
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: _line))),
        child: SafeArea(top: false, child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            GestureDetector(
              onTap: () => setState(() => all ? _selected.clear() : _selected.addAll(items.map((i) => i.id))),
              behavior: HitTestBehavior.opaque,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _check(all, 20),
                const SizedBox(width: 7),
                Text('Tout', maxLines: 1, style: AppTheme.body(size: 12.5, color: _ink)),
              ])),
            const SizedBox(width: 8),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              if (savings > 0)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text('Économie ${_fmt(savings)} TND', maxLines: 1,
                      style: AppTheme.body(size: 10.5, weight: FontWeight.w600, color: _orange)),
                ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text.rich(TextSpan(text: _fmt(total), style: AppTheme.body(size: 17, weight: FontWeight.w700, color: _ink),
                    children: [TextSpan(text: ' TND', style: AppTheme.body(size: 12, color: _mute))]), maxLines: 1),
              ),
            ])),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
              child: GestureDetector(
                onTap: selCount == 0 ? null : () => _goToCheckout(items),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(color: selCount == 0 ? const Color(0xFFDDDDDD) : _orange, borderRadius: BorderRadius.circular(26)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: Text('Commander ($selCount)', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 14, weight: FontWeight.w600, color: Colors.white)),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.arrow_forward, size: 16, color: Colors.white),
                  ]),
                ),
              ),
            ),
          ]),
        )),
      );

  Widget _check(bool on, double size) => Container(
        width: size, height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? _orange : Colors.transparent,
            border: Border.all(color: on ? _orange : const Color(0xFFCCCCCC), width: 2)),
        child: on ? Icon(Icons.check, size: size * 0.6, color: Colors.white) : null,
      );

  Widget _stepBtn(IconData i, bool on, VoidCallback tap) => InkWell(
        onTap: on ? tap : null,
        customBorder: const CircleBorder(),
        child: SizedBox(width: 28, height: 28, child: Icon(i, size: 14, color: on ? _ink : const Color(0xFFDDDDDD))),
      );

  void _confirmClear() {
    final n = ref.read(cartProvider).items.length;
    showDialog(
      context: context,
      barrierColor: const Color(0x66000000),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.delete_outline_rounded, size: 28, color: _ink),
            const SizedBox(height: 14),
            Text('Vider le panier ?', textAlign: TextAlign.center,
                style: AppTheme.body(size: 17, weight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 6),
            Text(n > 1 ? 'Les $n articles seront retirés de votre panier.' : 'L\'article sera retiré de votre panier.',
                textAlign: TextAlign.center,
                style: AppTheme.body(size: 13.5, color: _mute).copyWith(height: 1.4)),
            const SizedBox(height: 22),
            Row(children: [
              Expanded(child: _dialogBtn('Annuler', filled: false, onTap: () => Navigator.pop(ctx))),
              const SizedBox(width: 10),
              Expanded(child: _dialogBtn('Vider', filled: true, onTap: () {
                ref.read(cartProvider.notifier).clear();
                Navigator.pop(ctx);
              })),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _dialogBtn(String label, {required bool filled, required VoidCallback onTap}) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled ? _red : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: filled ? null : Border.all(color: const Color(0xFFE3E3E3)),
          ),
          child: Text(label,
              style: AppTheme.body(size: 14, weight: FontWeight.w600, color: filled ? Colors.white : _ink)),
        ),
      );
}

// ═══════════════════════ Panier vide (comme le web) ═══════════════════════
/// • Invité : animation, « Votre panier est vide », message de connexion,
///   boutons « Se connecter » + « Créer un compte ».
/// • Connecté sans article : même écran avec « Découvrir les produits ».
/// • En dessous : « Vous aimerez aussi » — même provider que l'accueil
///   (recommendedProvider), donc affichage instantané si l'accueil est chargé.
class _EmptyCart extends ConsumerWidget {
  final bool isGuest;
  final VoidCallback onLogin;
  final VoidCallback onSignup;
  final VoidCallback onDiscover;
  const _EmptyCart({
    required this.isGuest,
    required this.onLogin,
    required this.onSignup,
    required this.onDiscover,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reco = ref.watch(recommendedProvider);
    final products = reco.valueOrNull ?? const [];

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          // Barre titre
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: _line)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Text('Panier', style: AppTheme.body(size: 20, weight: FontWeight.w600, color: _ink)),
          ),
          Expanded(
            child: NeutralRefresh(
              onRefresh: () => ref.read(cartProvider.notifier).refresh(),
              child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(bottom: BorderSide(color: _line)),
                  ),
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                  child: Column(children: [
                    // Animation Lottie du panier
                    SizedBox(
                      width: 160,
                      height: 160,
                      child: Lottie.asset(
                        _basketLottie,
                        repeat: true,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Container(
                          margin: const EdgeInsets.all(32),
                          decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(26)),
                          child: const Icon(Icons.shopping_cart_outlined, size: 42, color: _orange),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('Votre panier est vide',
                        textAlign: TextAlign.center,
                        style: AppTheme.body(size: 19, weight: FontWeight.w700, color: _ink)),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: Text(
                        isGuest
                            ? 'Connectez-vous pour retrouver les articles enregistrés sur votre compte.'
                            : 'Parcourez les offres de nos fournisseurs et ajoutez vos premiers articles.',
                        textAlign: TextAlign.center,
                        style: AppTheme.body(size: 13, color: _mute).copyWith(height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 22),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: isGuest
                            ? [
                                _PillButton(label: 'Se connecter', onTap: onLogin),
                                const SizedBox(height: 10),
                                _PillButton(label: 'Créer un compte', onTap: onSignup, outline: true),
                              ]
                            : [
                                _PillButton(label: 'Découvrir les produits', onTap: onDiscover),
                              ],
                      ),
                    ),
                  ]),
                ),
                ),

                // ── « Vous aimerez aussi » ──
                if (products.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
                      child: Text('Vous aimerez aussi',
                          style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink)),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                    sliver: SliverMasonryGrid.count(
                      crossAxisCount: 2,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childCount: products.length,
                      itemBuilder: (_, i) => ProductCard(product: products[i]),
                    ),
                  ),
                ] else if (reco.isLoading)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator(color: _orange)),
                    ),
                  ),
              ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Bouton pilule 48 px (plein orange ou contour gris), comme primaryBtn / outlineBtn du web.
class _PillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool outline;
  const _PillButton({required this.label, required this.onTap, this.outline = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: outline
          ? OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: _ink,
                side: const BorderSide(color: Color(0xFFD1D5DB)),
                shape: const StadiumBorder(),
              ),
              child: Text(label, style: AppTheme.body(size: 15, weight: FontWeight.w600, color: _ink)),
            )
          : ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: const StadiumBorder(),
              ),
              child: Text(label, style: AppTheme.body(size: 15, weight: FontWeight.w600, color: Colors.white)),
            ),
    );
  }
}