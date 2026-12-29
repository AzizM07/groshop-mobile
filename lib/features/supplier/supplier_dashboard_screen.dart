// Accueil fournisseur : même page que le site sur téléphone (MobileSupplierDashboard.jsx).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/links.dart';
import '../../data/api/network_error.dart';
import '../../data/api/supplier_api.dart';
import '../../data/models/supplier_models.dart';
import '../../widgets/neutral_refresh.dart';
import '../../widgets/no_connection_view.dart';
import 'perf/perf_parts.dart';
import 'perf/product_notes.dart';
import 'perf/product_perf_table.dart';
import 'supplier_menu.dart';

const _gap = SizedBox(height: 14);

class SupplierDashboardScreen extends ConsumerStatefulWidget {
  const SupplierDashboardScreen({super.key});
  @override
  ConsumerState<SupplierDashboardScreen> createState() => _SupplierDashboardScreenState();
}

class _SupplierDashboardScreenState extends ConsumerState<SupplierDashboardScreen> {
  Timer? _live;
  int _days = 30;

  @override
  void initState() {
    super.initState();
    // Chiffres « en direct », seulement quand la page est à l'écran.
    _live = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!mounted || !TickerMode.of(context)) return;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      ref.invalidate(supplierOrdersProvider);
      ref.invalidate(supplierLongStatsProvider);
    });
  }

  @override
  void dispose() {
    _live?.cancel();
    super.dispose();
  }

  void _reload() {
    ref.invalidate(supplierOrdersProvider);
    ref.invalidate(supplierLongStatsProvider);
    ref.invalidate(supplierMyProductsProvider);
    ref.invalidate(supplierProfileProvider);
    ref.invalidate(productNotesProvider);
    ref.invalidate(productTableProvider);
  }

  @override
  Widget build(BuildContext context) {
    final ordersA = ref.watch(supplierOrdersProvider);
    final statsA = ref.watch(supplierLongStatsProvider);
    final prodsA = ref.watch(supplierMyProductsProvider);
    final profile = ref.watch(supplierProfileProvider).valueOrNull;
    final orders = ordersA.valueOrNull ?? const <SubOrder>[];
    final prods = prodsA.valueOrNull;
    final loadO = !ordersA.hasValue && ordersA.isLoading, loadS = !statsA.hasValue && statsA.isLoading;

    final offline = ordersA.hasError && isNetworkError(ordersA.error);
    if (offline && !ordersA.hasValue && !ordersA.isLoading) {
      return ColoredBox(color: Colors.white, child: NoConnectionView(onRetry: _reload));
    }

    final pending = orders.where((o) => o.status == 'pending').length;
    final verified = profile == null || const {'approved', 'verified'}.contains(profile.verificationStatus);

    return ColoredBox(
      color: Colors.white,
      child: NeutralRefresh(
        onRefresh: () async {
          _reload();
          try {
            await ref.read(supplierOrdersProvider.future);
          } catch (_) {}
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            if (offline) ...[
              ClipRRect(borderRadius: BorderRadius.circular(14), child: OfflineBanner(onRetry: _reload)),
              _gap,
            ],
            _Greeting(profile),
            _gap,
            _Shortcuts(profile: profile),
            _gap,
            if (!verified || profile?.onboarding['docs_later'] == true) ...[_VerifyBar(profile!), _gap],
            const ProductNotesCard(),
            if (prods != null && prods.isEmpty) ...[const _EmptyCatalogue(), _gap],
            if (pending > 0) ...[_PendingBanner(pending), _gap],
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final d in const [7, 30, 90])
                SChip('$d jours', on: d == _days, height: 40, onTap: () => setState(() => _days = d)),
            ]),
            _gap,
            _KpiGrid(days: _days, orders: orders, stats: statsA.valueOrNull, loadOrders: loadO, loadStats: loadS),
            _gap,
            const ProductPerfCard(),
            _gap,
            _VisitorsCard(stats: statsA.valueOrNull, loading: loadS),
            _gap,
            if (prods != null) ...[_TodoCard(prods: prods, slug: profile?.slug ?? ''), _gap],
            _RecentOrders(orders: orders, loading: loadO),
            _gap,
            SButton('Voir toutes mes statistiques', main: true, height: 48, onTap: () => context.go('/supplier/stats')),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card(this.child);
  @override
  Widget build(BuildContext context) =>
      Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), decoration: sBox(), child: child);
}

