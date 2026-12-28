// Mes produits : liste compacte du site sur téléphone (note sur 100, vues, ventes, stock, conseil).
import 'package:dio/dio.dart' show Dio, Options;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api/network_error.dart';
import '../../data/api/supplier_api.dart';
import '../../data/models/supplier_models.dart';
import '../../widgets/neutral_refresh.dart';
import '../../widgets/no_connection_view.dart';
import '../../widgets/page_kit.dart' show pickOption;
import 'perf/perf_parts.dart';
import 'perf/product_perf_table.dart' show SSearch;
import 'perf/product_sheet.dart';

const _filters = {
  'all': 'Tous', 'approved': 'En ligne', 'pending_review': 'En attente', 'draft': 'Brouillons', 'rejected': 'Refusés',
};
const _sorts = {'views': 'Plus vus', 'score': 'À améliorer', 'sold': 'Plus vendus', 'recent': 'Récents'};
const _page = 20;

const _status = <String, (String, Color)>{
  'draft': ('Brouillon', sMute),
  'pending_review': ('En attente', sOrange),
  'approved': ('En ligne', sGreen),
  'rejected': ('Refusé', sRed),
};

class SupplierProductsScreen extends ConsumerStatefulWidget {
  /// Filtre ouvert depuis l'accueil (« 2 produits refusés »…).
  final String? filter;
  const SupplierProductsScreen({super.key, this.filter});

  @override
  ConsumerState<SupplierProductsScreen> createState() => _SupplierProductsScreenState();
}

class _SupplierProductsScreenState extends ConsumerState<SupplierProductsScreen> {
  late String _filter = _filters.containsKey(widget.filter) ? widget.filter! : 'all';
  String _q = '', _sort = 'views';
  int _shown = _page;
  // Changements faits ici, affichés tout de suite (le serveur confirme ensuite).
  final Map<String, bool> _stockOverride = {};
  final Set<String> _removed = {};
  String? _busyId;
  bool _exporting = false;

