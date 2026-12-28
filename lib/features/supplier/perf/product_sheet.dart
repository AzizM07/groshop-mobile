// La fiche d'un produit pour son fournisseur : caractéristiques, chiffres de la période, note et conseils.
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/dates.dart';
import 'package:groshop/core/format.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:share_plus/share_plus.dart';
import '../../../data/api/supplier_api.dart';
import '../../../data/models/product_perf.dart';
import 'perf_parts.dart';
import 'product_score.dart';

Future<void> openProductSheet(BuildContext context, String id, {PerfPeriod period = const PerfPeriod('30d'), String tab = 'infos'}) =>
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => ProductSheetPage(id: id, period: period, tab: tab)));

List<Map> _maps(dynamic v) => (v is List ? v : const []).whereType<Map>().toList();
num _n(dynamic v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
String _s(dynamic v) => '${v ?? ''}'.trim();

class ProductSheetPage extends ConsumerStatefulWidget {
  final String id, tab;
  final PerfPeriod period;
  const ProductSheetPage({super.key, required this.id, required this.period, this.tab = 'infos'});
  @override
  ConsumerState<ProductSheetPage> createState() => _ProductSheetPageState();
}

class _ProductSheetPageState extends ConsumerState<ProductSheetPage> {
  late PerfPeriod _period = widget.period;
  late String _tab = widget.tab;
  Map<String, dynamic>? _last;

  void _edit([String? field]) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push('/supplier/products/${widget.id}/edit${field == null ? '' : '?champ=$field'}');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(productSheetProvider((widget.id, _period)));
    if (async.valueOrNull != null) _last = async.value;
    final d = _last;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(children: [
          Container(
            height: 54,
            padding: const EdgeInsetsDirectional.only(start: 18, end: 6),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: sLine))),
            child: Row(children: [
              Expanded(
                  child: Text.raw(d == null ? tr('Fiche du produit') : _s(d['name']),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(16, w: FontWeight.w600))),
              IconButton(tooltip: tr('Fermer'), onPressed: () => Navigator.of(context).pop(), icon: const Icon(GsIcons.x, size: 21, color: sInk)),
            ]),
          ),
          Expanded(
            child: d != null
                ? _body(d, busy: async.isLoading && async.valueOrNull == null)
                : async.hasError
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text('Les chiffres ne se chargent pas.', textAlign: TextAlign.center, style: sText(16)),
                            const SizedBox(height: 16),
                            SButton('Réessayer',
                                main: true, icon: GsIcons.refreshCw, onTap: () => ref.invalidate(productSheetProvider((widget.id, _period)))),
                          ]),
                        ),
                      )
                    : ListView(padding: const EdgeInsets.all(16), children: const [
                        SSkeleton(128), SizedBox(height: 14), SSkeleton(46), SizedBox(height: 14), SSkeleton(220),
                      ]),
          ),
        ]),
      ),
    );
  }

  Widget _body(Map<String, dynamic> d, {required bool busy}) {
    final online = d['status'] == 'approved', stock = d['in_stock'] != false, score = _n(d['score']).round();
    final price = _n(d['price']);
    final images = [for (final u in (d['images'] is List ? d['images'] as List : const [])) '$u'];
    Widget dot(bool on, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? const Color(0xFF12B76A) : const Color(0xFFE5484D))),
          const SizedBox(width: 6),
          Text(label, style: sText(13.5, c: sMute)),
        ]);
    final tabs = {'infos': 'Caractéristiques', 'chiffres': 'Chiffres', 'note': 'Note $score · conseils'};
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Photos(images),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.raw(_s(d['name']), style: sText(17, w: FontWeight.w600, h: 1.35)),
                const SizedBox(height: 6),
                price > 0
                    ? Text.rich(TextSpan(text: amount(price), children: [TextSpan(text: ' TND', style: sText(13, w: FontWeight.w500, c: sOrange))]),
                        style: sText(20, w: FontWeight.w600, c: sOrange))
                    : Text('Prix à définir', style: sText(18, w: FontWeight.w600, c: sOrange)),
                const SizedBox(height: 6),
                Wrap(spacing: 12, runSpacing: 2, children: [
                  dot(online, const {'draft': 'Brouillon', 'pending_review': 'En attente', 'rejected': 'Refusé', 'approved': 'En ligne'}[d['status']] ?? ''),
                  dot(stock, stock ? 'En stock' : 'Épuisé'),
                ]),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: SButton('Modifier', icon: GsIcons.penLine, main: true, onTap: _edit)),
            if (online) ...[
              const SizedBox(width: 8),
              Expanded(
                  child: SButton('Voir en ligne', icon: GsIcons.externalLink, onTap: () {
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.push('/produit/${widget.id}');
              })),
            ],
          ]),
        ]),
      ),
      Container(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: sLine))),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [
          for (final e in tabs.entries)
            Expanded(
              flex: e.key == 'chiffres' ? 3 : 5,
              child: InkWell(
                onTap: () => setState(() => _tab = e.key),
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: _tab == e.key ? sOrange : Colors.transparent))),
                  child: FittedBox(
                      child: Text(e.value,
                          style: sText(14, w: _tab == e.key ? FontWeight.w600 : FontWeight.w400, c: _tab == e.key ? sOrange : sMute))),
                ),
              ),
            ),
        ]),
      ),
      if (_tab == 'infos') _Features(d, onDuplicate: (id) {
        final router = GoRouter.of(context);
        Navigator.of(context).pop();
        router.push('/supplier/products/$id/edit');
      }),
      if (_tab == 'chiffres')
        AnimatedOpacity(
          opacity: busy ? .55 : 1,
          duration: const Duration(milliseconds: 150),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 14),
            PeriodPicker(value: _period, pad: 16, onChange: (p) => setState(() => _period = p)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_Tiles(d), _Funnel(d), _Curve(d)]),
            ),
          ]),
        ),
      if (_tab == 'note') _Score(d, onEdit: _edit, onRestocked: () => ref.invalidate(productSheetProvider((widget.id, _period)))),
    ]);
  }
}