class _Greeting extends StatelessWidget {
  final SupplierProfileInfo? profile;
  const _Greeting(this.profile);
  @override
  Widget build(BuildContext context) {
    final name = profile?.companyName ?? '', d = longDate(DateTime.now());
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.raw(d.isEmpty ? d : d[0].toUpperCase() + d.substring(1), style: sText(13, c: const Color(0xFF5F5E5A))),
      Text(name.isEmpty ? 'Espace fournisseur' : 'Bonjour, $name',
          maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(20, w: FontWeight.w500)),
    ]);
  }
}

class _Shortcuts extends StatefulWidget {
  final SupplierProfileInfo? profile;
  const _Shortcuts({this.profile});
  @override
  State<_Shortcuts> createState() => _ShortcutsState();
}

class _ShortcutsState extends State<_Shortcuts> {
  bool _note = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.profile, slug = p?.slug ?? '';
    final locked = p != null && !const {'approved', 'verified'}.contains(p.verificationStatus);
    // Deux vrais boutons, visibles tout de suite : l'un orange plein, l'autre orange clair avec contour.
    Widget button(IconData i, String label, VoidCallback onTap, {bool full = false, bool lock = false}) {
      final fg = full ? Colors.white : sOrange;
      return Expanded(
        flex: full ? 13 : 10, // « Retour à GROSHOP » est plus long
        child: Material(
          color: full ? sOrange : sOrangeSoft,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14), side: const BorderSide(color: sOrange, width: 1.4)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              // Petits écrans : le bouton rétrécit au lieu de couper « GROSHOP »
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(i, size: 19, color: fg),
                  const SizedBox(width: 7),
                  Text(label, maxLines: 1, style: sText(14.5, w: FontWeight.w600, c: fg)),
                  if (lock) ...[const SizedBox(width: 6), Icon(GsIcons.lock, size: 13, color: fg)],
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Column(children: [
      Row(children: [
        button(GsIcons.arrowLeft, 'Retour à GROSHOP', () => backToSite(context), full: true),
        if (slug.isNotEmpty) ...[
          const SizedBox(width: 8),
          button(GsIcons.store, 'Ma boutique', () => locked ? setState(() => _note = !_note) : openMyShop(context, slug), lock: locked),
        ],
      ]),
      if (locked && _note)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: sBox(r: 12),
          child: Row(children: [
            const Icon(GsIcons.lock, size: 14, color: sOrange),
            const SizedBox(width: 8),
            Expanded(child: Text('Votre boutique publique sera visible dès que votre dossier sera validé.', style: sText(12.5, c: sMute, h: 1.4))),
          ]),
        ),
    ]);
  }
}

