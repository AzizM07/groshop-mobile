# patch_stats_app_v111.py — GROSHOP mobile : écran Statistiques fournisseur (nouveau design commun)
#   4 tuiles KPI colorées, visiteurs actifs (période au choix + "en ligne"), fiche stats au clic sur un produit.
#   Nécessite le back v96 pour "en ligne" et "vues" (sans lui : ces éléments sont simplement masqués).
import io, os, re, sys
MARK = 'STATS_APP_V111'
FS = os.path.join('lib', 'features', 'supplier', 'supplier_stats_screen.dart')
FM = os.path.join('lib', 'data', 'models', 'supplier_models.dart')
def rd(p):
    with io.open(p, 'r', encoding='utf-8', newline='') as f: return f.read()
def wr(p, s):
    with io.open(p, 'w', encoding='utf-8', newline='') as f: f.write(s)
for f in (FS, FM):
    if not os.path.exists(f): print('ERREUR fichier introuvable :', f); sys.exit(1)
s = rd(FS); m_ = rd(FM)
if MARK in s: print('deja applique'); sys.exit(0)
crlf_s = '\r\n' in s; crlf_m = '\r\n' in m_
s = s.replace('\r\n', '\n'); m_ = m_.replace('\r\n', '\n')
def fail(w): print('ERREUR ancrage introuvable :', w); sys.exit(1)
def rep(txt, old, new, what):
    if txt.count(old) != 1: fail(what)
    return txt.replace(old, new)

# ── 1) modèles ──
m_ = rep(m_, "    this.authenticatedUsers = const DauWauMau(),\n    this.stickinessRatio = 0,\n  });",
         "    this.authenticatedUsers = const DauWauMau(),\n    this.stickinessRatio = 0,\n    this.onlineNow,\n  });", 'ActiveUsers ctor')
m_ = rep(m_, "  final num stickinessRatio;\n  const ActiveUsers({", "  final num stickinessRatio;\n  /// Sessions uniques des 5 dernières minutes (back v96) — null si le serveur ne le renvoie pas.\n  final int? onlineNow;\n  const ActiveUsers({", 'ActiveUsers field')
m_ = rep(m_, "        stickinessRatio: (m['stickiness_ratio'] is num) ? m['stickiness_ratio'] as num : _d(m['stickiness_ratio']),\n      );",
         "        stickinessRatio: (m['stickiness_ratio'] is num) ? m['stickiness_ratio'] as num : _d(m['stickiness_ratio']),\n        onlineNow: (m['online_now'] is num) ? (m['online_now'] as num).toInt() : null,\n      );", 'ActiveUsers fromJson')
m_ = rep(m_, "  final String? primaryImage;\n  /// Disponibilité réelle", "  final String? primaryImage;\n  /// Vues totales du produit (back v96) — null si le serveur ne le renvoie pas.\n  final int? viewCount;\n  /// Disponibilité réelle", 'MyProduct field')
m_ = rep(m_, "    this.primaryImage,\n  });\n\n  factory MyProduct.fromJson", "    this.primaryImage,\n    this.viewCount,\n  });\n\n  factory MyProduct.fromJson", 'MyProduct ctor')
m_ = rep(m_, "        primaryImage: m['primary_image']?.toString(),\n        inStock: (m['in_stock'] is bool)", "        primaryImage: m['primary_image']?.toString(),\n        viewCount: (m['view_count'] is num) ? (m['view_count'] as num).toInt() : null,\n        inStock: (m['in_stock'] is bool)", 'MyProduct fromJson')
m_ = rep(m_, "        primaryImage: primaryImage,\n        inStock: inStock ?? this.inStock,", "        primaryImage: primaryImage,\n        viewCount: viewCount,\n        inStock: inStock ?? this.inStock,", 'MyProduct copyWith')

# ── 2) palette (teintes foncées pour le texte sur fond pastel) ──
s = rep(s, "const _grid = Color(0xFFE9E9EF);\n", "const _grid = Color(0xFFE9E9EF);\nconst _greenInk = Color(0xFF0B7A4F);\nconst _blueInk = Color(0xFF2F55D4);\nconst _violetInk = Color(0xFF6D3FD0);\nconst _pinkInk = Color(0xFFB4233C);\n", 'palette')

