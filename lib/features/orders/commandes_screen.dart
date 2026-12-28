import 'dart:async';
import 'package:groshop/core/gs_icons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/content_direction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../data/api/orders_api.dart';
import '../../widgets/page_kit.dart';
import '../../widgets/saved_list_kit.dart' show RowSkeleton, fmtTnd;
import '../messages/chat_parts.dart' show ChatLoadError;
import '../messages/open_shop_chat.dart';
import '../../widgets/neutral_refresh.dart';
import 'package:groshop/core/i18n/i18n.dart';

// ─────────────────────────── Helpers ───────────────────────────

const _blue = Color(0xFF1F8EFF);

/// Onglets : (id, libellé). `review` = commandes avec au moins un article à noter.
const _tabs = <(String, String)>[
  ('all', 'Toutes'),
  ('pending', 'En attente'),
  ('in_production', 'En préparation'),
  ('shipped', 'Expédiées'),
  ('delivered', 'Livrées'),
  ('review', 'À évaluer'),
];

Color _statusColor(String s) => switch (s) {
      'shipped' => _blue,
      'delivered' => _green,
      'cancelled' => kFaint,
      _ => kOrange,
    };

const _green = Color(0xFF0E9F6E);

const _pendingStatuses = {'pending', 'confirmed', 'call_confirmed'};

String _statusLabel(String s) => switch (s) {
      'pending' => 'En attente',
      'confirmed' || 'call_confirmed' => 'Confirmée',
      'in_production' => 'En préparation',
      'shipped' => 'Expédiée',
      'delivered' => 'Livrée',
      'cancelled' => 'Annulée',
      _ => s,
    };

DateTime? _parse(dynamic v) => DateTime.tryParse('${v ?? ''}')?.toLocal();

String _date(dynamic v) {
  final d = _parse(v);
  return d == null ? '' : shortDateYear(d);
}

String _dateTime(dynamic v) {
  final d = _parse(v);
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${shortDate(d)}, ${two(d.hour)}:${two(d.minute)}';
}

double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
int _int(dynamic v) => v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? 1);