/// Boutique pas encore en ligne : une ligne, avec l'étape suivante.
class _VerifyBar extends StatelessWidget {
  final SupplierProfileInfo p;
  const _VerifyBar(this.p);
  @override
  Widget build(BuildContext context) {
    final rejected = p.verificationStatus == 'rejected', sent = !rejected && p.onboarding['submitted'] == true;
    final (bg, line, fg, tc, icon) = rejected
        ? (const Color(0xFFFEF2F2), const Color(0xFFFECACA), const Color(0xFFDC2626), const Color(0xFFB91C1C), GsIcons.circleAlert)
        : sent
            ? (const Color(0xFFEFF6FF), const Color(0xFFDBEAFE), const Color(0xFF2563EB), const Color(0xFF1D4ED8), GsIcons.clock)
            : (const Color(0xFFECFDF3), const Color(0xFFB7EBCB), const Color(0xFF16A34A), const Color(0xFF374151), GsIcons.store);
    final later = p.onboarding['docs_later'] == true; // boutique ouverte sur invitation : la CIN reste à envoyer
    final cta = rejected ? 'Corriger' : sent ? null : later ? 'Envoyer' : 'Publier';
    final filled = cta == 'Publier' || cta == 'Envoyer';
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/supplier/verification'),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 9, 10, 9),
          child: Row(children: [
            CircleAvatar(
                radius: 15, backgroundColor: filled ? fg : Colors.white, child: Icon(icon, size: 16, color: filled ? Colors.white : fg)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rejected ? 'Dossier à corriger' : sent ? 'Dossier en cours de vérification' : later ? 'Envoyez votre CIN' : "Plus qu'une étape pour être en ligne",
                    style: sText(13, w: FontWeight.w600, c: tc, h: 1.3)),
                rejected && p.rejectionReason.isNotEmpty
                    ? Text.raw('${tr('Motif')} : ${p.rejectionReason}', style: sText(11.5, c: sMute, h: 1.35))
                    : Text(
                        rejected
                            ? 'Corrigez votre dossier puis renvoyez-le.'
                            : sent
                                ? 'Généralement sous 24 h'
                                : later
                                ? 'Votre boutique est ouverte. Il manque votre CIN et quelques infos.'
                                : 'Votre CIN et quelques infos. Matricule fiscal et RNE facultatifs.',
                        style: sText(11.5, c: sMute, h: 1.35)),
              ]),
            ),
            if (cta != null) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(color: filled ? fg : sOrange, borderRadius: BorderRadius.circular(20)),
                child: Text(cta, style: sText(12, w: FontWeight.w600, c: Colors.white, h: 1.2)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _EmptyCatalogue extends StatelessWidget {
  const _EmptyCatalogue();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 10, 10),
        decoration: sBox(r: 14),
        child: Row(children: [
          const CircleAvatar(radius: 16, backgroundColor: sOrangeSoft, child: Icon(GsIcons.packagePlus, size: 17, color: sOrange)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Votre catalogue est vide', style: sText(14, w: FontWeight.w500, h: 1.3)),
              Text('Ajoutez votre premier produit', style: sText(12.5, c: sMute, h: 1.35)),
            ]),
          ),
          SButton('Ajouter', icon: GsIcons.plus, main: true, height: 36, onTap: () => context.push('/supplier/products/new')),
        ]),
      );
}

class _PendingBanner extends StatelessWidget {
  final int n;
  const _PendingBanner(this.n);
  @override
  Widget build(BuildContext context) => Material(
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: Ink(
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF7C4DFF), Color(0xFF4F7CFF)])),
          child: InkWell(
            onTap: () => context.go('/supplier/orders?tab=pending'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(children: [
                const CircleAvatar(radius: 19, backgroundColor: Colors.white, child: Icon(GsIcons.bellRing, size: 21, color: Color(0xFF5B3FD9))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(n == 1 ? '1 nouvelle commande' : '$n nouvelles commandes',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(15, w: FontWeight.w700, c: Colors.white, h: 1.25)),
                    const SizedBox(height: 2),
                    Text('À confirmer maintenant',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(12, c: const Color(0xFFE9E6FF), h: 1.25)),
                  ]),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 7, 8, 7),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('Voir', style: sText(13, w: FontWeight.w700, c: const Color(0xFF4A33C8), h: 1.2)),
                    const SizedBox(width: 3),
                    const Icon(GsIcons.chevronRight, size: 15, color: Color(0xFF4A33C8)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

double _pct(num cur, num prev) => prev == 0 ? (cur == 0 ? 0 : 100) : (cur - prev) / prev * 100;

class _TrendPill extends StatelessWidget {
  final double v;
  const _TrendPill(this.v);
  @override
  Widget build(BuildContext context) {
    final up = v >= 0;
    final s = (v.abs() * 10).round() / 10;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: up ? sGreenSoft : sRedSoft, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        CustomPaint(size: const Size(8, 7), painter: _Arrow(up, up ? sGreen : sRed)),
        const SizedBox(width: 5),
        Text.raw('\u200E+${amountShort(s)} %'.replaceFirst('+', up && s > 0 ? '+' : ''),
            style: sText(12.5, w: FontWeight.w700, c: up ? sGreen : sRed)),
      ]),
    );
  }
}

String amountShort(double s) =>
    s == s.roundToDouble() ? thousands(s.round()) : '${thousands(s.truncate())},${((s * 10).round() % 10)}';

