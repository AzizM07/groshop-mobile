"""GROSHOP mobile v83 : panier invité visible, connexion instantanée, fiche produit instantanée.
À lancer UNE fois depuis la racine du projet : python patch_fast.py
Chaque étape cherche son code précis ; si elle ne le trouve pas, elle n'écrit RIEN pour ce fichier."""
from pathlib import Path

root = Path('.')


def load(rel):
    p = root / rel
    if not p.exists():
        print(f'  ! {rel} introuvable, ignoré')
        return None, p
    return p.read_text(encoding='utf-8'), p


def save(p, t, label):
    p.write_text(t, encoding='utf-8', newline='\n')
    print(f'  + {label}')


def region(text, start, end, new):
    i = text.find(start)
    if i < 0:
        return None
    j = text.find(end, i + len(start))
    if j < 0:
        return None
    return text[:i] + new + text[j:]


def swap(rel, label, marker, edits):
    """edits = [(ancien, nouveau)]. Tout ou rien par fichier ; `marker` présent = déjà fait."""
    t, p = load(rel)
    if t is None:
        return
    if marker in t:
        print(f'  = {label} (déjà fait)')
        return
    for old, new in edits:
        if old not in t:
            print(f'  ! {label} : code attendu introuvable, fichier non modifié')
            return
        t = t.replace(old, new, 1)
    save(p, t, label)


# ───────────── 1) PANIER : l'API sait fusionner le panier invité ─────────────
swap('lib/data/api/cart_api.dart', 'cart_api : merge()', 'cart/merge/', [
    ("  Future<void> clear() => _dio.delete('/cart/clear/');",
     "  Future<void> clear() => _dio.delete('/cart/clear/');\n\n"
     "  /// Au login : le panier invité (cookie) est fusionné dans celui du compte.\n"
     "  Future<void> merge() => _dio.post('/cart/merge/');"),
])

# ───────────── 2) PANIER : marche aussi pour un invité (comme le web) ─────────────
t, p = load('lib/state/cart_provider.dart')
if t is not None:
    if 'merge()' in t:
        print('  = cart_provider (déjà fait)')
    else:
        new = '''  @override
  CartState build() {
    // Connexion : on fusionne le panier invité dans celui du compte, puis on recharge.
    // Déconnexion : on repart d'un panier vide (panier invité).
    ref.listen(authProvider, (prev, next) async {
      if (next.isLoading) return;
      final was = prev?.valueOrNull?.isAuthenticated ?? false;
      final logged = next.valueOrNull?.isAuthenticated ?? false;
      if (logged && !was) {
        try { await _api.merge(); } catch (_) {}
        await refresh();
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

  CartApi get _api => ref.read(cartApiProvider);

  /// Marche pour un invité (cookie gs_guest_id) ET pour un connecté, comme le site.
  Future<void> refresh() async {
    if (ref.read(authProvider).valueOrNull?.isSupplier ?? false) { state = const CartState(); return; }
    state = CartState(items: state.items, loading: true);
    try {
      state = CartState(items: await _api.list());
    } catch (_) {
      state = const CartState();
    }
  }

'''
        r = region(t, "  @override\n  CartState build() {", "  Future<bool> add(", new)
        if r is None:
            print('  ! cart_provider : code attendu introuvable, fichier non modifié')
        else:
            save(p, r, 'cart_provider : panier invité + fusion au login')

# ───────────── 3) ÉCRAN PANIER : un invité voit son panier ─────────────
swap('lib/features/cart/cart_screen.dart', 'cart_screen : panier visible pour un invité', 'isGuestUser',
     [("    if (auth == null || !auth.isAuthenticated) {\n      return _EmptyCart(",
       "    final isGuestUser = auth == null || !auth.isAuthenticated;\n"
       "    if (isGuestUser && cart.items.isEmpty && !cart.loading) {\n      return _EmptyCart("),
      ("    if (lines.isEmpty) return;\n    context.push('/checkout', extra: lines);",
       "    if (lines.isEmpty) return;\n"
       "    // Invité : il se connecte d'abord ; son panier est fusionné au login.\n"
       "    if (!(ref.read(authProvider).valueOrNull?.isAuthenticated ?? false)) {\n"
       "      context.push('/login');\n      return;\n    }\n"
       "    context.push('/checkout', extra: lines);")])

