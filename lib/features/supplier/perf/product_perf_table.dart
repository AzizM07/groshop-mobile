// Accueil fournisseur : tous ses produits, chiffre par chiffre, sur la période choisie (comme le site).
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/format.dart';
import '../../../data/api/supplier_api.dart';
import '../../../data/models/product_perf.dart';
import '../../../widgets/page_kit.dart' show pickOption;
import 'perf_parts.dart';
import 'product_sheet.dart';

const _cols = {
  'score': 'À améliorer', 'views': 'Vues', 'visitors': 'Visiteurs', 'seconds': 'Durée', 'likes': 'J’aime',
  'carts': 'Paniers', 'messages': 'Messages', 'orders': 'Commandes', 'sales': 'Ventes',
};
const _status = {'draft': 'Brouillon', 'pending_review': 'En attente', 'rejected': 'Refusé', 'approved': 'En ligne'};

String _norm(String s) {
  const a = 'àâäéèêëîïôöùûüç', b = 'aaaeeeeiioouuuc';
  var o = s.toLowerCase();
  for (var i = 0; i < a.length; i++) {
    o = o.replaceAll(a[i], b[i]);
  }
  return o;
}

String _cell(PerfRow r, String k) => switch (k) {
      'sales' => r.n.sales > 0 ? '${amount(r.n.sales)} TND' : '0',
      'seconds' => spent(r.n.seconds),
      _ => thousands(r[k].round()),
    };

class ProductPerfCard extends ConsumerStatefulWidget {
  const ProductPerfCard({super.key});
  @override
  ConsumerState<ProductPerfCard> createState() => _ProductPerfCardState();
}

class _ProductPerfCardState extends ConsumerState<ProductPerfCard> {
  static const _step = 5, _key = 'supplier_perf_period';
  PerfPeriod _period = const PerfPeriod('30d');
  String _sort = 'views', _q = '';
  int _shown = _step;
  PerfTable? _last;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final v = p.getString(_key);
      if (mounted && v != null && v != _period.period) setState(() => _period = PerfPeriod(v));
    });
  }

  void _setPeriod(PerfPeriod p) {
    setState(() => _period = p);
    if (p.period != null) SharedPreferences.getInstance().then((s) => s.setString(_key, p.period!));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(productTableProvider(_period));
    final fresh = async.valueOrNull;
    if (fresh != null) _last = fresh;
    final d = fresh ?? _last;
    if (d != null && d.rows.isEmpty) return const SizedBox.shrink();

    final needle = _norm(_q.trim());
    final up = _sort == 'score' ? 1 : -1;
    final rows = [...?d?.rows.where((r) => needle.isEmpty || _norm(r.name).contains(needle))]
      ..sort((a, b) {
        final c = a[_sort].compareTo(b[_sort]) * up;
        return c != 0 ? c : b.n.views - a.n.views;
      });

    return Container(
      decoration: sBox(r: 20),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Row(children: [
            const Icon(GsIcons.chartNoAxesColumn, size: 19, color: sOrange),
            const SizedBox(width: 9),
            Expanded(child: Text('Vos produits', style: sText(16, w: FontWeight.w600))),
            InkWell(
              borderRadius: BorderRadius.circular(19),
              onTap: () async {
                final v = await pickOption(context, title: 'Trier par', options: [for (final e in _cols.entries) (e.key, e.value)], value: _sort);
                if (v != null && mounted) setState(() => _sort = v);
              },
              child: Container(
                height: 38,
                constraints: const BoxConstraints(maxWidth: 150),
                padding: const EdgeInsetsDirectional.only(start: 14, end: 10),
                decoration: sBox(r: 19),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(_cols[_sort]!, maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(14))),
                  const SizedBox(width: 6),
                  const Icon(GsIcons.chevronDown, size: 16, color: sMute),
                ]),
              ),
            ),
          ]),
        ),
        if ((d?.rows.length ?? 0) > _step)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: SSearch(hint: 'Chercher un produit', onChanged: (v) => setState(() { _q = v; _shown = _step; })),
          ),
        PeriodPicker(value: _period, onChange: _setPeriod),
        AnimatedOpacity(
          opacity: d != null && fresh == null && !async.hasError ? .55 : 1,
          duration: const Duration(milliseconds: 150),
          child: d == null
              ? async.hasError
                  ? Padding(
                      padding: const EdgeInsets.all(26),
                      child: Column(children: [
                        Text('Les chiffres ne se chargent pas.', textAlign: TextAlign.center, style: sText(15)),
                        const SizedBox(height: 12),
                        SButton('Réessayer', icon: GsIcons.refreshCw, onTap: () => ref.invalidate(productTableProvider(_period))),
                      ]),
                    )
                  : const Padding(
                      padding: EdgeInsets.all(14),
                      child: Column(children: [SSkeleton(52), SizedBox(height: 10), SSkeleton(52), SizedBox(height: 10), SSkeleton(52)]))
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _Totals(d),
                  if (rows.isEmpty)
                    Padding(
                        padding: const EdgeInsets.all(26),
                        child: Text('Aucun produit à ce nom.', textAlign: TextAlign.center, style: sText(14.5, c: sMute))),
                  for (final (i, r) in rows.take(_shown).indexed)
                    _Row(r, sort: _sort, first: i == 0, onTap: () => openProductSheet(context, r.id, period: _period)),
                  if (rows.length > _step)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                      child: Row(children: [
                        if (_shown < rows.length)
                          Expanded(child: SButton('Voir plus (${rows.length - _shown})', height: 40, onTap: () => setState(() => _shown += _step * 2))),
                        if (_shown < rows.length && _shown > _step) const SizedBox(width: 8),
                        if (_shown > _step) Expanded(child: SButton('Réduire', height: 40, onTap: () => setState(() => _shown = _step))),
                      ]),
                    ),
                ]),
        ),
      ]),
    );
  }
}

