import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../data/api/products_api.dart';
import '../../data/models/product.dart';
import '../../widgets/neutral_refresh.dart';
import '../../widgets/page_kit.dart';
import '../../widgets/product_card.dart';
import '../../widgets/search_header.dart';

// « Impression 3D & services » : la même page que groshop.tn/services sur téléphone.
const _brand = Color(0xFFFF8A00);
const _ink = Color(0xFF141414);

const _tabs = [
  ('', 'Tous', null),
  ('custom', 'Personnalisables', 'fixed_price'),
  ('quote', 'Sur devis', 'quote'),
];
const _sorts = [
  ('relevance', 'Pertinence'),
  ('-sold_count', 'Meilleures ventes'),
  ('base_price_tnd', 'Prix croissant'),
  ('-base_price_tnd', 'Prix décroissant'),
  ('-created_at', 'Nouveautés'),
];
const _delays = [('', 'Tous les délais'), ('3', '3 jours max.'), ('7', '7 jours max.'), ('14', '14 jours max.')];
const _moqs = [('', 'Toutes quantités'), ('10', 'Min. ≤ 10 pièces'), ('50', 'Min. ≤ 50 pièces'), ('100', 'Min. ≤ 100 pièces')];

class ServicesScreen extends ConsumerStatefulWidget {
  const ServicesScreen({super.key});
  @override
  ConsumerState<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends ConsumerState<ServicesScreen> {
  static const _size = 24;
  final _q = TextEditingController();
  final _scroll = ScrollController();
  List<Product> _items = [];
  int _total = 0, _offset = 0, _gen = 0;
  bool _loading = true, _failed = false, _searching = false;
  String _tab = '', _sort = 'relevance', _delay = '', _moq = '', _query = '';

  bool get _filtered => _tab.isNotEmpty || _delay.isNotEmpty || _moq.isNotEmpty || _query.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 2400) _more();
    });
  }

  @override
  void dispose() {
    _q.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Map<String, dynamic> _params(int offset) {
    final mode = _tabs.firstWhere((t) => t.$1 == _tab).$3;
    return {
      'category': 'impression-3d',
      'include_descendants': 1,
      'limit': _size,
      'offset': offset,
      'sort': _sort,
      if (mode != null) 'customization_mode': mode,
      if (_query.isNotEmpty) 'q': _query,
      if (_delay.isNotEmpty) 'max_delivery_days': _delay,
      if (_moq.isNotEmpty) 'max_moq': _moq,
    };
  }

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final r = await ref.read(productsApiProvider).catalog(_params(0), medical: false);
      if (!mounted || gen != _gen) return;
      setState(() {
        _items = r.items;
        _total = r.total;
        _offset = _size;
        _loading = false;
      });
    } catch (_) {
      if (mounted && gen == _gen) {
        setState(() {
          _loading = false;
          _failed = true;
          _items = [];
        });
      }
    }
  }

  Future<void> _more() async {
    if (_loading || _failed || _offset >= _total) return;
    final gen = _gen;
    _loading = true;
    try {
      final r = await ref.read(productsApiProvider).catalog(_params(_offset), medical: false);
      if (!mounted || gen != _gen) return;
      final seen = {for (final p in _items) p.id};
      setState(() {
        _items = [..._items, ...r.items.where((p) => seen.add(p.id))];
        _offset += _size;
      });
    } catch (_) {
      _offset = _total;
    } finally {
      if (gen == _gen) _loading = false;
    }
  }

  void _apply(VoidCallback change) {
    change();
    _load();
  }

  void _reset() => _apply(() {
        _tab = _delay = _moq = _query = '';
        _sort = 'relevance';
        _q.clear();
        _searching = false;
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: Column(children: [
          const SearchHeader(),
          Expanded(
            child: NeutralRefresh(
              onRefresh: _load,
              child: CustomScrollView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _banner()),
                  SliverToBoxAdapter(child: _bar()),
                  if (_loading && _items.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 24),
                      sliver: SliverGrid.count(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: .72,
                        children: [
                          for (var i = 0; i < 6; i++)
                            DecoratedBox(decoration: BoxDecoration(color: const Color(0xFFF4F5F7), borderRadius: BorderRadius.circular(14))),
                        ],
                      ),
                    )
                  else if (_items.isEmpty)
                    SliverToBoxAdapter(child: _empty())
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 28),
                      sliver: SliverMasonryGrid.count(
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 10,
                        childCount: _items.length,
                        itemBuilder: (_, i) => ProductCard(product: _items[i]),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ]),
      );

  /// Collée en haut, sur toute la largeur, comme celle des catégories.
  Widget _banner() => LayoutBuilder(
        builder: (_, c) => SizedBox(
          height: (c.maxWidth / 3).clamp(116.0, 170.0),
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Color(0xFF24211E)),
            Image.asset('assets/images/services_banner.webp', fit: BoxFit.cover, alignment: const Alignment(.58, -.1)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: AlignmentDirectional.centerStart,
                    end: AlignmentDirectional.centerEnd,
                    colors: [Color(0xDB12100E), Color(0x9912100E), Color(0x0012100E)],
                    stops: [0, .48, .84]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('Impression 3D & services', maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 21, weight: FontWeight.w700, color: Colors.white).copyWith(height: 1.12)),
                const SizedBox(height: 4),
                SizedBox(
                  width: 210,
                  child: Text('Vos idées, imprimées par des ateliers tunisiens.', maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 13, color: const Color(0xFFE6E1DA)).copyWith(height: 1.35)),
                ),
              ]),
            ),
          ]),
        ),
      );

  Widget _bar() => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFECEEF1)))),
            child: Row(children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final t in _tabs)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _tab == t.$1 ? null : () => _apply(() => _tab = t.$1),
                        child: Container(
                          height: 44,
                          margin: const EdgeInsetsDirectional.only(end: 20),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              border: Border(
                                  top: const BorderSide(color: Colors.transparent, width: 3),
                                  bottom: BorderSide(color: _tab == t.$1 ? _brand : Colors.transparent, width: 3))),
                          child: Text(t.$2,
                              style: AppTheme.body(
                                  size: 15,
                                  weight: _tab == t.$1 ? FontWeight.w600 : FontWeight.w500,
                                  color: _tab == t.$1 ? _ink : kMute)),
                        ),
                      ),
                  ]),
                ),
              ),
              IconButton(
                tooltip: tr(_searching ? 'Fermer' : "Rechercher dans l'impression 3D"),
                onPressed: () {
                  if (_searching && _query.isNotEmpty) {
                    _q.clear();
                    _apply(() {
                      _query = '';
                      _searching = false;
                    });
                  } else {
                    setState(() => _searching = !_searching);
                  }
                },
                icon: Icon(_searching ? GsIcons.x : GsIcons.search, size: 21, color: const Color(0xFF3A3A44)),
              ),
            ]),
          ),
          if (_searching)
            Container(
              height: 42,
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              padding: const EdgeInsetsDirectional.only(start: 14, end: 4),
              decoration: BoxDecoration(color: const Color(0xFFF4F5F7), borderRadius: BorderRadius.circular(99)),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _q,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (v) => _apply(() => _query = v.trim()),
                    style: AppTheme.body(size: 16, color: _ink),
                    decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        hintText: tr('Porte-clés, plaque prénom, pièce…'),
                        hintStyle: AppTheme.body(size: 15, color: kFaint)),
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    _apply(() => _query = _q.text.trim());
                  },
                  child: Container(
                    width: 46,
                    height: 34,
                    decoration: BoxDecoration(color: _brand, borderRadius: BorderRadius.circular(99)),
                    child: const Icon(GsIcons.search, size: 17, color: Colors.white),
                  ),
                ),
              ]),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Row(children: [
              _filter('Trier', _sorts, _sort, 'relevance', (v) => _sort = v),
              _filter('Délai', _delays, _delay, '', (v) => _delay = v),
              _filter('Quantité', _moqs, _moq, '', (v) => _moq = v),
              if (_filtered || _sort != 'relevance')
                TextButton(onPressed: _reset, child: Text('Réinitialiser', style: AppTheme.body(size: 13.5, weight: FontWeight.w500, color: kMute))),
            ]),
          ),
          if (_items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text('$_total ${_total > 1 ? 'produits' : 'produit'}', style: AppTheme.body(size: 13, color: kMute)),
            ),
        ]),
      );

  Widget _filter(String title, List<(String, String)> options, String value, String off, ValueChanged<String> set) {
    final on = value != off;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Material(
        color: on ? const Color(0xFFFFF6EC) : const Color(0xFFF4F5F7),
        shape: StadiumBorder(side: BorderSide(color: on ? _brand : Colors.transparent)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () async {
            final v = await pickOption(context, title: title, options: options, value: value);
            if (v != null && v != value) _apply(() => set(v));
          },
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Row(children: [
              Text(on ? options.firstWhere((o) => o.$1 == value).$2 : title,
                  style: AppTheme.body(size: 13.5, weight: FontWeight.w500, color: on ? _ink : const Color(0xFF3F4650))),
              const SizedBox(width: 5),
              Icon(GsIcons.chevronDown, size: 15, color: on ? _brand : const Color(0xFF8A929C)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _empty() {
    final (IconData icon, String title, String text, String label, VoidCallback tap) = _failed
        ? (GsIcons.wifiOff, 'Impossible de charger les produits', 'Vérifiez votre connexion puis réessayez.', 'Réessayer', _load)
        : _filtered
            ? (GsIcons.search, 'Aucun produit ne correspond', 'Essayez un autre mot-clé ou retirez un filtre.', 'Réinitialiser', _reset)
            : (
                GsIcons.printer,
                'Les premiers ateliers arrivent bientôt',
                "Vous avez un atelier d'impression 3D ? Mettez vos produits en vente sur GROSHOP.",
                'Devenir fournisseur',
                () => openExternal(context, '/devenir-fournisseur')
              );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 40),
      child: Column(children: [
        CircleAvatar(radius: 32, backgroundColor: const Color(0xFFF4F2EF), child: Icon(icon, size: 28, color: _ink)),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: AppTheme.body(size: 17, weight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 6),
        Text(text, textAlign: TextAlign.center, style: AppTheme.body(size: 14, color: const Color(0xFF6B665F)).copyWith(height: 1.5)),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: tap,
          style: FilledButton.styleFrom(
              backgroundColor: _ink,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Text(label, style: AppTheme.body(size: 14, weight: FontWeight.w600, color: Colors.white)),
        ),
      ]),
    );
  }
}