List<Json> _items(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : const [];

class _Group {
  final String? name, slug, status;
  final List<Json> items;
  const _Group({this.name, this.slug, this.status, required this.items});
}

List<_Group> _groups(Json o) {
  final subs = o['sub_orders'];
  if (subs is List && subs.isNotEmpty) {
    return subs.whereType<Map>().map((s) => _Group(
          name: s['supplier_name'] as String?,
          slug: s['supplier_slug'] as String?,
          status: s['status'] as String?,
          items: _items(s['items']),
        )).toList();
  }
  final sup = o['supplier'];
  return [
    _Group(
      name: (sup is Map ? sup['name'] : o['supplier_name']) as String?,
      slug: (sup is Map ? sup['slug'] : o['supplier_slug']) as String?,
      status: o['status'] as String?,
      items: _items(o['items']),
    ),
  ];
}

// ─────────────────────────── Écran ───────────────────────────

class CommandesScreen extends ConsumerStatefulWidget {
  final String? initialTab;
  const CommandesScreen({super.key, this.initialTab});

  @override
  ConsumerState<CommandesScreen> createState() => _CommandesScreenState();
}

class _CommandesScreenState extends ConsumerState<CommandesScreen> with LangReload<CommandesScreen> {
  @override
  void onLangChanged() => _load();

  List<Json>? _orders;
  Map<String, Json> _reviewable = {}; // order_item_id → ligne to-review
  late String _tab;
  String? _busy;
  bool _failed = false;
  final _open = <String>{}; // suivis dépliés
  Timer? _poll;
  final _tabKeys = {for (final t in _tabs) t.$1: GlobalKey()};

  @override
  void initState() {
    super.initState();
    _tab = _tabs.any((t) => t.$1 == widget.initialTab) ? widget.initialTab! : 'all';
    _load();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) _load();
    });
  }

  void _showTab() {
    final c = _tabKeys[_tab]?.currentContext;
    if (c != null) Scrollable.ensureVisible(c, alignment: .5, duration: const Duration(milliseconds: 200));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final api = ref.read(ordersApiProvider);
    try {
      final res = await Future.wait([
        api.list(),
        api.toReview().catchError((_) => <Json>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _failed = false;
        _orders = res[0];
        _reviewable = {for (final r in res[1]) '${r['order_item_id']}': r};
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _showTab());
    } catch (_) {
      if (mounted && _orders == null) setState(() => _failed = true); // jamais « aucune commande » sur une panne
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  bool _matches(Json o, String tab) {
    final s = '${o['status'] ?? ''}';
    return switch (tab) {
      'all' => true,
      'pending' => _pendingStatuses.contains(s),
      'review' => _groups(o).any((g) => g.items.any((it) => _reviewable.containsKey('${it['id']}'))),
      _ => s == tab,
    };
  }

  Future<void> _act(Json o, Future<void> Function(OrdersApi, String) run, String done, String error) async {
    final id = '${o['id']}';
    setState(() => _busy = id);
    try {
      await run(ref.read(ordersApiProvider), id);
      await _load();
      if (mounted) _snack(done);
    } on OrderRefused catch (e) {
      if (mounted) _snack(e.reason.isEmpty ? error : e.reason);
    } catch (_) {
      if (mounted) _snack(error);
    }
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _cancel(Json o) async {
    if (!await askSheet(context,
        title: 'Annuler cette commande ?', confirm: 'Annuler la commande', back: 'Garder la commande')) return;
    if (!mounted) return;
    await _act(o, (api, id) => api.cancel(id), 'Commande annulée', "Impossible d'annuler la commande.");
  }

  Future<void> _confirm(Json o) async {
    if (!await askSheet(context,
        title: 'Avez-vous bien reçu votre commande ?', confirm: 'Confirmer la réception', back: 'Pas encore', danger: false)) return;
    if (!mounted) return;
    await _act(o, (api, id) => api.confirmReceipt(id), 'Réception confirmée. Merci !', 'Impossible de confirmer. Réessayez.');
  }

  // ─────────────── Build ───────────────

  @override
  Widget build(BuildContext context) {
    final all = _orders;
    final list = (all ?? const <Json>[]).where((o) => _matches(o, _tab)).toList();
    return Scaffold(
      backgroundColor: kPage,
      body: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const PageBar('Mes commandes', border: false),
          _tabBar(),
          Expanded(
            child: NeutralRefresh(
              onRefresh: _load,
              child: all == null
                  ? _failed
                      ? ChatLoadError(onRetry: () {
                          setState(() => _failed = false);
                          _load();
                        })
                      : const RowSkeleton(imageSize: 68)
                  : list.isEmpty
                      ? _empty(all.isNotEmpty)
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(8, 0, 8, 16 + MediaQuery.viewPaddingOf(context).bottom),
                          itemCount: list.length,
                          itemBuilder: (_, i) => _orderCard(list[i]),
                        ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _empty(bool others) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(8), children: [
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 18),
          child: Column(children: [
            Icon(_tab == 'review' ? GsIcons.star : GsIcons.package, size: 36, color: kFaint),
            const SizedBox(height: 10),
            Text(_tab == 'review' ? 'Aucun avis à laisser pour le moment.' : 'Aucune commande dans cette catégorie',
                textAlign: TextAlign.center, style: AppTheme.body(size: 15, weight: FontWeight.w500, color: kInk)),
            const SizedBox(height: 16),
            if (_tab != 'all' && others)
              PillButton('Voir toutes les commandes', onTap: () => setState(() => _tab = 'all'))
            else
              PillButton('Découvrir les produits', tone: PillTone.primary, onTap: () => context.go('/')),
          ]),
        ),
      ]);

  Widget _tabBar() => Container(
        decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: kLine))),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            for (final t in _tabs)
              // « À évaluer » reste caché tant qu'il est vide
              if (t.$1 != 'review' || _tab == 'review' || (_orders ?? const []).any((o) => _matches(o, 'review')))
                _tabItem(t, (_orders ?? const []).where((o) => _matches(o, t.$1)).length),
          ]),
        ),
      );

  Widget _tabItem((String, String) t, int n) {
    final on = _tab == t.$1;
    return GestureDetector(
      key: _tabKeys[t.$1],
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() => _tab = t.$1);
        WidgetsBinding.instance.addPostFrameCallback((_) => _showTab());
      },
      child: Container(
        margin: const EdgeInsetsDirectional.only(end: 18),
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 9),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: on ? kOrange : Colors.transparent, width: 2.5))),
        child: Row(children: [
          Text(t.$2, style: AppTheme.body(size: 13.5, weight: on ? FontWeight.w600 : FontWeight.w400, color: on ? kInk : kMute)),
          if (n > 0) ...[
            const SizedBox(width: 4),
            Text.raw('$n', style: AppTheme.body(size: 12, color: on ? kOrange : kFaint)),
          ],
        ]),
      ),
    );
  }

  Widget _orderCard(Json o) {
    final id = '${o['id']}';
    final status = '${o['status'] ?? ''}';
    final groups = _groups(o);
    final count = groups.fold<int>(0, (a, g) => a + g.items.fold<int>(0, (b, it) => b + _int(it['quantity'])));
    // Règle du serveur : l'acheteur annule seulement tant qu'AUCUN fournisseur n'a accepté sa commande.
    final canCancel = o['can_cancel'] is bool
        ? o['can_cancel'] as bool
        : status == 'pending' &&
            groups.every((g) => g.status == null || g.status == 'pending' || g.status == 'cancelled');
    final openStatus = _pendingStatuses.contains(status) || status == 'in_production';
    final shipped = status == 'shipped';
    final tracking = _open.contains(id);
    final busy = _busy == id;
    final first = groups.where((g) => (g.slug ?? '').isNotEmpty).firstOrNull;
    final returnUntil = status == 'delivered'
        ? _parse(o['delivered_at'] ?? o['updated_at'] ?? o['created_at'])?.add(const Duration(days: 7))
        : null;
    void toggle() => setState(() => tracking ? _open.remove(id) : _open.add(id));
    void contact() => openShopChat(context, ref, first?.slug, name: first?.name);

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, g) in groups.indexed) ...[
          if (i > 0) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: kLine)),
          Row(children: [
            const Icon(GsIcons.store, size: 14, color: kMute),
            const SizedBox(width: 5),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: (g.slug ?? '').isEmpty ? null : () => context.push('/fournisseur/${g.slug}'),
                child: Row(children: [
                  Flexible(
                    child: Text.raw(g.name ?? tr('Fournisseur'), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 13.5, weight: FontWeight.w600, color: kInk)),
                  ),
                  if ((g.slug ?? '').isNotEmpty) const Icon(GsIcons.chevronRight, size: 14, color: kFaint),
                ]),
              ),
            ),
            if (i == 0) ...[
              const SizedBox(width: 8),
              Text(_statusLabel(status), style: AppTheme.body(size: 12.5, color: _statusColor(status))),
            ],
          ]),
          const SizedBox(height: 9),
          if (i == 0 && shipped) _onTheWay(o, tracking, toggle),
          for (final it in g.items) _itemRow(it, (g.status ?? status) == 'delivered'),
        ],
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(
              child: Text(_date(o['created_at']), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 12, color: kFaint))),
          const SizedBox(width: 8),
          Text('Total ($count article${count > 1 ? 's' : ''})', style: AppTheme.body(size: 12.5, color: kMute)),
          const SizedBox(width: 4),
          Text.raw('${fmtTnd(_num(o['total_tnd']))} TND', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: kInk)),
        ]),
        if (returnUntil != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text("Éligible jusqu'au ${shortDateYear(returnUntil)}", style: AppTheme.body(size: 12, color: _green)),
          ),
        const SizedBox(height: 10),
        Wrap(alignment: WrapAlignment.end, spacing: 7, runSpacing: 7, children: [
          if (openStatus && canCancel) PillButton('Annuler', tone: PillTone.danger, onTap: busy ? null : () => _cancel(o)),
          if ((openStatus && !canCancel) || shipped) PillButton('Contacter', onTap: contact),
          if (status != 'cancelled' && !shipped)
            PillButton(tracking ? 'Masquer le suivi' : 'Suivre', active: tracking, onTap: toggle),
          PillButton('Détails', onTap: () => context.push('/commande/$id/confirmation')),
          if (shipped) PillButton('Confirmer la réception', tone: PillTone.primary, onTap: busy ? null : () => _confirm(o)),
        ]),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: tracking && status != 'cancelled' ? _Tracker(order: o) : const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }

  /// Bandeau « En route » d'une commande expédiée (déplie le suivi).
  Widget _onTheWay(Json o, bool open, VoidCallback toggle) {
    final eta = _parse(o['estimated_delivery_at'] ?? o['estimated_delivery_date'] ?? o['estimated_delivery']);
    final carrier = '${o['carrier_name'] ?? ''}'.trim();
    final more = eta != null
        ? ' · ${tr('arrivée prévue')} ${shortDate(eta)}'
        : carrier.isEmpty
            ? ''
            : ' · $carrier ${o['tracking_number'] ?? ''}'.trimRight();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xFFF6F7F9),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: toggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            child: Row(children: [
              const Icon(GsIcons.truck, size: 15, color: _blue),
              const SizedBox(width: 7),
              Expanded(
                child: Text.raw('${tr('En route')}$more', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 12.5, color: kInk)),
              ),
              Icon(open ? GsIcons.chevronDown : GsIcons.chevronRight, size: 14, color: kFaint),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _itemRow(Json it, bool delivered) {
    final pid = '${it['product_id'] ?? ''}';
    final removed = pid.isEmpty;
    final review = _reviewable['${it['id']}'];
    final img = '${it['product_image'] ?? ''}';
    final variant = '${it['variant'] ?? ''}';
    void open() => context.push('/produit/$pid');
    const noImage = Icon(GsIcons.package, size: 20, color: kFaint);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: removed ? null : open,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 68, height: 68,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                color: kPage, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFEFF1F4))),
            child: img.isEmpty
                ? noImage
                : CachedNetworkImage(
                    cacheManager: AppImageCache.instance, imageUrl: img, fit: BoxFit.cover, memCacheWidth: 204,
                    placeholder: (_, __) => const SizedBox.shrink(),
                    errorWidget: (_, __, ___) => noImage),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${it['product_name'] ?? 'Article'}', maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 13.5, color: removed ? kFaint : kInk).copyWith(height: 1.35)),
              if (variant.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(variant, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: kMute)),
                ),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(
                    child: Text.raw('${fmtTnd(_num(it['unit_price_tnd']))} TND',
                        style: AppTheme.body(size: 13.5, weight: FontWeight.w600, color: kInk))),
                Text.raw('×${_int(it['quantity'])}', style: AppTheme.body(size: 12.5, color: kFaint)),
              ]),
              const SizedBox(height: 7),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 7, runSpacing: 7, children: [
                  if (removed)
                    Text('Article supprimé', style: AppTheme.body(size: 12, color: kFaint))
                  else
                    PillButton('Racheter', onTap: open),
                  if (delivered && review != null)
                    PillButton('Laisser un avis', tone: PillTone.primary, onTap: () async {
                      final ok = await context.push<bool>('/avis', extra: review);
                      if (ok == true) _load();
                    }),
                  if (delivered && review == null && !removed)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(GsIcons.check, size: 13, color: _green),
                      const SizedBox(width: 4),
                      Text('Avis laissé', style: AppTheme.body(size: 12, color: _green)),
                    ]),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Suivi vertical déplié dans la carte (étapes et dates du site).