class _Arrow extends CustomPainter {
  final bool up;
  final Color color;
  _Arrow(this.up, this.color);
  @override
  void paint(Canvas c, Size s) {
    final p = Path();
    if (up) {
      p.addPolygon([Offset(s.width / 2, 0), Offset(s.width, s.height), Offset(0, s.height)], true);
    } else {
      p.addPolygon([Offset.zero, Offset(s.width, 0), Offset(s.width / 2, s.height)], true);
    }
    c.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Arrow o) => o.up != up;
}

class _KpiGrid extends StatelessWidget {
  final int days;
  final List<SubOrder> orders;
  final SupplierStats? stats;
  final bool loadOrders, loadStats;
  const _KpiGrid({required this.days, required this.orders, required this.stats, required this.loadOrders, required this.loadStats});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now(), start = now.subtract(Duration(days: days)), before = now.subtract(Duration(days: 2 * days));
    (int, int) seen(DateTime a, DateTime b) {
      var u = 0, v = 0;
      for (final r in stats?.viewsByDay ?? const <ViewsByDay>[]) {
        final d = DateTime.tryParse('${r.date}T12:00:00');
        if (d != null && !d.isBefore(a) && d.isBefore(b)) {
          u += r.uniques;
          v += r.views;
        }
      }
      return (u, v);
    }

    List<SubOrder> paid(DateTime a, DateTime b) => [
          for (final o in orders)
            if (o.status != 'cancelled' && o.createdAt != null && !o.createdAt!.isBefore(a) && o.createdAt!.isBefore(b)) o
        ];
    double sum(List<SubOrder> l) => l.fold(0, (s, o) => s + o.subtotalTnd);
    final cv = seen(start, now), pv = seen(before, start), co = paid(start, now), po = paid(before, start);
    void stat() => context.go('/supplier/stats');
    final cells = [
      _Kpi('Visiteurs', GsIcons.eye, cv.$1, _pct(cv.$1, pv.$1), loadStats, stat),
      _Kpi('Vues', GsIcons.mousePointerClick, cv.$2, _pct(cv.$2, pv.$2), loadStats, stat),
      _Kpi('Commandes', GsIcons.package, co.length, _pct(co.length, po.length), loadOrders, () => context.go('/supplier/orders')),
      _Kpi('Ventes', GsIcons.circleDollarSign, sum(co), _pct(sum(co), sum(po)), loadOrders, stat, unit: 'TND'),
    ];
    Widget row(int i) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: cells[i]), const SizedBox(width: 8), Expanded(child: cells[i + 1]),
        ]));
    return Column(children: [row(0), const SizedBox(height: 8), row(2)]);
  }
}

class _Kpi extends StatelessWidget {
  final String label;
  final IconData icon;
  final num value;
  final double trend;
  final bool loading;
  final VoidCallback onTap;
  final String? unit;
  const _Kpi(this.label, this.icon, this.value, this.trend, this.loading, this.onTap, {this.unit});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: sLine)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, size: 18, color: sOrange),
                const SizedBox(width: 8),
                Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(13, c: const Color(0xFF5F5E5A)))),
              ]),
              const SizedBox(height: 4),
              if (loading) ...[
                const SSkeleton(30, width: 80),
                const SizedBox(height: 30),
              ] else ...[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                      TextSpan(text: thousands(value.round()), children: [
                        if (unit != null) TextSpan(text: ' $unit', style: sText(13, w: FontWeight.w500, c: sMute)),
                      ]),
                      style: sText(30, w: FontWeight.w700, h: 1.2)),
                ),
                const SizedBox(height: 4),
                _TrendPill(trend),
              ],
            ]),
          ),
        ),
      );
}

class _VisitorsCard extends StatefulWidget {
  final SupplierStats? stats;
  final bool loading;
  const _VisitorsCard({required this.stats, required this.loading});
  @override
  State<_VisitorsCard> createState() => _VisitorsCardState();
}

