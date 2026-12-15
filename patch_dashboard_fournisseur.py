# -*- coding: utf-8 -*-
"""Dashboard fournisseur mobile : bandeau nouvelles commandes, 4 blocs (2 x 2, defilables), visiteurs sous les blocs,
produits tendance cliquables, rafraichissement automatique « en direct »."""
import sys, os

DASH = os.path.join('lib', 'features', 'supplier', 'supplier_dashboard_screen.dart')
ORD = os.path.join('lib', 'features', 'supplier', 'supplier_orders_screen.dart')
RTR = os.path.join('lib', 'routing', 'app_router.dart')
for p in (DASH, ORD, RTR):
    if not os.path.exists(p):
        print('ERREUR fichier introuvable:', p); sys.exit(1)

def load(p):
    raw = open(p, 'r', encoding='utf-8', newline='').read()
    return ('\r\n' in raw), raw.replace('\r\n', '\n')
def save(p, crlf, s):
    open(p, 'w', encoding='utf-8', newline='').write(s.replace('\n', '\r\n') if crlf else s)

dc, d = load(DASH)
oc, o = load(ORD)
rc, r = load(RTR)

if 'DASHBOARD_V103' in d:
    print('Deja applique, rien a faire.'); sys.exit(0)

def once(s, a, name):
    n = s.count(a)
    if n != 1:
        print('ERREUR ancrage introuvable (%d occurrences) : %s' % (n, name)); sys.exit(1)