  /// Excel du catalogue (Photo · Nom · Référence · Prix · Statut · Stock), généré par le
  /// serveur ; le navigateur du téléphone télécharge le fichier (lien signé, 10 min).
  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await ref.read(supplierApiProvider).exportLink();
      // EXPORT_V108 : on télécharge le fichier dans l'app puis on ouvre la feuille de partage.
      final url = '${AppConfig.apiBaseUrl}$path';
      try {
        final dir = await getTemporaryDirectory();
        final day = DateTime.now().toIso8601String().substring(0, 10);
        final file = '${dir.path}/produits-groshop-$day.xlsx';
        await Dio().download(url, file, options: Options(receiveTimeout: const Duration(seconds: 120)));
        await SharePlus.instance.share(ShareParams(
          files: [XFile(file, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
          text: 'Catalogue GROSHOP',
        ));
      } catch (_) {
        // secours : l'ancien comportement (navigateur du téléphone)
        final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        if (!ok) _snack('Export impossible. Réessayez.');
      }
    } catch (e) {
      _snack(e is SupplierApiError ? e.message : 'Export impossible. Réessayez.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _toggleStock(MyProduct p) async {
    if (_busyId != null) return;
    final next = !p.inStock;
    setState(() {
      _busyId = p.id;
      _stockOverride[p.id] = next;
    });
    try {
      await ref.read(supplierApiProvider).setInStock(p.id, next);
      _snack(next ? 'Marqué en stock' : 'Marqué épuisé');
    } catch (e) {
      if (mounted) setState(() => _stockOverride[p.id] = !next);
      _snack(e is SupplierApiError ? e.message : 'Pas enregistré, réessayez.');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(MyProduct p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer ce produit ?'),
        content: Text.rich(TextSpan(children: [
          TextSpan(text: p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: '\n\n${tr('Il sera supprimé définitivement, avec ses photos, prix et variantes.')}'),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Supprimer', style: TextStyle(color: sRed)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busyId = p.id);
    try {
      await ref.read(supplierApiProvider).deleteProduct(p.id);
      if (mounted) setState(() => _removed.add(p.id));
      ref.invalidate(supplierMyProductsProvider);
      _snack('Produit supprimé');
    } catch (e) {
      _snack(e is SupplierApiError ? e.message : 'Suppression impossible.');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  void _openMenu(MyProduct p) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: sLine, borderRadius: BorderRadius.circular(2)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
                child: Text.raw(p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppTheme.body(size: 15, weight: FontWeight.w700, color: sInk)),
              ),
              ListTile(
                leading: const Icon(GsIcons.pencil, color: sInk),
                title: const Text('Modifier'),
                onTap: () {
                  Navigator.pop(c);
                  _openProduct(p);
                },
              ),
              ListTile(
                leading: Icon(p.inStock ? GsIcons.shoppingCart : GsIcons.package,
                    color: p.inStock ? Color(0xFFF25C6E) : sGreen),
                title: Text(p.inStock ? 'Marquer épuisé' : 'Remettre en stock'),
                onTap: () {
                  Navigator.pop(c);
                  _toggleStock(p);
                },
              ),
              if (p.status == 'approved')
                ListTile(
                  leading: const Icon(GsIcons.eye, color: sInk),
                  title: const Text('Voir la fiche en ligne'),
                  onTap: () {
                    Navigator.pop(c);
                    context.push('/produit/${p.id}');
                  },
                ),
              ListTile(
                leading: const Icon(GsIcons.trash2, color: sRed),
                title: const Text('Supprimer', style: TextStyle(color: sRed)),
                onTap: () {
                  Navigator.pop(c);
                  _delete(p);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(supplierMyProductsProvider);
    ref.invalidate(productNotesProvider);
    try {
      await ref.read(supplierMyProductsProvider.future);
    } catch (_) {}
  }

  void _openProduct(MyProduct p) => context.push('/supplier/products/${p.id}/edit');

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(supplierMyProductsProvider);
    if (async.hasError && !async.hasValue && isNetworkError(async.error)) {
      return ColoredBox(color: Colors.white, child: NoConnectionView(onRetry: () => ref.invalidate(supplierMyProductsProvider)));
    }
    final items = [
      for (final p in async.valueOrNull ?? const <MyProduct>[])
        if (!_removed.contains(p.id)) _stockOverride.containsKey(p.id) ? p.copyWith(inStock: _stockOverride[p.id]) : p,
    ];
    int count(String s) => s == 'all' ? items.length : items.where((p) => p.status == s).length;
    final q = _q.trim().toLowerCase();
    final rows = [
      for (final p in items)
        if ((_filter == 'all' || p.status == _filter) && (q.isEmpty || p.name.toLowerCase().contains(q))) p,
    ]..sort((a, b) {
        // Une note de l'équipe à traiter passe toujours devant.
        if (a.noteOpen != b.noteOpen) return a.noteOpen ? -1 : 1;
        return switch (_sort) {
          'score' => (a.score ?? 100).compareTo(b.score ?? 100),
          'sold' => b.soldCount.compareTo(a.soldCount),
          'recent' => b.createdAt.compareTo(a.createdAt),
          _ => (b.viewCount ?? 0).compareTo(a.viewCount ?? 0),
        };
      });
    final shown = rows.length > _shown ? _shown : rows.length;

    final head = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text('Mes produits', maxLines: 1, style: sText(22, w: FontWeight.w600, h: 1.25))),
                const SizedBox(height: 2),
                Text('${count('approved')} en ligne sur ${items.length}', style: sText(13, c: sMute)),
              ]),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: tr('Exporter'),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _exporting ? null : _export,
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: sBox(r: 14),
                  child: _exporting
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: sOrange))
                      : const Icon(GsIcons.download, size: 19, color: sInk),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: sOrange,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => context.push('/supplier/products/new'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    const Icon(GsIcons.plus, size: 18, color: Colors.white),
                    const SizedBox(width: 6),
                    Text('Ajouter', style: sText(14, w: FontWeight.w600, c: Colors.white, h: 1.4)),
                  ]),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 14),
          SSearch(
              hint: 'Rechercher un produit…',
              height: 44,
              onChanged: (v) => setState(() {
                    _q = v;
                    _shown = _page;
                  })),
        ]),
      ),
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          for (final e in _filters.entries)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: SChip(e.value,
                  count: '${count(e.key)}',
                  on: e.key == _filter,
                  height: 38,
                  onTap: () => setState(() {
                        _filter = e.key;
                        _shown = _page;
                      })),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: Row(children: [
          Expanded(child: Text('Chiffres depuis la mise en ligne', style: sText(13, c: sMute, h: 1.3))),
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () async {
              final v = await pickOption(context, title: 'Trier par', options: [for (final e in _sorts.entries) (e.key, e.value)], value: _sort);
              if (v != null && mounted) setState(() => _sort = v);
            },
            child: Container(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
              decoration: sBox(r: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(_sorts[_sort]!, style: sText(13)),
                const SizedBox(width: 6),
                const Icon(GsIcons.chevronDown, size: 15, color: sMute),
              ]),
            ),
          ),
        ]),
      ),
    ]);

    final Widget list;
    if (async.isLoading && !async.hasValue) {
      list = SliverList.builder(
          itemCount: 6, itemBuilder: (_, __) => const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: SSkeleton(96)));
    } else if (async.hasError && !async.hasValue) {
      list = SliverToBoxAdapter(
          child: _State(GsIcons.triangleAlert, 'Impossible de charger vos produits', 'Vérifiez votre connexion puis réessayez.',
              action: 'Réessayer', onTap: () => ref.invalidate(supplierMyProductsProvider)));
    } else if (rows.isEmpty) {
      list = SliverToBoxAdapter(
          child: items.isEmpty
              ? _State(GsIcons.packagePlus, 'Aucun produit', 'Ajoutez votre premier produit : il sera vu partout en Tunisie.',
                  action: 'Ajouter un produit', onTap: () => context.push('/supplier/products/new'))
              : const _State(GsIcons.searchX, 'Aucun résultat', 'Essayez une autre recherche.'));
    } else {
      list = SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: DecoratedSliver(
          decoration: sBox(),
          sliver: SliverList.builder(
            itemCount: shown + (rows.length > shown ? 1 : 0),
            itemBuilder: (_, i) {
              if (i == shown) {
                return Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                    child: SButton('Voir plus', height: 42, onTap: () => setState(() => _shown += _page)));
              }
              final p = rows[i];
              return _ProductRow(
                key: ValueKey(p.id),
                p,
                first: i == 0,
                busy: _busyId == p.id,
                onTap: () => _openProduct(p),
                onMenu: () => _openMenu(p),
                onStock: () => _toggleStock(p),
              );
            },
          ),
        ),
      );
    }

    return ColoredBox(
      color: Colors.white,
      child: NeutralRefresh(
        onRefresh: _refresh,
        child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
          SliverToBoxAdapter(child: head),
          list,
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ]),
      ),
    );
  }
}