# ── 3) tuiles KPI : couleurs du design commun ──
s = rep(s, "icon: Icons.payments_outlined,\n            fg: _orange,\n            bg: _orangeSoft,", "icon: Icons.payments_outlined,\n            fg: _green,\n            bg: _greenSoft,", 'kpi ventes')
s = rep(s, "icon: Icons.shopping_cart_outlined,\n            fg: _blue,\n            bg: _blueSoft,", "icon: Icons.shopping_cart_outlined,\n            fg: _orange,\n            bg: _orangeSoft,", 'kpi commandes')
s = rep(s, "icon: Icons.people_outline_rounded,\n            fg: _violet,\n            bg: _violetSoft,", "icon: Icons.people_outline_rounded,\n            fg: _blue,\n            bg: _blueSoft,", 'kpi visiteurs')
s = rep(s, "icon: Icons.track_changes_rounded,\n            fg: _green,\n            bg: _greenSoft,", "icon: Icons.track_changes_rounded,\n            fg: _violet,\n            bg: _violetSoft,", 'kpi conversion')
s = rep(s, "label: 'Commandes',\n            value: _fmt(orders.length),", "label: 'Commandes totales',\n            value: _fmt(orders.length),", 'label commandes')
s = rep(s, "label: 'Visiteurs',\n            value: s == null", "label: 'Visiteurs (ce mois)',\n            value: s == null", 'label visiteurs')

# ── 4) ordre des blocs ──
old_order = ("            _CategoriesCard(paid: paid, loading: ordersLoading),\n            const SizedBox(height: 16),\n"
             "            _ChannelsCard(stats: stats, loading: statsLoading),\n            const SizedBox(height: 16),\n"
             "            _StatusCard(orders: orders, loading: ordersLoading),\n            const SizedBox(height: 16),\n"
             "            _TopProductsCard(products: prodsAsync.valueOrNull ?? const [], loading: first(prodsAsync)),\n")
new_order = ("            _TopProductsCard(\n              products: prodsAsync.valueOrNull ?? const [],\n              ranked: stats?.productViewsRanked ?? const [],\n              loading: first(prodsAsync),\n            ),\n            const SizedBox(height: 16),\n"
             "            _CategoriesCard(paid: paid, loading: ordersLoading),\n            const SizedBox(height: 16),\n"
             "            _ChannelsCard(stats: stats, loading: statsLoading),\n            const SizedBox(height: 16),\n"
             "            _StatusCard(orders: orders, loading: ordersLoading),\n")
s = rep(s, old_order, new_order, 'ordre des blocs')

# ── 5) Visiteurs actifs ──
a = s.find('class _ActiveUsersCard extends StatefulWidget {')
b = s.find('// ═══════ Ventes par région (carte Tunisie) ═══════')
if a < 0 or b < 0 or b < a: fail('ActiveUsersCard')
s = s[:a] + r'''class _ActiveUsersCard extends StatefulWidget {
  final ActiveUsers? active;
  final bool loading;
  const _ActiveUsersCard({required this.active, required this.loading});

  @override
  State<_ActiveUsersCard> createState() => _ActiveUsersCardState();
}

class _ActiveUsersCardState extends State<_ActiveUsersCard> {
  String _mode = 'visitors';
  String _win = 'wau';

  @override
  Widget build(BuildContext context) {
    final a = widget.active;
    final src = a == null ? const DauWauMau() : (_mode == 'visitors' ? a.uniqueVisitors : a.authenticatedUsers);
    final val = switch (_win) { 'dau' => src.dau, 'mau' => src.mau, _ => src.wau };
    final winSub = switch (_win) { 'dau' => '24 dernières heures', 'mau' => '30 derniers jours', _ => '7 derniers jours' };
    final stick = a?.stickinessRatio ?? 0;
    final good = stick >= 20;
    final online = a?.onlineNow;
    const wins = [('dau', '24 h'), ('wau', '7 jours'), ('mau', '30 jours')];

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _head(
            'Visiteurs actifs',
            sub: 'Choisissez la période',
            right: online == null
                ? null
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: _greenSoft, borderRadius: BorderRadius.circular(999)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _dot(_green, 8),
                        const SizedBox(width: 6),
                        Text('$online en ligne', style: AppTheme.body(size: 12, weight: FontWeight.w800, color: _greenInk)),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          if (widget.loading)
            _loader(150)
          else if (a == null)
            _empty(Icons.people_outline_rounded, 'Suivi non disponible.')
          else ...[
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(999)),
              child: Row(
                children: [
                  for (final w in wins)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _win = w.$1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _win == w.$1 ? _orange : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(w.$2,
                              style: AppTheme.body(
                                  size: 12.5, weight: FontWeight.w700, color: _win == w.$1 ? Colors.white : _mute)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: _orangeSoft, borderRadius: BorderRadius.circular(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(_fmt(val), style: AppTheme.body(size: 40, weight: FontWeight.w800, color: _ink)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_mode == 'visitors' ? 'visiteurs actifs' : 'clients connectés',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: _ink)),
                            Text(winSub, style: AppTheme.body(size: 12, color: _mute)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _Toggle<String>(
                    value: _mode,
                    options: const [('visitors', 'Visiteurs'), ('users', 'Connectés')],
                    onChange: (v) => setState(() => _mode = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (online != null) ...[
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: _greenSoft, borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        children: [
                          _dot(_green, 9),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text('Maintenant',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: _ink))),
                          Text('$online', style: AppTheme.body(size: 13, weight: FontWeight.w800, color: _ink)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: _violetSoft, borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                        Expanded(
                            child: Text('Fidélité',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: _ink))),
                        Text('$stick%', style: AppTheme.body(size: 13, weight: FontWeight.w800, color: _ink)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(good ? 'Bon retour des visiteurs' : 'Peu de visiteurs récurrents',
                style: AppTheme.body(size: 12, color: _mute)),
          ],
        ],
      ),
    );
  }
}

''' + s[b:]