# ───────────────────────── 1) Nouveau code Dart ─────────────────────────
NEW = r'''// DASHBOARD_V103
// ═══════ Rafraîchissement automatique « en direct » (toutes les 45 s, écran visible seulement) ═══════
class _LiveTicker extends ConsumerStatefulWidget {
  const _LiveTicker();

  @override
  ConsumerState<_LiveTicker> createState() => _LiveTickerState();
}

class _LiveTickerState extends ConsumerState<_LiveTicker> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!mounted || !TickerMode.of(context)) return;
      ref.invalidate(supplierOrdersProvider);
      ref.invalidate(supplierStatsProvider);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

// ═══════ Bandeau « nouvelle commande » (commandes en attente) ═══════
class _NewOrdersBanner extends StatelessWidget {
  final List<SubOrder> orders;
  final bool loading;
  const _NewOrdersBanner({required this.orders, required this.loading});

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Container(
        height: 64,
        decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(20)),
      );
    }
    final n = orders.where((o) => o.status == 'pending').length;

    if (n == 0) {
      return Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: _greenSoft, borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(color: _green, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, size: 17, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Tout est à jour · aucune commande en attente',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _ink)),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => context.go('/supplier/orders?tab=pending'),
      child: Container(
        height: 66,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFFF8A00), Color(0xFFFFB347)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x40FF8A00), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: Color(0x38FFFFFF), shape: BoxShape.circle),
              child: const Icon(Icons.notifications_active_rounded, size: 21, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n == 1 ? '1 nouvelle commande' : '$n nouvelles commandes',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 15, weight: FontWeight.w800, color: Colors.white)),
                  const SizedBox(height: 2),
                  Text('À confirmer maintenant',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 11.5, color: const Color(0xE6FFFFFF))),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Voir', style: AppTheme.body(size: 12.5, weight: FontWeight.w800, color: _orange)),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_right_rounded, size: 16, color: _orange),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════ Blocs de chiffres (2 au-dessus de 2, défilement horizontal) ═══════
class _KpiBlock extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color fg;
  final Color bg;
  final bool loading;
  final VoidCallback? onTap;
  final Widget? trailing;
  const _KpiBlock({
    required this.label,
    required this.value,
    required this.icon,
    required this.fg,
    required this.bg,
    required this.loading,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
                    child: Icon(icon, size: 15, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 12.5, weight: FontWeight.w600, color: _ink)),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: loading
                        ? Container(
                            height: 26,
                            width: 50,
                            alignment: Alignment.centerLeft,
                            child: Container(
                              height: 22,
                              width: 50,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          )
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(value, style: AppTheme.body(size: 28, weight: FontWeight.w800, color: _ink)),
                          ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 6), trailing!],
                ],
              ),
            ],
          ),
        ),
      );
}

class _KpiGrid extends StatefulWidget {
  final List<SubOrder> orders;
  final List<MyProduct> prods;
  final SupplierStats? stats;
  final bool loading;
  final bool statsLoading;
  const _KpiGrid({
    required this.orders,
    required this.prods,
    required this.stats,
    required this.loading,
    required this.statsLoading,
  });

  @override
  State<_KpiGrid> createState() => _KpiGridState();
}

class _KpiGridState extends State<_KpiGrid> {
  int _p = 1; // 0 = 24 h · 1 = 7 jours · 2 = 14 jours
  static const _periodLabels = ['24 h', '7 j', '14 j'];

  String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  int _views() {
    final s = widget.stats;
    if (s == null) return 0;
    final byDate = {for (final r in s.viewsByDay) r.date: r.views};
    final now = DateTime.now();
    final days = _p == 0 ? 1 : (_p == 1 ? 7 : 14);
    var total = 0;
    for (var i = 0; i < days; i++) {
      total += byDate[_key(now.subtract(Duration(days: i)))] ?? 0;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final orders = widget.orders;
    final active = orders.where((o) => o.status == 'confirmed' || o.status == 'in_production' || o.status == 'shipped').length;
    final delivered = orders.where((o) => o.status == 'delivered').length;
    final prodsActive = widget.prods.where((p) => p.status == 'approved').length;
    final st = widget.stats;
    final rate = (st?.conversionRate ?? 0).toDouble();
    final rateTxt = '${rate == rate.roundToDouble() ? rate.round() : rate.toStringAsFixed(1)}%';

    final periodPill = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _p = (_p + 1) % 3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: Colors.white.withOpacity(0.8), borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_periodLabels[_p], style: AppTheme.body(size: 10.5, weight: FontWeight.w700, color: _blue)),
            const SizedBox(width: 2),
            const Icon(Icons.unfold_more_rounded, size: 13, color: _blue),
          ],
        ),
      ),
    );

    final cols = <List<Widget>>[
      [
        _KpiBlock(
          label: 'Commandes actives',
          value: _fmt(active),
          icon: Icons.autorenew_rounded,
          fg: _pink,
          bg: _pinkSoft,
          loading: widget.loading,
          onTap: () => context.go('/supplier/orders'),
        ),
        _KpiBlock(
          label: 'Livrées',
          value: _fmt(delivered),
          icon: Icons.check_rounded,
          fg: _green,
          bg: _greenSoft,
          loading: widget.loading,
          onTap: () => context.go('/supplier/orders?tab=delivered'),
        ),
      ],
      [
        _KpiBlock(
          label: 'Vues',
          value: _fmt(_views()),
          icon: Icons.visibility_rounded,
          fg: _blue,
          bg: _blueSoft,
          loading: widget.statsLoading,
          trailing: periodPill,
        ),
        _KpiBlock(
          label: 'Visiteurs du mois',
          value: _fmt(st?.uniqueVisitors ?? 0),
          icon: Icons.people_alt_rounded,
          fg: _orange,
          bg: _orangeSoft,
          loading: widget.statsLoading,
          onTap: () => context.push('/supplier/stats'),
        ),
      ],
      [
        _KpiBlock(
          label: 'Produits actifs',
          value: _fmt(prodsActive),
          icon: Icons.inventory_2_outlined,
          fg: _orange,
          bg: _orangeSoft,
          loading: widget.loading,
          onTap: () => context.go('/supplier/products'),
        ),
        _KpiBlock(
          label: 'Conversion',
          value: rateTxt,
          icon: Icons.trending_up_rounded,
          fg: _violet,
          bg: _violetSoft,
          loading: widget.statsLoading,
          onTap: () => context.push('/supplier/stats'),
        ),
      ],
    ];

    return LayoutBuilder(builder: (context, c) {
      // 2 colonnes visibles + un petit bout de la 3e pour montrer que ça défile
      final colW = ((c.maxWidth - 12 - 26) / 2).clamp(120.0, 280.0);
      const h = 98.0;
      return SizedBox(
        height: h * 2 + 12,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: cols.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) => SizedBox(
            width: colW,
            child: Column(
              children: [
                SizedBox(height: h, child: cols[i][0]),
                const SizedBox(height: 12),
                SizedBox(height: h, child: cols[i][1]),
              ],
            ),
          ),
        ),
      );
    });
  }
}

'''

# ───────────────────────── 2) Dashboard ─────────────────────────
# a) import dart:async
once(d, "import 'dart:math' as math;\n", 'import dart:math')
d = d.replace("import 'dart:math' as math;\n", "import 'dart:async';\nimport 'dart:math' as math;\n", 1)

# b) remplacer _StatusTiles par les nouveaux widgets
i0 = d.find('// ═══════ Tuiles pastel (scroll horizontal) ═══════\n')
i1 = d.find('// ═══════ Statistiques des ventes — double courbe + tooltip ═══════\n')
if i0 < 0 or i1 < 0 or i1 < i0 or d.count('class _StatusTiles') != 1:
    print('ERREUR ancrage introuvable : bloc _StatusTiles'); sys.exit(1)
d = d[:i0] + NEW + d[i1:]