# ───────────── 4) CONNEXION INSTANTANÉE ─────────────
swap('lib/state/auth_provider.dart', 'auth_provider : applyUser()', 'applyUser', [
    ("  Future<void> logout() async {",
     "  /// Après un login réussi : on pose l'utilisateur tout de suite (pas de 2e appel réseau,\n"
     "  /// pas d'écran de chargement) ; le router redirige aussitôt.\n"
     "  Future<void> applyUser(User user) async {\n"
     "    Supplier? sup;\n"
     "    if (user.isSupplier) {\n"
     "      try { sup = await ref.read(authApiProvider).supplierMe(); } catch (_) {}\n"
     "    }\n"
     "    state = AsyncData(AuthState(user: user, supplier: sup));\n"
     "  }\n\n"
     "  Future<void> logout() async {"),
])
swap('lib/features/auth/login_screen.dart', 'login : redirection instantanée', 'applyUser', [
    ("      await ref.read(authApiProvider).login(_email.text.trim(), _pass.text);",
     "      final user = await ref.read(authApiProvider).login(_email.text.trim(), _pass.text);"),
    ("      ref.invalidate(authProvider); // le router redirige tout seul",
     "      await ref.read(authProvider.notifier).applyUser(user); // instantané : le router redirige tout seul"),
])

# ───────────── 5) FICHE PRODUIT INSTANTANÉE : cache + préchargement ─────────────
t, p = load('lib/data/api/products_api.dart')
if t is not None:
    if '_memo' in t:
        print('  = products_api : cache (déjà fait)')
    else:
        edits = [
            ("  Future<ProductDetail> detail(String id) async {\n    final r = await _dio.get('/products/$id/');",
             "  Future<ProductDetail> detail(String id, {bool force = false}) =>\n"
             "      _cached('d:$id', () => _detailRaw(id), force: force);\n\n"
             "  Future<ProductDetail> _detailRaw(String id) async {\n    final r = await _dio.get('/products/$id/');"),
            ("  Future<List<Product>> similar(String id) async => _parseList((await _dio.get('/products/$id/similar/')).data);",
             "  Future<List<Product>> similar(String id, {bool force = false}) => _cached('s:$id',\n"
             "      () async => _parseList((await _dio.get('/products/$id/similar/')).data), force: force);"),
            ("  Future<List<Product>> recommendations(String id) async => _parseList((await _dio.get('/products/$id/recommendations/')).data);",
             "  Future<List<Product>> recommendations(String id, {bool force = false}) => _cached('c:$id',\n"
             "      () async => _parseList((await _dio.get('/products/$id/recommendations/')).data), force: force);"),
            ("  Future<List<Review>> reviews(String id) async {",
             "  Future<List<Review>> reviews(String id, {bool force = false}) =>\n"
             "      _cached('r:$id', () => _reviewsRaw(id), force: force);\n\n"
             "  Future<List<Review>> _reviewsRaw(String id) async {"),
            ("class ProductsApi {\n  final Dio _dio;\n  ProductsApi(this._dio);\n",
             '''class ProductsApi {
  final Dio _dio;
  ProductsApi(this._dio);

  // ── Cache mémoire + préchargement : la fiche produit s'affiche instantanément ──
  static const _ttl = Duration(minutes: 3);
  static final Map<String, ({DateTime at, Object value})> _memo = {};
  static final Map<String, Future<Object>> _inflight = {};

  /// À appeler quand la langue change (les textes du cache ne seraient plus les bons).
  static void clearCache() => _memo.clear();

  T? _peek<T extends Object>(String key) {
    final hit = _memo[key];
    if (hit == null || DateTime.now().difference(hit.at) >= _ttl) return null;
    return hit.value as T;
  }

  ProductDetail? cachedDetail(String id) => _peek<ProductDetail>('d:$id');
  List<Product>? cachedSimilar(String id) => _peek<List<Product>>('s:$id');
  List<Product>? cachedReco(String id) => _peek<List<Product>>('c:$id');
  List<Review>? cachedReviews(String id) => _peek<List<Review>>('r:$id');

  Future<T> _cached<T extends Object>(String key, Future<T> Function() load, {bool force = false}) {
    final hit = force ? null : _peek<T>(key);
    if (hit != null) return Future.value(hit);
    final running = _inflight[key];
    if (running != null) return running.then((v) => v as T);
    final f = load().then<Object>((v) {
      _memo[key] = (at: DateTime.now(), value: v);
      return v;
    }).whenComplete(() => _inflight.remove(key));
    _inflight[key] = f;
    return f.then((v) => v as T);
  }

  /// Lance en avance le chargement d'une fiche (au contact du doigt sur la carte produit).
  void prefetch(String id) {
    detail(id).then((_) {}, onError: (_) {});
    similar(id).then((_) {}, onError: (_) {});
    recommendations(id).then((_) {}, onError: (_) {});
    reviews(id).then((_) {}, onError: (_) {});
  }
'''),
        ]
        ok = True
        for old, new in edits:
            if old not in t:
                ok = False
                break
            t = t.replace(old, new, 1)
        if ok:
            save(p, t, 'products_api : cache 3 min + prefetch')
        else:
            print('  ! products_api : code attendu introuvable, fichier non modifié')