class _State extends StatelessWidget {
  final IconData icon;
  final String title, text;
  final String? action;
  final VoidCallback? onTap;
  const _State(this.icon, this.title, this.text, {this.action, this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
        child: Column(children: [
          Icon(icon, size: 34, color: sFaint),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: sText(16, w: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: sText(13.5, c: sMute, h: 1.45)),
          if (action != null) ...[const SizedBox(height: 16), SButton(action!, main: true, onTap: onTap)],
        ]),
      );
}

/// Conseil sous la ligne, calculé avec les vraies données du produit (mêmes règles que le site).
(String, Color)? _advice(MyProduct p) {
  final views = p.viewCount ?? 0, sold = p.soldCount;
  if (p.status == 'pending_review') return ('En attente de validation par l’équipe.', sBlue);
  if (p.status == 'draft') return ('Brouillon : terminez la fiche pour la publier.', sMute);
  if (p.status != 'approved') return null;
  if (!p.inStock) return ('Épuisé : remettez-le en stock pour recevoir des commandes.', sRed);
  if (views >= 100 && sold == 0) return ('$views vues, aucune vente : vérifiez le prix et les photos.', sOrange);
  if (views < 20) return ('Peu de visiteurs : améliorez le titre et la catégorie.', sMute);
  if (sold > 0) return (sold > 1 ? 'Bon rythme : $sold vendus.' : 'Bon rythme : 1 vendu.', sGreen);
  return null;
}

class _ProductRow extends StatelessWidget {
  final MyProduct p;
  final bool first, busy;
  final VoidCallback onTap, onMenu, onStock;
  const _ProductRow(this.p,
      {super.key, required this.first, required this.busy, required this.onTap, required this.onMenu, required this.onStock});

