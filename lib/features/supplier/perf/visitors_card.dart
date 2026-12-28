// « Vos visiteurs » : qui a vu la boutique, ses coordonnées si elles existent, et jusqu'où il est allé.
import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/dates.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/api/supplier_api.dart';
import 'perf_parts.dart';
import 'product_perf_table.dart' show SSearch;

typedef VisitorQuery = ({String who, String type, String sort, String q, int size});

final supplierVisitorsProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, VisitorQuery>((ref, k) => ref
    .read(supplierApiProvider)
    .visitors({'days': 30, 'who': k.who, 'type': k.type, 'sort': k.sort, if (k.q.isNotEmpty) 'q': k.q, 'page': 1, 'page_size': k.size}));
final _journeyProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, k) => ref.read(supplierApiProvider).visitorDetail(k));

const _stages = <int, (String, Color)>{
  1: ('A vu', Color(0xFF7B8490)),
  2: ('A exploré', Color(0xFF3B82F6)),
  3: ("S'intéresse", Color(0xFF8B5CF6)),
  4: ('Panier', Color(0xFFF59E0B)),
  5: ('A contacté', Color(0xFFFF8A00)),
  6: ('Client', Color(0xFF16A34A)),
};
const _events = {
  'view_description': 'A lu la description',
  'view_image': 'A regardé les images',
  'select_variant': 'A choisi une variante',
  'add_to_cart': 'Ajouté au panier',
  'contact_supplier': 'A contacté le fournisseur',
};

int _n(dynamic v) => v is num ? v.round() : int.tryParse('${v ?? ''}') ?? 0;
String _s(dynamic v) => '${v ?? ''}'.trim();

String _ago(dynamic iso) {
  final d = DateTime.tryParse('$iso');
  if (d == null) return '';
  final s = DateTime.now().difference(d).inSeconds;
  if (s < 90) return tr("à l'instant");
  if (s < 3600) return tr('il y a ${(s / 60).round()} min');
  if (s < 86400) return tr('il y a ${(s / 3600).round()} h');
  final j = (s / 86400).round();
  return j < 30 ? tr('il y a $j j') : shortDate(d.toLocal());
}

class VisitorsCard extends ConsumerStatefulWidget {
  /// Visiteurs uniques du mois (même chiffre que la carte « Visiteurs » du haut).
  final int? total;
  const VisitorsCard({super.key, this.total});
  @override
  ConsumerState<VisitorsCard> createState() => _VisitorsCardState();
}