class _Tracker extends StatelessWidget {
  final Json order;
  const _Tracker({required this.order});

  static const _steps = <(String, String, String)>[
    ('pending', 'Commandée', 'created_at'),
    ('confirmed', 'Confirmée', 'confirmed_at'),
    ('in_production', 'Préparée', 'production_at'),
    ('shipped', 'Expédiée', 'shipped_at'),
    ('delivered', 'Livrée', 'delivered_at'),
  ];

  @override
  Widget build(BuildContext context) {
    var status = '${order['status'] ?? 'pending'}';
    if (status == 'call_confirmed') status = 'confirmed';
    final idx = _steps.indexWhere((s) => s.$1 == status).clamp(0, _steps.length - 1);
    final carrier = '${order['carrier_name'] ?? ''}', number = '${order['tracking_number'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, s) in _steps.indexed)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Column(children: [
                Container(
                  width: 14, height: 14,
                  margin: const EdgeInsets.only(top: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < idx ? _blue : Colors.white,
                      border: Border.all(color: i <= idx ? _blue : const Color(0xFFD5DAE1), width: 2)),
                  child: i < idx
                      ? const Icon(GsIcons.check, size: 8, color: Colors.white)
                      : i == idx
                          ? const CircleAvatar(radius: 2.5, backgroundColor: _blue)
                          : null,
                ),
                if (i < _steps.length - 1)
                  Expanded(
                      child: Container(
                          width: 2, margin: const EdgeInsets.symmetric(vertical: 2), color: i < idx ? _blue : const Color(0xFFE5E9EF))),
              ]),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: i == _steps.length - 1 ? 0 : 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Text(s.$2,
                          style: AppTheme.body(
                              size: 13, weight: i == idx ? FontWeight.w600 : FontWeight.w400, color: i <= idx ? kInk : kFaint)),
                    ),
                    Text(_dateTime(order[s.$3]).isNotEmpty ? _dateTime(order[s.$3]) : (i == idx ? 'En cours' : ''),
                        style: AppTheme.body(size: 11.5, color: kFaint)),
                  ]),
                ),
              ),
            ]),
          ),
        if (carrier.isNotEmpty || number.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text.raw(
                [if (carrier.isNotEmpty) '${tr('Transporteur')} : $carrier', if (number.isNotEmpty) '${tr('Suivi')} : $number'].join('  |  '),
                style: AppTheme.body(size: 12, color: kMute)),
          ),
      ]),
    );
  }
}