# ── 6) Top produits + fiche ──
a = s.find('class _TopProductsCard extends StatefulWidget {')
if a < 0: fail('TopProductsCard')
s = s[:a] + r'''class _TopProductsCard extends StatefulWidget {
  final List<MyProduct> products;
  final List<ProductViewRow> ranked;
  final bool loading;
  const _TopProductsCard({required this.products, this.ranked = const [], required this.loading});

  @override
  State<_TopProductsCard> createState() => _TopProductsCardState();
}

class _TopProductsCardState extends State<_TopProductsCard> {
  String _sort = 'sold';
  String _q = '';

  bool _out(MyProduct p) => !p.inStock;

  @override
  Widget build(BuildContext context) {
    num key(MyProduct p) => switch (_sort) {
          'views' => p.viewCount ?? 0,
          'price' => p.basePriceTnd,
          'rating' => p.ratingAvg,
          _ => p.soldCount,
        };
    final q = _q.trim().toLowerCase();
    final rows = widget.products
        .where((p) => q.isEmpty || '${p.name} ${p.categoryName ?? ''}'.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => key(b).compareTo(key(a)));
    final top = rows.take(8).toList();

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _head('Meilleurs produits', sub: widget.loading ? null : 'Touchez un produit pour voir ses stats'),
          const SizedBox(height: 12),
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(999)),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 18, color: _faint),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    style: AppTheme.body(size: 13.5, color: _ink),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      hintText: 'Rechercher un produit…',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: _Toggle<String>(
              value: _sort,
              options: const [('views', 'Vues'), ('sold', 'Vendus'), ('price', 'Prix'), ('rating', 'Note')],
              onChange: (v) => setState(() => _sort = v),
            ),
          ),
          const SizedBox(height: 12),
          if (widget.loading)
            _loader(160)
          else if (top.isEmpty)
            _empty(Icons.inventory_2_outlined, widget.products.isEmpty ? 'Aucun produit.' : 'Aucun produit ne correspond.')
          else
            for (final p in top) _productCard(p),
        ],
      ),
    );
  }

  Widget _chip(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: AppTheme.body(size: 11, weight: FontWeight.w700, color: fg)),
      );

  Widget _thumb(MyProduct p, double size) {
    const ph = Icon(Icons.inventory_2_outlined, size: 22, color: _faint);
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: _orangeSoft, borderRadius: BorderRadius.circular(size / 4)),
      child: (p.primaryImage != null && p.primaryImage!.isNotEmpty)
          ? Image.network(p.primaryImage!,
              width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: ph))
          : const Center(child: ph),
    );
  }

  Widget _productCard(MyProduct p) {
    final out = _out(p);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openSheet(p),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(18)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _thumb(p, 58),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _ink)),
                    const SizedBox(height: 2),
                    Text('${p.categoryName ?? '—'} · ${p.basePriceTnd.toStringAsFixed(3)} TND',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 11.5, color: _mute)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (p.viewCount != null) _chip('${_fmt(p.viewCount!)} vues', _blueSoft, _blueInk),
                        _chip('${_fmt(p.soldCount)} vendus', _greenSoft, _greenInk),
                        out
                            ? _chip('Rupture', _pinkSoft, _pinkInk)
                            : _chip(p.stockQty > 0 ? 'Stock ${_fmt(p.stockQty)}' : 'En stock', _tile, _ink),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: _orangeSoft, borderRadius: BorderRadius.circular(999)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded, size: 13, color: _star),
                              const SizedBox(width: 2),
                              Text(p.ratingAvg.toStringAsFixed(1),
                                  style: AppTheme.body(size: 11, weight: FontWeight.w700, color: _ink)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSheet(MyProduct p) {
    ProductViewRow? row;
    for (final r in widget.ranked) {
      if (r.productId == p.id) {
        row = r;
        break;
      }
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProductSheet(p: p, row: row, out: _out(p)),
    );
  }
}

class _ProductSheet extends StatelessWidget {
  final MyProduct p;
  final ProductViewRow? row;
  final bool out;
  const _ProductSheet({required this.p, required this.row, required this.out});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final views = p.viewCount;
    final conv = (views != null && views > 0) ? (p.soldCount / views) * 100 : null;
    final tileW = (mq.size.width - 36 - 10) / 2;
    final tiles = <(String, String, Color)>[
      if (views != null) ('Vues', _fmt(views), _blueSoft),
      if (row != null) ('Vues (7 jours)', _fmt(row!.views), _blueSoft),
      if (row != null) ('Visiteurs uniques (7 j)', _fmt(row!.uniques), _violetSoft),
      ('Vendus', _fmt(p.soldCount), _greenSoft),
      ('Ventes estimées', '${_fmt(p.soldCount * p.basePriceTnd)} TND', _greenSoft),
      ('Note', '★ ${p.ratingAvg.toStringAsFixed(1)}${p.ratingCount > 0 ? ' (${_fmt(p.ratingCount)})' : ''}', _orangeSoft),
      ('Stock', out ? 'Rupture' : (p.stockQty > 0 ? _fmt(p.stockQty) : 'En stock'), out ? _pinkSoft : _tile),
      if (conv != null) ('Conversion', '${conv.toStringAsFixed(1)}%', _violetSoft),
      if (row != null && row!.avgSeconds > 0) ('Temps moyen', '${_fmt(row!.avgSeconds)} s', _tile),
    ];

    return Container(
      constraints: BoxConstraints(maxHeight: mq.size.height * 0.88),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(18, 12, 18, 24 + mq.viewPadding.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(color: _grid, borderRadius: BorderRadius.circular(3)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: _orangeSoft, borderRadius: BorderRadius.circular(16)),
                  child: (p.primaryImage != null && p.primaryImage!.isNotEmpty)
                      ? Image.network(p.primaryImage!,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Center(child: Icon(Icons.inventory_2_outlined, size: 22, color: _faint)))
                      : const Center(child: Icon(Icons.inventory_2_outlined, size: 22, color: _faint)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 16, weight: FontWeight.w800, color: _ink)),
                      const SizedBox(height: 2),
                      Text('${p.categoryName ?? '—'} · ${p.basePriceTnd.toStringAsFixed(3)} TND',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: _mute)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(color: _tile, shape: BoxShape.circle),
                    child: const Icon(Icons.close_rounded, size: 18, color: _ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final t in tiles)
                  Container(
                    width: tileW,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(color: t.$3, borderRadius: BorderRadius.circular(18)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.body(size: 11.5, weight: FontWeight.w700, color: _ink)),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(t.$2, style: AppTheme.body(size: 20, weight: FontWeight.w800, color: _ink)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (conv != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: Text('Vues → ventes', style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: _ink))),
                  Text('${conv.toStringAsFixed(1)}%', style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: _ink)),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: (conv / 100).clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: _tile,
                  valueColor: const AlwaysStoppedAnimation(_orange),
                ),
              ),
            ],
            const SizedBox(height: 18),
            GestureDetector(
              onTap: () {
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.push('/supplier/products/${p.id}/edit');
              },
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(999)),
                child: Text('Modifier le produit', style: AppTheme.body(size: 14, weight: FontWeight.w800, color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
'''
s = '// ' + MARK + '\n' + s
if crlf_s: s = s.replace('\n', '\r\n')
if crlf_m: m_ = m_.replace('\n', '\r\n')
wr(FS, s); wr(FM, m_)
print('OK', FS); print('OK', FM); print('Termine.')
