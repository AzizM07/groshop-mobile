# -*- coding: utf-8 -*-
"""Dashboard fournisseur v104 : bandeau commandes violet, bouton Retour orange, cartes tendance compactes, sans Stats des ventes.
A appliquer APRES la v103 (DASHBOARD_V103)."""
import sys, os

DASH = os.path.join('lib', 'features', 'supplier', 'supplier_dashboard_screen.dart')
BTN = os.path.join('lib', 'core', 'supplier_mode.dart')
for p in (DASH, BTN):
    if not os.path.exists(p):
        print('ERREUR fichier introuvable:', p); sys.exit(1)

def load(p):
    raw = open(p, 'r', encoding='utf-8', newline='').read()
    return ('\r\n' in raw), raw.replace('\r\n', '\n')
def save(p, crlf, s):
    open(p, 'w', encoding='utf-8', newline='').write(s.replace('\n', '\r\n') if crlf else s)

dc, d = load(DASH)
bc, b = load(BTN)

if 'DASHBOARD_V104' in d:
    print('Deja applique, rien a faire.'); sys.exit(0)
if 'DASHBOARD_V103' not in d:
    print('ERREUR ancrage introuvable : appliquer d\'abord la v103 (DASHBOARD_V103)'); sys.exit(1)

def once(s, a, name):
    n = s.count(a)
    if n != 1:
        print('ERREUR ancrage introuvable (%d occurrences) : %s' % (n, name)); sys.exit(1)

# ── 1) Bandeau « nouvelles commandes » : degrade violet-bleu ──
reps = [
 ("colors: [Color(0xFFFF8A00), Color(0xFFFFB347)],", "colors: [Color(0xFF7C4DFF), Color(0xFF4F7CFF)],", 'degrade'),
 ("boxShadow: const [BoxShadow(color: Color(0x40FF8A00), blurRadius: 16, offset: Offset(0, 6))],",
  "boxShadow: const [BoxShadow(color: Color(0x615F5AFF), blurRadius: 18, offset: Offset(0, 8))],", 'ombre'),
 ("decoration: const BoxDecoration(color: Color(0x38FFFFFF), shape: BoxShape.circle),\n              child: const Icon(Icons.notifications_active_rounded, size: 21, color: Colors.white),",
  "decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),\n              child: const Icon(Icons.notifications_active_rounded, size: 21, color: Color(0xFF5B3FD9)),", 'cloche'),
 ("style: AppTheme.body(size: 11.5, color: const Color(0xE6FFFFFF))),", "style: AppTheme.body(size: 11.5, color: const Color(0xFFE9E6FF))),", 'sous-titre'),
 ("Text('Voir', style: AppTheme.body(size: 12.5, weight: FontWeight.w800, color: _orange)),\n                  const SizedBox(width: 2),\n                  const Icon(Icons.chevron_right_rounded, size: 16, color: _orange),",
  "Text('Voir', style: AppTheme.body(size: 12.5, weight: FontWeight.w800, color: const Color(0xFF4A33C8))),\n                  const SizedBox(width: 2),\n                  const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF4A33C8)),", 'voir'),
 # ── 2) Retirer « Statistiques des ventes » de la page ──
 ("            _VisitorsCard(stats: stats, loading: statsAsync.isLoading && !statsAsync.hasValue),\n            const SizedBox(height: 20),\n            _SalesCard(orders: orders, loading: loading),\n            const SizedBox(height: 24),\n",
  "            _VisitorsCard(stats: stats, loading: statsAsync.isLoading && !statsAsync.hasValue),\n            const SizedBox(height: 24),\n", 'ventes'),
]
for a, n_, name in reps:
    once(d, a, name)
    d = d.replace(a, n_)

# ── 3) Produits tendance : cartes compactes, plus larges que hautes, sans capsule de rang ──
START = 'class _TrendingProducts extends StatelessWidget {'
END = '// ═══════ Visiteurs — barres 7 jours ═══════'
once(d, START, 'debut tendance'); once(d, END, 'fin tendance')
i = d.index(START); j = d.index(END)
NEW = r'''// DASHBOARD_V104
class _TrendingProducts extends StatelessWidget {
  final SupplierStats? stats;
  final bool loading;
  const _TrendingProducts({required this.stats, required this.loading});

  @override
  Widget build(BuildContext context) {
    final rows = (stats?.productViewsRanked ?? const <ProductViewRow>[]).take(10).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Produits tendance', trailing: '7 derniers jours'),
        const SizedBox(height: 12),
        if (loading)
          const SizedBox(height: 96, child: Center(child: CircularProgressIndicator(color: _orange)))
        else if (rows.isEmpty)
          const _Card(child: _EmptyMini(icon: Icons.visibility_outlined, text: 'Aucune vue produit.'))
        else
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final r = rows[i];
                final pct = r.engagementPct.toDouble().clamp(0.0, 100.0);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => context.push('/produit/${r.productId}'),
                  child: Container(
                    width: 280,
                    padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: const [BoxShadow(color: Color(0x0F1B1B3A), blurRadius: 16, offset: Offset(0, 6))],
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 64,
                          height: 64,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: ColoredBox(
                              color: _tile,
                              child: (r.image != null)
                                  ? Image.network(
                                      r.image!,
                                      width: 64,
                                      height: 64,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const Center(
                                          child: Icon(Icons.inventory_2_outlined, size: 26, color: _faint)),
                                    )
                                  : const Center(child: Icon(Icons.inventory_2_outlined, size: 26, color: _faint)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _ink)),
                              const SizedBox(height: 4),
                              Text('${_fmt(r.views)} vues · ${_fmt(r.uniques)} uniques',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.body(size: 11.5, color: _faint)),
                              const SizedBox(height: 7),
                              Row(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: pct / 100,
                                        minHeight: 5,
                                        backgroundColor: const Color(0xFFF1F1F5),
                                        valueColor: const AlwaysStoppedAnimation<Color>(_orange),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text('${pct.round()}%',
                                      style: AppTheme.body(size: 11, weight: FontWeight.w800, color: const Color(0xFFB35400))),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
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

'''
d = d[:i] + NEW + d[j:]

# ── 4) Bouton « Retour à GROSHOP » : orange plein, bien visible ──
BS = '/// Bouton « Retour à GROSHOP » (dashboard fournisseur).'
BE = '/// Bandeau au-dessus de la barre acheteur : retour à l\'espace fournisseur.'
once(b, BS, 'debut bouton'); once(b, BE, 'fin bouton')
bi = b.index(BS); bj = b.index(BE)
NEWB = '''/// Bouton « Retour à GROSHOP » (dashboard fournisseur).
class BackToBuyerButton extends StatelessWidget {
  const BackToBuyerButton({super.key});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [BoxShadow(color: Color(0x59FF8A00), blurRadius: 18, offset: Offset(0, 8))],
        ),
        child: Material(
          color: const Color(0xFFFF8A00),
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () {
              supplierBrowsing.value = true;
              context.go('/');
            },
            child: const SizedBox(
              height: 46,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.arrow_back_rounded, size: 19, color: Color(0xFF16161D)),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text('Retour à GROSHOP',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF16161D))),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

'''
b = b[:bi] + NEWB + b[bj:]

save(DASH, dc, d)
save(BTN, bc, b)
print('OK : dashboard fournisseur v104 applique (2 fichiers)')