class _Photos extends StatefulWidget {
  final List<String> images;
  const _Photos(this.images);
  @override
  State<_Photos> createState() => _PhotosState();
}

class _PhotosState extends State<_Photos> {
  int _i = 0;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 128,
        child: Column(children: [
          SThumb(widget.images.isEmpty ? null : widget.images[_i], size: 128, radius: 16),
          if (widget.images.length > 1) ...[
            const SizedBox(height: 6),
            Row(children: [
              for (var k = 0; k < 4; k++) ...[
                if (k > 0) const SizedBox(width: 5),
                Expanded(
                  child: k >= widget.images.length
                      ? const SizedBox.shrink()
                      : GestureDetector(
                          onTap: () => setState(() => _i = k),
                          child: Container(
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9), border: Border.all(width: 2, color: k == _i ? sOrange : Colors.transparent)),
                            child: SThumb(widget.images[k], size: 24, radius: 7),
                          ),
                        ),
                ),
              ],
            ]),
          ],
        ]),
      );
}

/* ── Note et conseils ── */
class _Score extends ConsumerStatefulWidget {
  final Map<String, dynamic> d;
  final void Function([String?]) onEdit;
  final VoidCallback onRestocked;
  const _Score(this.d, {required this.onEdit, required this.onRestocked});
  @override
  ConsumerState<_Score> createState() => _ScoreState();
}

class _ScoreState extends ConsumerState<_Score> {
  String _done = '';
  bool _busy = false;

