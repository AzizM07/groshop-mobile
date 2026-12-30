import 'package:groshop/core/gs_icons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/dates.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import '../auth/ask_login.dart';
import '../../core/theme.dart';
import '../../data/api/api_client.dart' show dioProvider;
import '../../data/api/products_api.dart' show cartSuppliersFeedProvider, categoryFeedProvider;
import '../../data/models/cart.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';
import '../../data/models/product.dart';
import '../../widgets/endless_products.dart';
import '../../widgets/product_card.dart';
import '../checkout/checkout_screen.dart' show CheckoutLine;
import '../../widgets/neutral_refresh.dart';

const _orange = Color(0xFFFF7A2B);
const _ink = Color(0xFF1A1A1A);
const _mute = Color(0xFF7A7A7A);
const _faint = Color(0xFFA0A0A0);
const _line = Color(0xFFEDEDED);
const _soft = Color(0xFFFFF0E8);
const _greenText = Color(0xFF0E9F6E);
const _grey = Color(0xFFF4F5F7);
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

  // « Vous aimerez aussi » : ce qui était dans le panier à l'ouverture. Un produit ajouté d'ici ne disparaît pas sous le doigt.
  Set<String>? _inCart;
  String _slugs = '';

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
  Future<void> _goToCheckout(List<CartItem> items) async {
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
      final picked = items.where((it) => _selected.contains(it.id)).toList();
      if (!await askLogin(context, reason: 'order')) return;
      await Future<void>.delayed(Duration.zero); // laisse le panier commencer la fusion
      await ref.read(cartProvider.notifier).merged;
      if (!mounted) return;
      // Une ligne réunie avec celle du compte change d'identifiant : même produit, même variante
      bool same(CartItem a) => picked.any((b) => a.id == b.id || (a.productId == b.productId && a.variantName == b.variantName));
      final now = ref.read(cartProvider).items.where(same).toList();
      setState(() {
        _selected
          ..clear()
          ..addAll(now.map((i) => i.id));
        _known.addAll(ref.read(cartProvider).items.map((i) => i.id));
      });
      if (now.isNotEmpty) return _goToCheckout(now);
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
        onLogin: () => askLogin(context, reason: 'cart'),
        onSignup: () => context.push('/signup'),
        onDiscover: () => context.go('/'),
      );
    }
    if (cart.loading && cart.items.isEmpty) {
      return const Scaffold(backgroundColor: _bg, body: Center(child: CircularProgressIndicator(color: _orange)));
    }
    if (cart.items.isEmpty) {
      _inCart = null;
      return _EmptyCart(
        isGuest: false,
        onLogin: () => askLogin(context, reason: 'cart'),
        onSignup: () => context.push('/signup'),
        onDiscover: () => context.go('/'),
      );
    }

    _syncSelection(cart.items);
    if (_inCart == null) {
      _inCart = {for (final i in cart.items) i.productId};
      _slugs = {for (final i in cart.items) if ((i.supplier?.slug ?? '').isNotEmpty) i.supplier!.slug!}.take(3).join(',');
    }
    final same = ref.watch(cartSuppliersFeedProvider(_slugs)), forYou = ref.watch(categoryFeedProvider(null));

    // groupe par fournisseur
    final groups = <String, List<CartItem>>{};
    for (final it in cart.items) {
      groups.putIfAbsent(it.supplier?.id ?? 'unknown', () => []).add(it);
    }

    final picked = cart.items.where((it) => _selected.contains(it.id)).toList();
    final ship = CartShipping.of(picked);
    final allSelected = picked.length == cart.items.length;

    return Scaffold(
      backgroundColor: _grey,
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
              child: EndlessView(
                feeds: [same, forYou],
                bottom: 16,
                slivers: (_) => [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                    sliver: SliverList.list(children: [
                      if (isGuestUser) _guestBand() else _addressLine(),
                      for (final e in groups.entries) _supplierGroup(e.value, ship),
                    ]),
                  ),
                  ..._alsoLike(_moreFor(same.items, forYou.items, _inCart!)),
                ],
              ),
            ),
          ),
          _actionBar(picked, ship, allSelected, cart.items),
        ]),
      ),
    );
  }

  Widget _titleBar(int n) => Container(
        decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: _line))),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 4, 0),
        height: 52,
        child: Row(children: [
          Expanded(
            child: Text('Panier ($n)', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 19, weight: FontWeight.w600, color: _ink)),
          ),
          TextButton.icon(
            onPressed: _confirmClear,
            style: TextButton.styleFrom(foregroundColor: _mute, padding: const EdgeInsets.symmetric(horizontal: 10)),
            icon: const Icon(GsIcons.trash2, size: 16, color: _mute),
            label: Text('Vider', maxLines: 1, style: AppTheme.body(size: 12.5, color: _mute)),
          ),
        ]),
      );

  Widget _guestBand() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
        child: Row(children: [
          const CircleAvatar(radius: 17, backgroundColor: _soft, child: Icon(GsIcons.user, size: 17, color: _orange)),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Connectez-vous pour sauvegarder votre panier et commander plus vite.',
                style: AppTheme.body(size: 12, color: const Color(0xFF374151)).copyWith(height: 1.4)),
          ),
          TextButton(
            onPressed: () => askLogin(context, reason: 'cart'),
            child: Text('Se connecter', style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: _orange)),
          ),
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 9),
        child: Row(children: [
        const Icon(GsIcons.mapPin, size: 14, color: _mute),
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
        const Icon(GsIcons.chevronRight, size: 16, color: _faint),
      ])),
    );
  }

  Widget _supplierGroup(List<CartItem> items, CartShipping ship) {
    final sup = items.first.supplier;
    final ids = items.map((i) => i.id).toList();
    final all = ids.every(_selected.contains);
    final shop = ship.shops[CartShipping.keyOf(items.first)];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
      child: Column(children: [
        // PANIER_LIENS_V101 : toute la ligne ouvre la page du fournisseur
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: (sup?.slug ?? '').isNotEmpty ? () => context.push('/fournisseur/${sup!.slug}') : null,
          child: Row(children: [
            _checkTap(all, 22, () => setState(() => all ? ids.forEach(_selected.remove) : _selected.addAll(ids)),
                const EdgeInsetsDirectional.fromSTEB(14, 12, 10, 12)),
            Flexible(
                child: Text.raw(sup?.name ?? tr('Fournisseur'),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink))),
            const SizedBox(width: 3),
            const Icon(GsIcons.chevronRight, size: 15, color: _faint),
            const SizedBox(width: 14),
          ]),
        ),
        for (final it in items) ...[
          const Divider(height: 1, thickness: 1, indent: 14, endIndent: 14, color: Color(0xFFF2F2F2)),
          _row(it),
        ],
        const Divider(height: 1, thickness: 1, color: _line),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text('Sous-total', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 12.5, color: _mute))),
              Text('${_fmt(shop?.subtotal ?? 0)} TND', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink)),
            ]),
            if (ship.known && shop != null) ...[
              const SizedBox(height: 7),
              Row(children: [
                const Icon(GsIcons.truck, size: 13, color: _mute),
                const SizedBox(width: 5),
                Expanded(
                    child: Text(shop.usesForfait ? 'Livraison · forfait boutique' : 'Livraison',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12.5, color: _mute))),
                Text(shop.total > 0 ? '${_fmt(shop.total)} TND' : 'Offerte',
                    style: AppTheme.body(size: 13, weight: FontWeight.w600, color: shop.total > 0 ? _ink : _greenText)),
              ]),
              if (shop.usesForfait && shop.own > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text('Forfait ${shop.forfait > 0 ? '${_fmt(shop.forfait)} TND' : tr('offert')} + ${_fmt(shop.own)} TND de frais produit',
                      style: AppTheme.body(size: 11.5, color: _faint)),
                ),
              if (shop.remaining > 0)
                Container(
                  margin: const EdgeInsets.only(top: 7),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(99)),
                  child: Text('Offert dès ${_fmt(shop.freeOver!)} TND · encore ${_fmt(shop.remaining)} TND',
                      style: AppTheme.body(size: 11.5, color: _orange)),
                ),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _row(CartItem it) {
    final sel = _selected.contains(it.id);
    final unit = (it.unit ?? '').trim().isEmpty ? 'pièce' : it.unit!;
    final notifier = ref.read(cartProvider.notifier);
    final can = it.quantity > it.moq;
    final small = MediaQuery.sizeOf(context).width < 350; // petits téléphones : plus de place au texte
    return InkWell(
      onTap: () => context.push('/produit/${it.productId}'),
      child: Row(children: [
        _checkTap(sel, 20, () => setState(() => sel ? _selected.remove(it.id) : _selected.add(it.id)),
            EdgeInsetsDirectional.fromSTEB(small ? 8 : 14, 24, small ? 6 : 10, 24)),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: small ? 58 : 76, height: small ? 58 : 76,
            child: (it.imageUrl ?? '').isNotEmpty
                ? CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: it.imageUrl!, fit: BoxFit.cover, memCacheWidth: 230,
                    errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF6F6F6)))
                : const ColoredBox(color: Color(0xFFF6F6F6), child: Icon(GsIcons.package, color: _faint)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.raw(it.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 13.5, weight: FontWeight.w500, color: _ink).copyWith(height: 1.3)),
              if ((it.variantName ?? '').isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text.raw(it.variantName!, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 12, color: _faint))),
              const SizedBox(height: 6),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 5, children: [
                Text('${_fmt(it.lineTotal)} TND', style: AppTheme.body(size: 15.5, weight: FontWeight.w700, color: _orange)),
                if (it.oldPrice > it.unitPrice)
                  Text(_fmt(it.oldPrice),
                      style: AppTheme.body(size: 11, color: const Color(0xFFBBBBBB)).copyWith(decoration: TextDecoration.lineThrough)),
              ]),
              Text('${_fmt(it.unitPrice)} / $unit${it.quantity <= it.moq ? ' · MOQ ${it.moq}' : ''}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 11, color: _faint)),
              if (it.deliveryDays != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(children: [
                    const Icon(GsIcons.truck, size: 12, color: _greenText),
                    const SizedBox(width: 4),
                    Flexible(
                        child: Text('Livré le ${shortDate(DateTime.now().add(Duration(days: it.deliveryDays!)))}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 11, color: _greenText))),
                  ]),
                ),
              if (it.shipping != null)
                Text(
                    it.usesStoreForfait
                        ? 'Livraison : forfait boutique'
                        : it.shipping! > 0
                            ? 'Livraison + ${_fmt(it.shipping!)} TND'
                            : 'Livraison offerte',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 11, color: it.usesStoreForfait || it.shipping! > 0 ? _mute : _greenText)),
            ]),
          ),
        ),
        const SizedBox(width: 6),
        // Quantité, et supprimer juste dessous
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: small ? 6 : 12),
            child: Column(children: [
              Container(
                decoration: BoxDecoration(border: Border.all(color: _line), borderRadius: BorderRadius.circular(22)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _stepBtn(GsIcons.minus, small, can, () => notifier.setQty(it.id, it.quantity - 1), 'Diminuer'),
                  SizedBox(
                    width: small ? 22 : 28,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${it.quantity}', style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _ink)),
                    ),
                  ),
                  _stepBtn(GsIcons.plus, small, true, () => notifier.setQty(it.id, it.quantity + 1), 'Augmenter'),
                ]),
              ),
              IconButton(
                tooltip: tr('Retirer du panier'),
                visualDensity: VisualDensity.compact,
                onPressed: () => notifier.remove(it.id),
                icon: const Icon(GsIcons.trash2, size: 16, color: Color(0xFFB9BCC2)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _actionBar(List<CartItem> picked, CartShipping ship, bool all, List<CartItem> items) {
    final n = picked.length;
    final units = picked.fold<int>(0, (s, i) => s + i.quantity);
    final savings = picked.fold<double>(0, (s, i) => s + i.lineSavings);
    final total = picked.fold<double>(0, (s, i) => s + i.lineTotal) + (ship.known ? ship.total : 0);
    return Container(
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: _line))),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      child: Column(children: [
        // Ligne 1 : tout cocher · économies · livraison
        Row(children: [
          GestureDetector(
            onTap: () => setState(() => all ? _selected.clear() : _selected.addAll(items.map((i) => i.id))),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _check(all, 20),
                const SizedBox(width: 7),
                Text('Tout', maxLines: 1, style: AppTheme.body(size: 12.5, color: _ink)),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, children: [
              if (savings > 0)
                Text.raw('− ${_fmt(savings)} TND', style: AppTheme.body(size: 11.5, weight: FontWeight.w600, color: _red)),
              if (n > 0)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(GsIcons.truck, size: 13, color: !ship.known ? _mute : ship.total > 0 ? _ink : _greenText),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                        !ship.known
                            ? 'Livraison calculée à la commande'
                            : ship.total > 0
                                ? 'Livraison ${_fmt(ship.total)} TND'
                                : 'Livraison offerte',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 11.5, color: !ship.known ? _mute : ship.total > 0 ? _ink : _greenText)),
                  ),
                ]),
            ]),
          ),
        ]),
        const SizedBox(height: 6),
        // Ligne 2 : total + Commander
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total · $units articles · TVA incluse', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 11.5, color: _mute)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text.rich(
                    TextSpan(text: _fmt(total), style: AppTheme.body(size: 18, weight: FontWeight.w700, color: _ink), children: [
                      TextSpan(text: ' TND', style: AppTheme.body(size: 12, color: _mute)),
                    ]),
                    maxLines: 1),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: n == 0 ? null : () => _goToCheckout(items),
            style: FilledButton.styleFrom(
              backgroundColor: _orange,
              disabledBackgroundColor: const Color(0xFFDDDDDD),
              minimumSize: const Size(0, 46),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Commander ($n)', maxLines: 1, style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: Colors.white)),
              const SizedBox(width: 6),
              const Icon(GsIcons.arrowRight, size: 16, color: Colors.white),
            ]),
          ),
        ]),
      ]),
    );
  }

  Widget _checkTap(bool on, double size, VoidCallback tap, EdgeInsetsGeometry pad) => GestureDetector(
      onTap: tap, behavior: HitTestBehavior.opaque, child: Padding(padding: pad, child: _check(on, size)));

  Widget _check(bool on, double size) => Container(
        width: size, height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? _orange : Colors.transparent,
            border: Border.all(color: on ? _orange : const Color(0xFFCCCCCC), width: 2)),
        child: on ? Icon(GsIcons.check, size: size * 0.6, color: Colors.white) : null,
      );

  Widget _stepBtn(IconData i, bool small, bool on, VoidCallback tap, String label) => Semantics(
        button: true,
        label: tr(label),
        child: InkWell(
          onTap: on ? tap : null,
          customBorder: const CircleBorder(),
          child: SizedBox(width: small ? 26 : 31, height: 32, child: Icon(i, size: 14, color: on ? _ink : const Color(0xFFDDDDDD))),
        ),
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
            const Icon(GsIcons.trash2, size: 28, color: _ink),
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

/// Sans doublon, et sans ce qui est déjà dans le panier.
List<Product> _moreFor(List<Product> same, List<Product> forYou, Set<String> skip) {
  final seen = {...skip};
  return [for (final p in same.followedBy(forYou)) if (seen.add(p.id)) p];
}

/// Titre et grille « Vous aimerez aussi », construite au fil du défilement.
List<Widget> _alsoLike(List<Product> products) => [
      if (products.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
            child: Text('Vous aimerez aussi', style: AppTheme.body(size: 16, weight: FontWeight.w600, color: _ink)),
          ),
        ),
        ProductGridSliver(
          items: products,
          gap: 8,
          rowGap: 8,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          card: (p) => ProductCard(product: p),
        ),
      ],
    ];

// ═══════════════════════ Panier vide (comme le web) ═══════════════════════
/// • Invité : animation, « Votre panier est vide », message de connexion,
///   boutons « Se connecter » + « Créer un compte ».
/// • Connecté sans article : même écran avec « Découvrir les produits ».
/// • En dessous : « Vous aimerez aussi » — même provider que l'accueil
///   (categoryFeedProvider), sans fin : la suite se charge avant d'arriver au bout.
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
    final forYou = ref.watch(categoryFeedProvider(null));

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
              child: EndlessView(
              feeds: [forYou],
              slivers: (_) => [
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
                          child: const Icon(GsIcons.shoppingCart, size: 42, color: _orange),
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

                ..._alsoLike(forYou.items),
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