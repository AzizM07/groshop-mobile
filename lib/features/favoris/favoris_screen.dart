import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/content_direction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../data/api/account_api.dart';
import '../../state/favorites_provider.dart'; // FAV_HEART_V36
import '../../data/api/products_api.dart';
import '../../data/models/product.dart';
import '../../state/cart_provider.dart';
import '../../widgets/page_kit.dart';
import '../../widgets/product_card.dart';
import '../messages/chat_parts.dart' show ChatLoadError;
import '../../widgets/neutral_refresh.dart';

const _orange = Color(0xFFFF7A2B);
const _ink = Color(0xFF0F1419);
const _mute = Color(0xFF6B7785);
const _faint = Color(0xFF9AA3AE);
const _line = Color(0xFFECEEF1);
const _green = Color(0xFF0F9D58);
const _danger = Color(0xFFDC2626);
const _bg = Color(0xFFF4F5F7);

String _fmt(num n) => (n).toStringAsFixed(2).replaceAll('.', ',');

class FavorisScreen extends ConsumerStatefulWidget {
  const FavorisScreen({super.key});
  @override
  ConsumerState<FavorisScreen> createState() => _FavorisScreenState();
}

class _FavorisScreenState extends ConsumerState<FavorisScreen> with LangReload<FavorisScreen> {
  @override
  void onLangChanged() => _load();

  List<Product>? _list; // favoris
  List<Product>? _reco;
  bool _editing = false, _drops = false, _failed = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final account = ref.read(accountApiProvider);
    final products = ref.read(productsApiProvider);
    account.favorites().then((d) { if (mounted) setState(() => _list = d); })
        .catchError((_) { if (mounted && _list == null) setState(() => _failed = true); });
    products.recommended().then((d) { if (mounted) setState(() => _reco = d); })
        .catchError((_) { if (mounted) setState(() => _reco = <Product>[]); });
  }

  Future<void> _removeOne(String id) async {
    setState(() {
      _list = (_list ?? const []).where((p) => p.id != id).toList();
      _selected.remove(id);
    });
    try {
      await ref.read(productsApiProvider).removeFavorite(id);
      ref.read(favoritesProvider.notifier).setLocal(id, false); // cœur des cartes à jour
    } catch (_) {/* optimiste : on garde le retrait local */}
  }

  Future<void> _removeSelected() async {
    final ids = _selected.toList();
    for (final id in ids) {
      await _removeOne(id);
    }
    if (mounted) setState(() { _selected.clear(); _editing = false; _drops = false; });
  }

  void _toggleSel(String id) => setState(() {
        _selected.contains(id) ? _selected.remove(id) : _selected.add(id);
      });

  bool get _allSelected => (_list?.isNotEmpty ?? false) && _selected.length == _list!.length;
  void _toggleAll() => setState(() {
        if (_allSelected) {
          _selected.clear();
        } else {
          _selected
            ..clear()
            ..addAll(_list!.map((p) => p.id));
        }
      });
  void _toggleEdit() => setState(() { _editing = !_editing; _selected.clear(); });

  @override
  Widget build(BuildContext context) {
    final loading = _list == null;
    final list = _list ?? const <Product>[];
    final reco = (_reco ?? const <Product>[]).take(10).toList();
    final isEmpty = !loading && list.isEmpty;
    final showList = !loading && list.isNotEmpty;
    final drops = list.where(_dropped).toList();
    final shown = _drops && drops.isNotEmpty ? drops : list;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageBar('Favoris',
                count: list.length,
                trailing: showList
                    ? TextButton(
                        onPressed: _toggleEdit,
                        child: Text(_editing ? 'Terminé' : 'Modifier',
                            style: AppTheme.body(size: 14, color: _editing ? _orange : _mute)),
                      )
                    : null),
            if (drops.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Row(children: [
                  _chip('Tous', !_drops, () => setState(() => _drops = false)),
                  const SizedBox(width: 7),
                  _chip('Prix baissé · ${drops.length}', _drops, () => setState(() => _drops = true)),
                ]),
              ),

            // ── Contenu ──
            Expanded(
              child: loading
                  ? _failed
                      ? ChatLoadError(onRetry: () { setState(() => _failed = false); _load(); })
                      : const _Skeleton()
                  : isEmpty
                      ? const _EmptyState()
                      : NeutralRefresh(
                          onRefresh: () async {
                            await _load();
                            await Future.delayed(const Duration(milliseconds: 600));
                          },
                          child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 24) + EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
                          children: [
                            for (final p in shown)
                              _FavRow(
                                key: ValueKey(p.id),
                                p: p,
                                editing: _editing,
                                selected: _selected.contains(p.id),
                                onToggleSel: () => _toggleSel(p.id),
                              ),
                            if (reco.isNotEmpty) _RecoSection(items: reco),
                          ],
                        ),
                        ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: (_editing && showList)
          ? _EditBar(
              allSelected: _allSelected,
              count: _selected.length,
              onToggleAll: _toggleAll,
              onRemove: _removeSelected,
            )
          : null,
    );
  }

  static bool _dropped(Product p) => p.oldPrice != null && p.oldPrice! > p.basePrice;

  Widget _chip(String label, bool on, VoidCallback tap) => GestureDetector(
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: on ? const Color(0xFFFFF1E8) : const Color(0xFFF2F3F5), borderRadius: BorderRadius.circular(99)),
          child: Text(label, style: AppTheme.body(size: 12.5, weight: on ? FontWeight.w600 : FontWeight.w400,
              color: on ? const Color(0xFFD4520A) : const Color(0xFF3D4853))),
        ),
      );
}