class _VisitorsCardState extends ConsumerState<VisitorsCard> {
  bool _open = false;
  String _who = 'all', _type = 'all', _sort = 'recent', _q = '';
  int _size = 10;
  String? _shown;
  Timer? _wait;
  Map<String, dynamic>? _last;

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _set(VoidCallback f) => setState(() {
        f();
        _size = 10;
        _shown = null;
      });

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(supplierVisitorsProvider((who: _who, type: _type, sort: _sort, q: _q, size: _size)));
    if (async.valueOrNull != null) _last = async.value;
    final d = _last;
    final sm = d?['summary'] is Map ? d!['summary'] as Map : const {};
    final rows = (d?['results'] is List ? d!['results'] as List : const []).whereType<Map>().toList();
    return Container(
      decoration: sBox(r: 18),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Vos visiteurs', style: sText(17, w: FontWeight.w500)),
                  const SizedBox(height: 3),
                  Wrap(spacing: 5, children: [
                    if ((_open ? null : widget.total) != null || sm['total'] != null)
                      Text('${_open || widget.total == null ? _n(sm['total']) : widget.total} visiteurs ·', style: sText(13.5, c: sMute)),
                    Text(_open ? 'Fermer le détail' : 'Voir le détail', style: sText(13.5, w: FontWeight.w600, c: sOrange)),
                  ]),
                ]),
              ),
              Icon(_open ? GsIcons.chevronUp : GsIcons.chevronDown, size: 20, color: sMute),
            ]),
          ),
        ),
        if (_open) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(children: [
              for (final e in const {'all': 'Tous', 'users': 'Connectés', 'anon': 'Anonymes'}.entries)
                _pad(SChip(e.value, on: _who == e.key, onTap: () => _set(() => _who = e.key))),
              Container(width: 1, height: 18, color: sLine, margin: const EdgeInsetsDirectional.only(end: 6)),
              for (final e in const {'product': 'Pages produit', 'shop': 'Page boutique'}.entries)
                _pad(SChip(e.value, on: _type == e.key, onTap: () => _set(() => _type = _type == e.key ? 'all' : e.key))),
              _pad(SChip('Plus engagés',
                  on: _sort == 'engagement', onTap: () => _set(() => _sort = _sort == 'recent' ? 'engagement' : 'recent'))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
            child: SSearch(
                hint: 'Nom, e-mail, téléphone…',
                onChanged: (v) {
                  _wait?.cancel();
                  _wait = Timer(const Duration(milliseconds: 350), () {
                    if (mounted) _set(() => _q = v.trim());
                  });
                }),
          ),
          if (sm.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              child: Text('${_n(sm['logged_in'])} connectés · ${_n(sm['anonymous'])} anonymes · ${_n(sm['engaged'])} au panier ou plus',
                  style: sText(12.5, c: sMute)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            child: d == null
                ? async.hasError
                    ? Column(children: [
                        Text('Impossible de charger les visiteurs.', style: sText(14, c: sMute)),
                        const SizedBox(height: 10),
                        SButton('Réessayer', icon: GsIcons.refreshCw, onTap: () => ref.invalidate(supplierVisitorsProvider)),
                      ])
                    : const Column(children: [SSkeleton(96), SizedBox(height: 10), SSkeleton(96)])
                : AnimatedOpacity(
                    opacity: async.isLoading && async.valueOrNull == null ? .55 : 1,
                    duration: const Duration(milliseconds: 150),
                    child: Column(children: [
                      if (rows.isEmpty)
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Text('Aucun visiteur sur cette période.', style: sText(14, c: sMute))),
                      for (final v in rows) _visitor(v),
                      if (d['has_more'] == true)
                        Row(children: [Expanded(child: SButton('Voir plus', height: 40, onTap: () => setState(() => _size += 10)))]),
                    ]),
                  ),
          ),
        ],
      ]),
    );
  }

  Widget _pad(Widget w) => Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: w);

  Widget _visitor(Map v) {
    final key = '${v['key']}', anon = v['kind'] == 'anon', st = _stages[_n(v['stage'])] ?? _stages[1]!;
    final name = _s(v['name']), mail = _s(v['email']), phone = _s(v['phone']), pct = _n(v['engagement_pct']);
    final top = v['top_product'] is Map ? v['top_product'] as Map : null, open = _shown == key;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: sBox(r: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => setState(() => _shown = open ? null : key),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                    radius: 16,
                    backgroundColor: anon ? const Color(0xFFF1F3F5) : const Color(0xFFEAF2EC),
                    child: anon
                        ? const Icon(GsIcons.user, size: 16, color: Color(0xFF7B8490))
                        : Text.raw(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                            style: sText(13, w: FontWeight.w600, c: const Color(0xFF2F6B3F)))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    anon ? Text(name, style: sText(14, w: FontWeight.w600)) : Text.raw(name, style: sText(14, w: FontWeight.w600)),
                    if (anon)
                      Text('Non connecté', style: sText(12.5, c: sMute))
                    else if (mail.isNotEmpty)
                      Text.raw(mail, maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(12.5, c: sMute)),
                    if (v['contact_masked'] == true)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(GsIcons.lock, size: 11, color: sMute),
                        const SizedBox(width: 4),
                        Flexible(
                            child: Text('Coordonnées visibles après un ajout au panier, un message ou une commande',
                                style: sText(11.5, c: sMute, h: 1.3))),
                      ]),
                  ]),
                ),
                const SizedBox(width: 8),
                Text.raw(_ago(v['last_seen']), style: sText(12, c: sMute)),
              ]),
              if (phone.isNotEmpty)
                InkWell(
                  onTap: v['contact_masked'] == true ? null : () => launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(' ', ''))),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      const Icon(GsIcons.phone, size: 13, color: sOrange),
                      const SizedBox(width: 6),
                      Text.raw('\u200E$phone', style: sText(13, w: FontWeight.w500)),
                    ]),
                  ),
                ),
              const SizedBox(height: 9),
              ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(minHeight: 6, value: pct / 100, color: st.$2, backgroundColor: const Color(0xFFF1F0EC))),
              const SizedBox(height: 4),
              Text.raw('${tr(st.$1)} · $pct %', style: sText(12, w: FontWeight.w600, c: st.$2)),
              const SizedBox(height: 3),
              Text.raw(
                  [if (top != null) _s(top['name']), tr('${_n(v['views'])} vues'), if (_n(v['time_seconds']) > 0) spent(_n(v['time_seconds']))].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: sText(12.5, c: sMute, h: 1.35)),
            ]),
          ),
        ),
        if (open) _Journey(key),
      ]),
    );
  }
}

class _Journey extends ConsumerWidget {
  final String k;
  const _Journey(this.k);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(_journeyProvider(k));
    final list = (a.valueOrNull?['timeline'] is List ? a.value!['timeline'] as List : const []).whereType<Map>().take(30);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: const BoxDecoration(color: Color(0xFFFAF9F5), border: Border(top: BorderSide(color: sLine))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Parcours', style: sText(13, w: FontWeight.w600)),
        const SizedBox(height: 6),
        if (a.isLoading) const SSkeleton(40) else if (a.hasError) Text('Parcours indisponible.', style: sText(13, c: sMute)),
        for (final x in list)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 92, child: Text.raw(_ago(x['at']), style: sText(12, c: sMute))),
              Expanded(
                child: Text.raw(
                    x['type'] == 'event'
                        ? [tr(_events[x['event']] ?? _s(x['label'])), if (_s(x['product']).isNotEmpty) _s(x['product'])].join(' : ')
                        : [
                            x['page_type'] == 'supplier_shop'
                                ? tr('Page boutique')
                                : _s(x['product']).isEmpty
                                    ? tr('Page')
                                    : _s(x['product']),
                            if (_n(x['seconds']) > 0) spent(_n(x['seconds'])),
                          ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: sText(12.5, w: x['type'] == 'event' ? FontWeight.w500 : FontWeight.w400, c: x['type'] == 'event' ? const Color(0xFF7C3AED) : sInk)),
              ),
            ]),
          ),
      ]),
    );
  }
}