/// Champ de recherche arrondi de l'espace fournisseur.
class SSearch extends StatefulWidget {
  final String hint;
  final String value;
  final ValueChanged<String> onChanged;
  final double height;
  const SSearch({super.key, required this.hint, required this.onChanged, this.value = '', this.height = 40});
  @override
  State<SSearch> createState() => _SSearchState();
}

class _SSearchState extends State<SSearch> {
  late final _c = TextEditingController(text: widget.value);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        height: widget.height,
        padding: const EdgeInsetsDirectional.only(start: 14, end: 4),
        decoration: sBox(r: widget.height / 2),
        child: Row(children: [
          const Icon(GsIcons.search, size: 16, color: sMute),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _c,
              textInputAction: TextInputAction.search,
              onChanged: (v) {
                widget.onChanged(v);
                setState(() {});
              },
              style: sText(15),
              decoration: InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: tr(widget.hint),
                  hintMaxLines: 1,
                  hintStyle: sText(14.5, c: sFaint)),
            ),
          ),
          if (_c.text.isNotEmpty)
            IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: tr('Effacer'),
                onPressed: () {
                  _c.clear();
                  widget.onChanged('');
                  setState(() {});
                },
                icon: const Icon(GsIcons.x, size: 16, color: sFaint)),
        ]),
      );
}

class _Totals extends StatelessWidget {
  final PerfTable d;
  const _Totals(this.d);
  @override
  Widget build(BuildContext context) {
    final c = d.totals, p = d.previous;
    final items = [
      ('views', 'Vues', thousands(c.views)),
      ('likes', 'J’aime', thousands(c.likes)),
      ('carts', 'Paniers', thousands(c.carts)),
      ('seconds', 'Durée moyenne', spent(c.seconds)),
      ('orders', 'Commandes', thousands(c.orders)),
      ('sales', 'Ventes', '${amount(c.sales)} TND'),
    ];
    Widget cell((String, String, String) e) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(13, c: sMute)),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              FittedBox(fit: BoxFit.scaleDown, child: Text.raw(e.$3, style: sText(17, w: FontWeight.w600, h: 1.3))),
              if (p != null) Trend(c[e.$1], p[e.$1]),
            ]),
          ]),
        );
    Widget line(Iterable<(String, String, String)> l) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, e) in l.indexed) ...[if (i > 0) const SizedBox(width: 8), cell(e)],
        ]);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.only(top: 14, bottom: 12),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: sLine))),
      child: Column(children: [line(items.take(3)), const SizedBox(height: 10), line(items.skip(3))]),
    );
  }
}

class _Row extends StatelessWidget {
  final PerfRow r;
  final String sort;
  final bool first;
  final VoidCallback onTap;
  const _Row(this.r, {required this.sort, required this.first, required this.onTap});
  static const _base = {
    'views': GsIcons.eye, 'likes': GsIcons.heart, 'carts': GsIcons.shoppingCart, 'seconds': GsIcons.clock3, 'orders': GsIcons.package,
  };
  @override
  Widget build(BuildContext context) {
    final extra = !_base.containsKey(sort) && sort != 'score';
    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 14),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: sLine))),
        child: Row(children: [
          SThumb(r.image),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.raw(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(14.5, w: FontWeight.w500, h: 1.35)),
              if (r.status != 'approved' || !r.inStock)
                Text(r.status == 'approved' ? 'Épuisé' : (_status[r.status] ?? r.status),
                    style: sText(12.5, c: r.status == 'approved' || r.status == 'rejected' ? sRed : sMute)),
              const SizedBox(height: 4),
              Wrap(spacing: 11, runSpacing: 2, children: [
                for (final e in _base.entries)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(e.value, size: 14, color: e.key == sort ? sOrange : const Color(0xFF8A919C)),
                    const SizedBox(width: 4),
                    Text.raw(_cell(r, e.key),
                        style: sText(13,
                            w: e.key == sort ? FontWeight.w600 : FontWeight.w400, c: r[e.key] > 0 ? sInk : const Color(0xFF8A919C))),
                  ]),
              ]),
              if (extra)
                Text.raw('${tr(_cols[sort]!)} : ${_cell(r, sort)}', style: sText(13, w: FontWeight.w600)),
            ]),
          ),
          const SizedBox(width: 12),
          ScoreRing(r.score),
        ]),
      ),
    );
  }
}