class _VisitorsCardState extends State<_VisitorsCard> {
  static const _letters = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  int? _at;
  @override
  Widget build(BuildContext context) {
    final map = {for (final r in widget.stats?.viewsByDay ?? const <ViewsByDay>[]) r.date: r}, now = DateTime.now();
    List<(DateTime, int, int)> week(int off) => [
          for (var i = 6 + off; i >= off; i--)
            () {
              final d = DateTime(now.year, now.month, now.day - i), r = map[isoDay(d)];
              return (d, r?.uniques ?? 0, r?.views ?? 0);
            }(),
        ];
    int sum(List<(DateTime, int, int)> l) => l.fold(0, (s, d) => s + d.$2);
    final cur = week(0), total = sum(cur), max = cur.fold(1, (m, d) => math.max(m, d.$2)), shown = _at ?? 6;
    final more = InkWell(
      onTap: () => context.go('/supplier/stats'),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('Voir plus', style: sText(13, w: FontWeight.w500, c: sOrange)),
        const SizedBox(width: 3),
        const Icon(GsIcons.arrowRight, size: 13, color: sOrange),
      ]),
    );
    return _Card(Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text('Visiteurs', style: sText(16, w: FontWeight.w500))),
        if (total > 0) ...[
          Text.raw(thousands(total), style: sText(22, w: FontWeight.w700, h: 1)),
          const SizedBox(width: 6),
          Text('uniques · 7 j', style: sText(12, c: sMute)),
        ],
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: total == 0
              ? const SizedBox.shrink()
              : Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _TrendPill(_pct(total, sum(week(7)))),
                  Text('vs semaine dernière', style: sText(13, c: sMute)),
                ]),
        ),
        more,
      ]),
      const SizedBox(height: 10),
      if (widget.loading)
        const SSkeleton(110)
      else if (total == 0)
        const _Empty(GsIcons.users, 'Aucune visite enregistrée.')
      else
        SizedBox(
          height: 122,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (i, d) in cur.indexed)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _at = i),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (i == shown)
                      FittedBox(
                          child: Text.raw('${d.$2} · ${d.$3} ${tr('v')}',
                              maxLines: 1, style: sText(11, w: FontWeight.w600, c: sOrange))),
                    const SizedBox(height: 4),
                    Container(
                      width: 18,
                      height: d.$2 > 0 ? math.max(d.$2 / max * 74, 6) : 6,
                      decoration: BoxDecoration(
                          color: d.$2 == 0 ? sLine : i == shown ? sOrange : const Color(0xFFFFB45C), borderRadius: BorderRadius.circular(8)),
                    ),
                    const SizedBox(height: 6),
                    Text.raw(I18n.lang.value == 'fr' ? _letters[d.$1.weekday - 1] : shortDay(d.$1),
                        style: sText(11, w: i == shown ? FontWeight.w700 : FontWeight.w400, c: i == shown ? sInk : sFaint)),
                  ]),
                ),
              ),
          ]),
        ),
    ]));
  }
}

/// Uniquement des choses réelles : statuts des produits et lien de la boutique.
class _TodoCard extends StatefulWidget {
  final List<MyProduct> prods;
  final String slug;
  const _TodoCard({required this.prods, required this.slug});
  @override
  State<_TodoCard> createState() => _TodoCardState();
}

class _TodoCardState extends State<_TodoCard> {
  bool _copied = false;
  @override
  Widget build(BuildContext context) {
    int n(String s) => widget.prods.where((p) => p.status == s).length;
    final r = n('rejected'), d = n('draft'), w = n('pending_review');
    final items = [
      if (r > 0) (GsIcons.circleAlert, sRedSoft, sRed, r == 1 ? '1 produit refusé : voir le motif' : '$r produits refusés : voir le motif', 'rejected'),
      if (d > 0) (GsIcons.filePen, sOrangeSoft, sOrange, d == 1 ? '1 produit en brouillon à terminer' : '$d produits en brouillon à terminer', 'draft'),
      if (w > 0) (GsIcons.clock, sOrangeSoft, sOrange, w == 1 ? '1 produit en cours de validation' : '$w produits en cours de validation', 'pending_review'),
    ];
    if (items.isEmpty && widget.slug.isEmpty) return const SizedBox.shrink();
    Widget line(Widget icon, String text, VoidCallback onTap, {bool top = false, bool arrow = true}) => InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: top ? const Border(top: BorderSide(color: sLine)) : null),
            child: Row(children: [
              icon,
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: sText(14, h: 1.35))),
              if (arrow) const Icon(GsIcons.chevronRight, size: 16, color: sFaint),
            ]),
          ),
        );
    Widget box(IconData i, Color bg, Color fg, [double size = 18]) => Container(
        width: 36, height: 36, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)), child: Icon(i, size: size, color: fg));
    return _Card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('À faire pour vendre plus', style: sText(16, w: FontWeight.w500)),
      for (final (i, it) in items.indexed)
        line(box(it.$1, it.$2, it.$3), it.$4, () => context.go('/supplier/products?statut=${it.$5}'), top: i > 0),
      if (widget.slug.isNotEmpty)
        line(box(GsIcons.facebookF, const Color(0xFF1877F2), Colors.white, 22),
            _copied ? 'Lien copié, collez-le sur votre page Facebook' : 'Copiez le lien de votre boutique pour Facebook', () async {
          await Clipboard.setData(ClipboardData(text: shopLink(widget.slug)));
          if (!mounted) return;
          setState(() => _copied = true);
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) setState(() => _copied = false);
          });
        }, top: items.isNotEmpty, arrow: false),
    ]));
  }
}

