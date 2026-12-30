import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/api/cart_api.dart';
import '../data/models/cart.dart';
import 'auth_provider.dart';

class CartState {
  final List<CartItem> items;
  final bool loading;
  const CartState({this.items = const [], this.loading = false});

  int get count => items.length;
  int get unitCount => items.fold(0, (n, i) => n + i.quantity);
}

class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() {
    // Connexion : on fusionne le panier invité dans celui du compte, puis on recharge.
    // Déconnexion : on repart d'un panier vide (panier invité).
    ref.listen(authProvider, (prev, next) async {
      if (next.isLoading) return;
      final was = prev?.valueOrNull?.isAuthenticated ?? false;
      final logged = next.valueOrNull?.isAuthenticated ?? false;
      if (logged && was && prev?.valueOrNull?.user?.id != next.valueOrNull?.user?.id) {
        // Autre compte : autre panier, et rien de l'ancien ne doit partir avec le nouveau.
        for (final t in _qty.values) { t.cancel(); }
        _qty.clear();
        state = const CartState(loading: true);
      }
      if (logged && !was) {
        final job = merged = () async {
          try { await _api.merge(); } catch (_) {}
          await refresh();
        }();
        await job;
      } else if (!logged && was) {
        state = const CartState();
        await refresh();
      } else if (logged) {
        await refresh();
      }
    });
    Future.microtask(refresh);
    return const CartState(loading: true);
  }

  /// Fini quand le panier invité est passé dans celui du compte (juste après une connexion).
  Future<void> merged = Future.value();

  final _qty = <String, Timer>{};
  CartApi get _api => ref.read(cartApiProvider);

  /// Marche pour un invité (cookie gs_guest_id) ET pour un connecté, comme le site.
  Future<void> refresh() async {
    if (ref.read(authProvider).valueOrNull?.isSupplier ?? false) { state = const CartState(); return; }
    state = CartState(items: state.items, loading: true);
    try {
      final me = ref.read(authProvider).valueOrNull?.user?.id;
      final items = await _api.list();
      if (ref.read(authProvider).valueOrNull?.user?.id != me) return; // compte changé pendant la lecture
      if (_qty.isNotEmpty) { state = CartState(items: state.items); return; }
      state = CartState(items: items);
    } catch (_) {
      state = CartState(items: state.items); // réseau coupé : le panier affiché reste là
    }
  }

  Future<bool> add(String productId, int quantity, {String? variantId, List<String>? variantIds}) async {
    final ok = await _api.add(productId, quantity, variantId: variantId, variantIds: variantIds);
    if (ok) await refresh();
    return ok;
  }

  Future<void> setQty(String itemId, int quantity) async {
    // optimiste
    state = CartState(items: [
      for (final i in state.items)
        if (i.id == itemId) i.withQuantity(quantity) else i,
    ]);
    // Plusieurs appuis de suite sur + / − : un seul envoi, avec la dernière quantité.
    _qty[itemId]?.cancel();
    _qty[itemId] = Timer(const Duration(milliseconds: 350), () async {
      _qty.remove(itemId);
      try { await _api.updateQty(itemId, quantity); } catch (_) {}
      if (_qty.isEmpty) await refresh(); // prix par quantité et livraison recalculés par le serveur
    });
  }

  Future<void> remove(String itemId) async {
    state = CartState(items: state.items.where((i) => i.id != itemId).toList());
    try { await _api.remove(itemId); } catch (_) { await refresh(); }
  }

  Future<void> clear() async {
    state = const CartState();
    try { await _api.clear(); } catch (_) { await refresh(); }
  }
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(CartNotifier.new);