  Future<void> _act(Tip t) async {
    final id = '${widget.d['id']}';
    if (t.act == 'share') {
      await SharePlus.instance.share(ShareParams(text: '${_s(widget.d['name'])}\nhttps://groshop.tn/produit/$id'));
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(supplierApiProvider).setInStock(id, true);
      ref.invalidate(supplierMyProductsProvider);
      ref.invalidate(productTableProvider);
      widget.onRestocked();
      _done = 'Produit remis en stock.';
    } catch (_) {
      _done = 'Pas enregistré. Réessayez.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d, score = _n(d['score']).round(), advice = _maps(d['advice']);
    final restock = advice.any((a) => a['key'] == 'restock');
    final tips = [
      for (final a in advice) ?adviceTip(a),
      for (final k in (d['issues'] is List ? d['issues'] as List : const []))
        if (!(k == 'stock' && restock)) ?issueTip('$k'),
    ];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ScoreRing(score, size: 72),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(scoreLevel(score), style: sText(16, w: FontWeight.w600)),
              Text(score == 100 ? 'Rien à corriger : 100 sur 100.' : '$score sur 100. Suivez les conseils pour gagner des points.',
                  style: sText(13.5, c: sMute, h: 1.45)),
            ]),
          ),
        ]),
        const SizedBox(height: 8),
        Opacity(
          opacity: _busy ? .55 : 1,
          child: Column(children: [
            for (final (i, t) in tips.indexed)
              TipRow(t,
                  first: i == 0,
                  action: t.act == 'restock' ? 'Remettre' : t.act == 'share' ? 'Partager' : t.field != null ? 'Corriger' : null,
                  onTap: _busy ? null : t.act != null ? () => _act(t) : t.field != null ? () => widget.onEdit(t.field) : null),
          ]),
        ),
        if (_done.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_done, style: sText(14))),
        if (d['status'] == 'approved' && tips.any((t) => t.field != null))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Après une modification, le produit quitte le site le temps de notre validation.', style: sText(13, c: sMute, h: 1.5)),
          ),
      ]),
    );
  }
}

/* ── Chiffres ── */
class _Tiles extends StatelessWidget {
  final Map<String, dynamic> d;
  const _Tiles(this.d);
  @override
  Widget build(BuildContext context) {
    final c = PerfNumbers.fromJson(d['current'] is Map ? d['current'] as Map : const {});
    final p = d['previous'] is Map ? PerfNumbers.fromJson(d['previous'] as Map) : null;
    final rows = <(String, String, IconData, String, String)>[
      ('views', 'Vues', GsIcons.eye, thousands(c.views), ''),
      ('visitors', 'Visiteurs', GsIcons.users, thousands(c.visitors), ''),
      ('seconds', 'Durée', GsIcons.clock3, spent(c.seconds), ''),
      ('likes', 'J’aime', GsIcons.heart, thousands(c.likes), ''),
      ('carts', 'Paniers', GsIcons.shoppingCart, thousands(c.carts), ''),
      ('messages', 'Messages', GsIcons.messageCircle, thousands(c.messages), ''),
      ('orders', 'Commandes', GsIcons.package, thousands(c.orders), c.units > 0 ? '${c.units} pièces' : ''),
      ('sales', 'Ventes', GsIcons.wallet, amount(c.sales), 'TND'),
    ];
    Widget tile((String, String, IconData, String, String) r) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
            decoration: sBox(r: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(r.$3, size: 15, color: sOrange),
                const SizedBox(width: 6),
                Flexible(child: Text(r.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(13, c: sMute))),
              ]),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, child: Text.raw(r.$4, style: sText(20, w: FontWeight.w600, h: 1.2))),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 17),
                child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (r.$5.isNotEmpty) Text(r.$5, style: sText(12, c: sMute)),
                  if (p != null) Trend(c[r.$1], p[r.$1]),
                ]),
              ),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < rows.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 8),
        IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [tile(rows[i]), const SizedBox(width: 8), tile(rows[i + 1])])),
      ],
      const SizedBox(height: 10),
      Text('En ce moment : dans ${_n(d['in_carts_now'])} paniers, ${_n(d['likes_total'])} J’aime au total.', style: sText(13.5, c: sMute, h: 1.5)),
    ]);
  }
}