const _st = <String, (Color, Color, String)>{
  'pending': (sOrangeSoft, sOrange, 'En attente'),
  'confirmed': (sBlueSoft, sBlue, 'Confirmée'),
  'in_production': (sBlueSoft, sBlue, 'En production'),
  'shipped': (sVioletSoft, sViolet, 'Expédiée'),
  'delivered': (sGreenSoft, sGreen, 'Livrée'),
  'cancelled': (sTile, sMute, 'Annulée'),
};

String _ago(DateTime? d) {
  if (d == null) return '';
  final m = DateTime.now().difference(d).inMinutes;
  if (m < 60) return '${math.max(1, m)} min';
  if (m < 1440) return '${(m / 60).round()} h';
  final j = (m / 1440).round();
  return j < 30 ? tr('$j j') : shortDate(d.toLocal());
}

class _RecentOrders extends StatelessWidget {
  final List<SubOrder> orders;
  final bool loading;
  const _RecentOrders({required this.orders, required this.loading});
  @override
  Widget build(BuildContext context) {
    final rows = ([...orders]..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)))).take(5).toList();
    return _Card(Column(children: [
      Row(children: [
        Expanded(child: Text('Commandes récentes', style: sText(16, w: FontWeight.w500))),
        InkWell(
          onTap: () => context.go('/supplier/orders'),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Tout voir', style: sText(13, w: FontWeight.w500, c: sOrange)),
            const SizedBox(width: 3),
            const Icon(GsIcons.chevronRight, size: 14, color: sOrange),
          ]),
        ),
      ]),
      const SizedBox(height: 4),
      if (loading)
        for (var i = 0; i < 3; i++) const Padding(padding: EdgeInsets.only(top: 10), child: SSkeleton(48))
      else if (rows.isEmpty)
        const _Empty(GsIcons.inbox, "Aucune commande pour l'instant.")
      else
        for (final o in rows)
          InkWell(
            onTap: () => context.push('/supplier/orders/${o.id}'),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: sLine))),
              child: Row(children: [
                SThumb(o.primaryImage, size: 44, radius: 10, empty: GsIcons.package),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.raw(
                        o.items.isEmpty ? o.displayRef : '${o.items.first.productName}${o.itemsCount > 1 ? ' +${o.itemsCount - 1}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sText(14, w: FontWeight.w500)),
                    Text.raw('${amount(o.subtotalTnd)} TND · ${(o.buyerName ?? '').isEmpty ? tr('Client') : o.buyerName} · ${_ago(o.createdAt)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(13, c: sMute)),
                  ]),
                ),
                const SizedBox(width: 10),
                Builder(builder: (_) {
                  final s = _st[o.status] ?? _st['pending']!;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: s.$1, borderRadius: BorderRadius.circular(10)),
                    child: Text(s.$3, style: sText(12, w: FontWeight.w500, c: s.$2)),
                  );
                }),
              ]),
            ),
          ),
    ]));
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Empty(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Column(children: [
          Icon(icon, size: 26, color: sFaint),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: sText(13, c: sFaint)),
        ]),
      );
}