# c) en-tete : logo neutre + pastille « en direct »
a = """    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final logo = profile?.logoUrl;
    final fallback = Center(
      child: Text(initial, style: AppTheme.body(size: 18, weight: FontWeight.w800, color: _orange)),
    );
"""
once(d, a, 'header fallback')
d = d.replace(a, """    final logo = profile?.logoUrl;
    const fallback = Center(child: Icon(Icons.storefront_outlined, size: 22, color: _ink));
""")
a = """              child: ColoredBox(
                color: _orangeSoft,
                child: (logo != null && logo.isNotEmpty)"""
once(d, a, 'header ColoredBox')
d = d.replace(a, """              child: ColoredBox(
                color: Colors.white,
                child: (logo != null && logo.isNotEmpty)""")
a = "              Text('Tableau de bord', style: AppTheme.body(size: 11.5, color: _mute)),\n"
once(d, a, 'header sous-titre')
d = d.replace(a, """              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(color: _green, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Text('Tableau de bord · en direct', style: AppTheme.body(size: 11.5, color: _mute)),
                ],
              ),
""")

# d) carte de verification : pas pour les comptes ayant le badge
a = "if (profile != null && profile.verificationStatus != 'approved') ...["
once(d, a, 'verify card condition')
d = d.replace(a, "if (profile != null && profile.verificationStatus != 'approved' && profile.verificationStatus != 'verified') ...[")

# e) ordre des sections
a = """            _Header(profile: profile),
            const SizedBox(height: 12),
            const BackToBuyerButton(),
            const SizedBox(height: 20),
"""
once(d, a, 'build header')
d = d.replace(a, """            const _LiveTicker(),
            _Header(profile: profile),
            const SizedBox(height: 12),
            const BackToBuyerButton(),
            const SizedBox(height: 14),
""")
a = """            _StatusTiles(orders: orders, prods: prods, loading: loading),
            const SizedBox(height: 20),
            _SalesCard(orders: orders, loading: loading),
            const SizedBox(height: 24),
            _TrendingProducts(stats: stats, loading: statsAsync.isLoading && !statsAsync.hasValue),
            const SizedBox(height: 20),
            _VisitorsCard(stats: stats, loading: statsAsync.isLoading && !statsAsync.hasValue),
            const SizedBox(height: 24),
"""
once(d, a, 'build sections')
d = d.replace(a, """            _NewOrdersBanner(orders: orders, loading: loading),
            const SizedBox(height: 14),
            _KpiGrid(
              orders: orders,
              prods: prods,
              stats: stats,
              loading: loading,
              statsLoading: statsAsync.isLoading && !statsAsync.hasValue,
            ),
            const SizedBox(height: 20),
            _VisitorsCard(stats: stats, loading: statsAsync.isLoading && !statsAsync.hasValue),
            const SizedBox(height: 20),
            _SalesCard(orders: orders, loading: loading),
            const SizedBox(height: 24),
            _TrendingProducts(stats: stats, loading: statsAsync.isLoading && !statsAsync.hasValue),
            const SizedBox(height: 24),
""")

# f) produits tendance cliquables
a = """                final r = rows[i];
                return SizedBox(
                  width: 132,
                  child: Column("""
once(d, a, 'trending item')
d = d.replace(a, """                final r = rows[i];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => context.push('/produit/${r.productId}'),
                  child: SizedBox(
                  width: 132,
                  child: Column(""")
a = """                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

// ═══════ Visiteurs — barres 7 jours ═══════"""
once(d, a, 'trending fin')
d = d.replace(a, """                    ],
                  ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

// ═══════ Visiteurs — barres 7 jours ═══════""")

# ───────────────────────── 3) Ecran commandes : onglet initial ─────────────────────────
a = """class SupplierOrdersScreen extends ConsumerStatefulWidget {
  const SupplierOrdersScreen({super.key});
"""
once(o, a, 'orders widget')
o = o.replace(a, """class SupplierOrdersScreen extends ConsumerStatefulWidget {
  final String? initialTab;
  const SupplierOrdersScreen({super.key, this.initialTab});
""")
a = """  void initState() {
    super.initState();
    // Les comptes à rebours"""
once(o, a, 'orders initState')
o = o.replace(a, """  void initState() {
    super.initState();
    final it = widget.initialTab;
    if (it != null && _tabs.any((t) => t.$1 == it)) _tab = it;
    // Les comptes à rebours""")

# ───────────────────────── 4) Routeur ─────────────────────────
a = "GoRoute(path: '/supplier/orders', builder: (_, __) => const SupplierShell(index: 1, child: SupplierOrdersScreen())),"
once(r, a, 'router orders')
r = r.replace(a, "GoRoute(path: '/supplier/orders', builder: (_, s) => SupplierShell(index: 1, child: SupplierOrdersScreen(initialTab: s.uri.queryParameters['tab']))),")

save(DASH, dc, d); save(ORD, oc, o); save(RTR, rc, r)
print('OK : dashboard fournisseur mis a jour (3 fichiers)')