/// Vues → paniers → commandes : où les acheteurs s'arrêtent.
class _Funnel extends StatelessWidget {
  final Map<String, dynamic> d;
  const _Funnel(this.d);
  @override
  Widget build(BuildContext context) {
    final c = PerfNumbers.fromJson(d['current'] is Map ? d['current'] as Map : const {});
    if (c.views == 0) return const SizedBox.shrink();
    final rows = [('Vues', c.views, sOrange), ('Paniers', c.carts, sViolet), ('Commandes', c.orders, const Color(0xFF12B76A))];
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Du regard à la commande', style: sText(14.5, w: FontWeight.w500)),
        for (final (i, r) in rows.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              SizedBox(width: 84, child: Text(r.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(13.5, c: sMute))),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                      minHeight: 10,
                      value: r.$2 == 0 ? 0 : (r.$2 / c.views).clamp(.015, 1).toDouble(),
                      color: r.$3,
                      backgroundColor: const Color(0xFFF3F2EE)),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 84,
                child: Text.raw(
                    '${thousands(r.$2)}${i > 0 ? ' · ${(r.$2 / c.views * 100).clamp(0, 100).toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')} %' : ''}',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    style: sText(13.5)),
              ),
            ]),
          ),
      ]),
    );
  }
}

class _Curve extends StatefulWidget {
  final Map<String, dynamic> d;
  const _Curve(this.d);
  @override
  State<_Curve> createState() => _CurveState();
}