  @override
  Widget build(BuildContext context) {
    final st = _status[p.status] ?? _status['draft']!, adv = _advice(p), sc = p.inStock ? sGreen : sRed;
    Widget stat(IconData i, Color c, String v, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 15, color: c),
          const SizedBox(width: 5),
          Text.raw(v, style: sText(15, w: FontWeight.w600)),
          const SizedBox(width: 4),
          Text(label, style: sText(12, c: sMute)),
        ]);
    return InkWell(
      onTap: onTap,
      onLongPress: onMenu,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 14),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: sLine))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            SThumb(p.primaryImage, size: 56, empty: GsIcons.package),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.raw(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: sText(15, w: FontWeight.w600, h: 1.25)),
                const SizedBox(height: 3),
                Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text.rich(
                      TextSpan(text: amount(p.basePriceTnd), children: [TextSpan(text: ' TND', style: sText(11, c: sMute))]),
                      style: sText(15, w: FontWeight.w600, c: sOrange)),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 7, height: 7, decoration: BoxDecoration(color: st.$2, shape: BoxShape.circle)),
                    const SizedBox(width: 5),
                    Text(st.$1, style: sText(12, w: FontWeight.w600, c: st.$2)),
                  ]),
                ]),
              ]),
            ),
            if (p.score != null)
              Tooltip(
                message: tr('Voir la note et les conseils'),
                child: InkResponse(
                    radius: 26,
                    onTap: () => openProductSheet(context, p.id, tab: 'note'),
                    child: Padding(padding: const EdgeInsets.all(3), child: ScoreRing(p.score!, size: 42))),
              ),
            InkResponse(
                radius: 22,
                onTap: onMenu,
                child: Semantics(
                    label: tr('Actions'),
                    child: const SizedBox(width: 32, height: 44, child: Icon(GsIcons.ellipsisVertical, size: 20, color: sMute)))),
          ]),
          const SizedBox(height: 10),
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
            stat(GsIcons.eye, sBlue, thousands(p.viewCount ?? 0), 'vues'),
            stat(GsIcons.shoppingBag, sViolet, thousands(p.soldCount), 'vendus'),
            stat(GsIcons.star, const Color(0xFFF59E0B), p.ratingAvg > 0 ? p.ratingAvg.toStringAsFixed(1).replaceAll('.', ',') : '–', 'note'),
            Tooltip(
              message: tr(p.inStock ? 'Toucher pour marquer épuisé' : 'Toucher pour remettre en stock'),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: busy ? null : onStock,
                child: Opacity(
                  opacity: busy ? .5 : 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(GsIcons.package, size: 15, color: sc),
                      const SizedBox(width: 5),
                      Text(p.inStock ? 'En stock' : 'Épuisé', style: sText(13, w: FontWeight.w600, c: sc)),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
          if (adv != null)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(adv.$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: sText(13, w: FontWeight.w500, c: adv.$2, h: 1.3))),
          if (p.status == 'rejected')
            _box(const Color(0xFFFEF2F2), const Color(0xFFFECACA), null, 'Refusé', p.teamNote, const Color(0xFFB91C1C),
                more: 'Voir pourquoi et corriger')
          else if (p.noteOpen)
            _box(Colors.white, sOrange, const NoteMark(), "Note de l'équipe", p.teamNote, sInk),
        ]),
      ),
    );
  }

  Widget _box(Color bg, Color line, Widget? mark, String title, String text, Color c, {String? more}) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: sBox(r: 12, bg: bg, line: line),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (mark != null) ...[mark, const SizedBox(width: 9)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: sText(13, w: FontWeight.w600, c: c)),
              if (text.isNotEmpty)
                Text.raw(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: sText(13, c: more == null ? const Color(0xFF4B5563) : const Color(0xFF7F1D1D), h: 1.4)),
              if (more != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(more, style: sText(13, w: FontWeight.w600, c: c))),
            ]),
          ),
        ]),
      );
}