/// Ligne favori : photo · nom · boutique et minimum · prix · panier rond.
class _FavRow extends ConsumerStatefulWidget {
  final Product p;
  final bool editing;
  final bool selected;
  final VoidCallback onToggleSel;
  const _FavRow({
    super.key,
    required this.p,
    required this.editing,
    required this.selected,
    required this.onToggleSel,
  });
  @override
  ConsumerState<_FavRow> createState() => _FavRowState();
}

class _FavRowState extends ConsumerState<_FavRow> {
  bool _busy = false;
  bool _done = false;

  void _open() => context.push(widget.p.inMedical ? '/medical/produit/${widget.p.id}' : '/produit/${widget.p.id}');

  Future<void> _add() async {
    if (_busy) return;
    if (widget.p.priceLocked) return _open();
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await ref.read(cartProvider.notifier).add(widget.p.id, widget.p.moq ?? 1);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = ok;
    });
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Impossible d'ajouter au panier.")));
      return;
    }
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _done = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final img = p.primaryImage ?? '';
    final shop = (p.supplierName ?? '').trim();
    const empty = ColoredBox(color: _bg, child: Icon(GsIcons.package, color: _faint));
    return GestureDetector(
      onTap: widget.editing ? widget.onToggleSel : _open,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
        child: Row(children: [
          if (widget.editing) Padding(padding: const EdgeInsetsDirectional.only(end: 12), child: _Checkbox(checked: widget.selected)),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
                width: 95, height: 95,
                child: img.isEmpty
                    ? empty
                    : CachedNetworkImage(
                        cacheManager: AppImageCache.instance, imageUrl: img, fit: BoxFit.cover, memCacheWidth: 285,
                        placeholder: (_, __) => const ColoredBox(color: _bg), errorWidget: (_, __, ___) => empty)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 95),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.raw(p.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 14, color: _ink).copyWith(height: 1.35)),
                  const SizedBox(height: 3),
                  Text('${shop.isEmpty ? '' : '$shop · '}Min. ${p.moq ?? 1}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 12, color: _mute)),
                ]),
                Row(children: [
                  Expanded(
                    child: p.priceLocked
                        ? Text('Prix réservé', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _orange))
                        : Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                            Text.rich(TextSpan(
                                text: _fmt(p.priceRange.$1),
                                style: AppTheme.body(size: 17, weight: FontWeight.w600, color: _orange),
                                children: [TextSpan(text: ' TND', style: AppTheme.body(size: 11.5, color: _orange))])),
                            if (_FavorisScreenState._dropped(p))
                              Text(_fmt(p.oldPrice!),
                                  style: AppTheme.body(size: 12, color: _faint).copyWith(decoration: TextDecoration.lineThrough)),
                          ]),
                  ),
                  if (!widget.editing)
                    Semantics(
                      button: true,
                      label: tr('Ajouter au panier'),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _add,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 36, height: 36,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: _done ? _green : _orange),
                          child: Opacity(
                              opacity: _busy ? .5 : 1,
                              child: Icon(_done ? GsIcons.check : GsIcons.shoppingCart, size: 17, color: Colors.white)),
                        ),
                      ),
                    ),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Checkbox extends StatelessWidget {
  final bool checked;
  const _Checkbox({required this.checked});
  @override
  Widget build(BuildContext context) => Container(
        width: 22, height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: checked ? _orange : Colors.white,
          border: Border.all(color: checked ? _orange : const Color(0xFFCBD2D9), width: 2),
        ),
        child: checked ? const Icon(GsIcons.check, size: 13, color: Colors.white) : null,
      );
}