class _CurveState extends State<_Curve> {
  int? _at;
  @override
  Widget build(BuildContext context) {
    final curve = widget.d['curve'] is Map ? widget.d['curve'] as Map : const {};
    final pts = [for (final p in _maps(curve['points'])) (DateTime.tryParse('${p['date']}') ?? DateTime(2026), _n(p['views']).round())];
    if (pts.length < 2) return const SizedBox.shrink();
    final month = curve['by'] == 'month', max = pts.fold(1, (m, p) => p.$2 > m ? p.$2 : m), any = pts.any((p) => p.$2 > 0);
    String label(DateTime d) => month ? longDate(d).split(' ').skip(2).join(' ') : shortDate(d);
    final at = _at != null && _at! < pts.length ? pts[_at!] : null;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(children: [
        Row(children: [
          Expanded(child: Text(month ? 'Vues par mois' : 'Vues par jour', style: sText(14.5, w: FontWeight.w500))),
          at != null
              ? Text.raw('${label(at.$1)} : ${thousands(at.$2)}', style: sText(13.5, c: sMute))
              : Text('Maximum : ${any ? max : 0}', style: sText(13.5, c: sMute)),
        ]),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(children: [
            LayoutBuilder(builder: (_, box) {
              void pick(Offset o) => setState(() => _at = (o.dx / box.maxWidth * pts.length).floor().clamp(0, pts.length - 1).toInt());
              return GestureDetector(
                onTapDown: (e) => pick(e.localPosition),
                onHorizontalDragUpdate: (e) => pick(e.localPosition),
                child: Container(
                  height: 96,
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: sLine))),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (final (i, p) in pts.indexed)
                      Expanded(
                        child: Container(
                          margin: EdgeInsets.symmetric(horizontal: pts.length > 45 ? .5 : 1.5),
                          height: p.$2 > 0 ? (p.$2 / max * 94).clamp(4, 94).toDouble() : 2,
                          decoration: BoxDecoration(
                              color: (p.$2 > 0 ? sOrange : sLine).withOpacity(_at == null || _at == i ? 1 : .45),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                        ),
                      ),
                  ]),
                ),
              );
            }),
            const SizedBox(height: 5),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text.raw(label(pts.first.$1), style: sText(12, c: sMute)),
              Text.raw(label(pts.last.$1), style: sText(12, c: sMute)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/* ── Caractéristiques ── */
class _Features extends StatefulWidget {
  final Map<String, dynamic> d;
  final ValueChanged<String> onDuplicate;
  const _Features(this.d, {required this.onDuplicate});
  @override
  State<_Features> createState() => _FeaturesState();
}

class _FeaturesState extends State<_Features> {
  bool _more = false;
  @override
  Widget build(BuildContext context) {
    final d = widget.d, f = d['features'] is Map ? d['features'] as Map : const {};
    final s = f['shipping'] is Map ? f['shipping'] as Map : const {};
    final moq = _n(f['moq']).round();
    var unit = _s(f['unit']).isEmpty ? 'unité' : _s(f['unit']);
    if (moq > 1 && !RegExp(r'(s|x|kg)$', caseSensitive: false).hasMatch(unit)) unit = '${unit}s';
    String shipping() {
      final p = amount(_n(s['price']));
      return switch (s['mode']) {
        'store' => '${tr('Forfait de la boutique : $p TND')}${_n(s['free_over']) > 0 ? ' (${tr('offert dès ${amount(_n(s['free_over']))} TND')})' : ''}',
        'flat' => '$p TND',
        'tiered' => [for (final x in _maps(s['tiers'])) '${tr('dès ${_n(x['min_qty'])}')} : ${amount(_n(x['price']))} TND'].join(' · '),
        _ => tr('Gratuite'),
      };
    }

    String day(dynamic v) => DateTime.tryParse('$v') == null ? '' : shortDateYear(DateTime.parse('$v').toLocal());
    final n = (d['images'] is List ? d['images'] as List : const []).length, rc = _n(f['rating_count']).round();
    final rows = <(String, String)>[
      (tr('Catégorie'), tr(_s(f['category']))),
      (tr('Quantité minimum'), f['is_retail'] == true ? tr('Vendu à la pièce') : tr('$moq $unit')),
      (tr('Marque'), _s(f['brand'])),
      (tr('Référence'), _s(f['reference'])),
      for (final c in _maps(f['choices'])) (_s(c['name']), (c['values'] is List ? c['values'] as List : const []).join(', ')),
      for (final x in _maps(f['specs'])) (_s(x['k']), _s(x['v'])),
      (tr('Délai de livraison'), tr('${_n(f['delivery_days'])} jours')),
      (tr('Frais de livraison'), shipping()),
      (tr('Photos et vidéo'), tr(f['has_video'] == true ? '$n photos et une vidéo' : '$n photos')),
      (tr('Avis des acheteurs'), rc > 0 ? '${_n(f['rating']).toStringAsFixed(1).replaceAll('.', ',')} / 5 ($rc)' : tr('Pas encore d’avis')),
      (tr('Ajouté le'), day(f['created_at'])),
      (tr('Modifié le'), day(f['updated_at'])),
    ].where((r) => r.$2.isNotEmpty).toList();
    final desc = _s(f['description']), long = desc.length > 220;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_maps(f['tiers']).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in _maps(f['tiers']))
                Container(
                  constraints: const BoxConstraints(minWidth: 104),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: sBox(r: 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('dès ${_n(t['min_qty'])}', style: sText(13, c: sMute)),
                    Text.raw('${amount(_n(t['price']))} TND', style: sText(16, w: FontWeight.w600)),
                    if (_n(t['old_price']) > 0)
                      Text.raw(amount(_n(t['old_price'])), style: sText(13, c: sMute).copyWith(decoration: TextDecoration.lineThrough)),
                  ]),
                ),
            ]),
          ),
        for (final (i, r) in rows.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: Color(0xFFF3F2EE)))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: Text.raw(r.$1, style: sText(14, c: sMute, h: 1.4))),
              const SizedBox(width: 12),
              Expanded(flex: 3, child: Text.raw(r.$2, style: sText(14, w: FontWeight.w500, h: 1.4))),
            ]),
          ),
        if (desc.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Description', style: sText(14.5, w: FontWeight.w500)),
          const SizedBox(height: 4),
          Text.raw(long && !_more ? '${desc.substring(0, 220).trimRight()}…' : desc, style: sText(14.5, h: 1.6)),
          if (long)
            InkWell(
              onTap: () => setState(() => _more = !_more),
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(_more ? 'Réduire' : 'Lire la suite', style: sText(14, w: FontWeight.w600, c: sOrange))),
            ),
        ],
        if (_maps(d['duplicates']).isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Même nom dans votre boutique', style: sText(14, w: FontWeight.w500)),
          for (final x in _maps(d['duplicates']))
            InkWell(
              onTap: () => widget.onDuplicate('${x['id']}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  const Icon(GsIcons.link2, size: 14, color: sOrange),
                  const SizedBox(width: 6),
                  Expanded(child: Text.raw(_s(x['name']), style: sText(14, c: sOrange))),
                ]),
              ),
            ),
        ],
      ]),
    );
  }
}