# helper de préchargement
helper = root / 'lib/core/prefetch.dart'
helper.write_text('''import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/api/products_api.dart';

/// Précharge une fiche produit dès que le doigt touche la carte (avant même le tap complet).
void prefetchProduct(BuildContext context, String id) {
  try {
    ProviderScope.containerOf(context, listen: false).read(productsApiProvider).prefetch(id);
  } catch (_) {}
}
''', encoding='utf-8', newline='\n')
print('  + lib/core/prefetch.dart')

IMP = "import 'package:groshop/core/prefetch.dart';\n"


def add_prefetch(rel, old, new, label):
    t, p = load(rel)
    if t is None:
        return
    if 'prefetchProduct' in t:
        print(f'  = {label} (déjà fait)')
        return
    if old not in t:
        print(f'  ! {label} : code attendu introuvable, fichier non modifié')
        return
    t = t.replace(old, new, 1)
    first = t.find('import ')
    t = t[:first] + IMP + t[first:]
    save(p, t, label)


add_prefetch('lib/data/product_card.dart',
             "      onTap: () => context.push('/produit/${p.id}'),",
             "      onTapDown: (_) => prefetchProduct(context, p.id.toString()),\n      onTap: () => context.push('/produit/${p.id}'),",
             'carte produit (data) : préchargement')
add_prefetch('lib/widgets/product_card.dart',
             "      onTap: () => context.push('/produit/${p.id}'),",
             "      onTapDown: (_) => prefetchProduct(context, p.id.toString()),\n      onTap: () => context.push('/produit/${p.id}'),",
             'carte produit (widgets) : préchargement')
add_prefetch('lib/features/home/widgets/best_sellers.dart',
             "        onTap: () => context.push('/produit/${p.id}'),",
             "        onTapDown: (_) => prefetchProduct(context, p.id.toString()),\n        onTap: () => context.push('/produit/${p.id}'),",
             'best sellers : préchargement')

# écran produit : affiche tout de suite ce qui est en cache, le reste arrive sans bloquer
t, p = load('lib/features/product/product_screen.dart')
if t is not None:
    if '_applyDetail' in t:
        print('  = product_screen (déjà fait)')
    else:
        new_load = '''  /// Pose la fiche à l'écran. `keepChoices` : lors du rafraîchissement en arrière-plan,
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
    }
    // 2) Réseau (ou préchargement en cours) : on rafraîchit sans bloquer l'écran.
    try {
      final p = await api.detail(widget.id, force: hit != null);
      if (!mounted) return;
      final first = _p == null;
      setState(() => _applyDetail(p, keepChoices: !first));
      if (first) _loadSupplierBanner(p);
    } catch (_) {
      if (mounted && _p == null) setState(() { _error = 'Impossible de charger ce produit.'; _loading = false; });
      return;
    }
    // 3) Similaires / recommandations / avis arrivent chacun à leur tour, sans retarder la fiche.
    api.similar(widget.id, force: hit != null).then((v) { if (mounted) setState(() => _similar = v); }, onError: (_) {});
    api.recommendations(widget.id, force: hit != null).then((v) { if (mounted) setState(() => _reco = v); }, onError: (_) {});
    api.reviews(widget.id, force: hit != null).then((v) { if (mounted) setState(() => _reviews = v); }, onError: (_) {});
  }

'''
        r = region(t, "  Future<void> _load() async {", "  /// Récupère la bannière de vitrine", new_load)
        if r is None:
            print('  ! product_screen : _load introuvable, fichier non modifié')
        else:
            r = r.replace("  void onLangChanged() => _load();", "  void onLangChanged() { ProductsApi.clearCache(); _load(); }", 1)
            if 'ProductsApi.clearCache' not in r:
                print('  ! product_screen : onLangChanged introuvable, fichier non modifié')
            else:
                save(p, r, 'product_screen : affichage instantané')