class _EditBar extends StatelessWidget {
  final bool allSelected;
  final int count;
  final VoidCallback onToggleAll;
  final VoidCallback onRemove;
  const _EditBar({required this.allSelected, required this.count, required this.onToggleAll, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: Colors.white,
          border: Border(top: BorderSide(color: _line)),
          boxShadow: [BoxShadow(color: Color(0x0F000000), blurRadius: 16, offset: Offset(0, -4))]),
      child: SafeArea(top: false, child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          GestureDetector(
            onTap: onToggleAll,
            behavior: HitTestBehavior.opaque,
            child: Row(children: [
              _Checkbox(checked: allSelected),
              const SizedBox(width: 8),
              Text('Tout', style: AppTheme.body(size: 14, color: _ink)),
            ]),
          ),
          const Spacer(),
          GestureDetector(
            onTap: count > 0 ? onRemove : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
              decoration: BoxDecoration(
                color: count > 0 ? _danger : const Color(0xFFE5E7EB),
                borderRadius: BorderRadius.circular(999)),
              child: Text(count > 0 ? 'Retirer ($count)' : 'Retirer',
                  style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
            ),
          ),
        ]),
      )),
    );
  }
}

class _RecoSection extends StatelessWidget {
  final List<Product> items;
  const _RecoSection({required this.items});

  @override
  Widget build(BuildContext context) {
    final left = <Widget>[], right = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      final card = Padding(padding: const EdgeInsets.only(bottom: 12), child: ProductCard(product: items[i]));
      (i.isEven ? left : right).add(card);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Recommandés pour vous', style: AppTheme.body(size: 17, weight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: left)),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: right)),
        ]),
      ]),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 22),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _line)),
            child: Column(children: [
              const Icon(GsIcons.package, size: 40, color: _faint),
              const SizedBox(height: 12),
              Text('Aucun produit en favori.', style: AppTheme.body(size: 15, color: _mute)),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () => context.go('/'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 11),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: _ink)),
                  child: Text('Explorer des produits',
                      style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _ink)),
                ),
              ),
            ]),
          ),
        ],
      );
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();
  @override
  Widget build(BuildContext context) {
    Widget box(double w, double h, [double r = 4]) => Container(
          width: w, height: h,
          decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(r)),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: List.generate(4, (_) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          box(95, 95, 10),
          const SizedBox(width: 12),
          Expanded(child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              box(double.infinity, 12),
              const SizedBox(height: 10),
              box(160, 12),
              const SizedBox(height: 18),
              box(120, 18),
            ]),
          )),
        ]),
      )),
    );
  }
}