import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/format.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../data/api/products_api.dart';
import '../../data/models/category.dart';
import '../../data/models/product.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';
import '../../widgets/neutral_refresh.dart';
import '../../widgets/page_kit.dart' show pickOption;
import '../../widgets/page_tracker.dart';
import '../search/pick_search_image.dart';

// GROSHOP Médical : la même page que groshop.tn/medical sur téléphone.
const _sky = Color(0xFFCFE5FE);
const _orange = Color(0xFFFF6A00);
const _ink = Color(0xFF0B1626);
const _mute = Color(0xFF56657A);
const _pale = Color(0xFFEEF4FB);
const _chip = Color(0xFFD8EAFE);
const _packsSlug = 'dentaire-packs';
const _dir = 'assets/images/medical';

/// Visuels des rayons (fichier, fond) dans l'ordre d'affichage du site.
const _warm = [Color(0xFFFF9A2E), Color(0xFFFF6A00)];
const _blue = [Color(0xFF7DBBFF), Color(0xFF3F8FF5)];
const _visuals = <String, (String, List<Color>)>{
  'dentaire-turbines': ('turbines', [_chip, _chip]),
  'dentaire-contre-angles': ('contre-angles', _warm),
  'dentaire-lampes': ('lampes', [_chip, _chip]),
  'dentaire-endodontie': ('endodontie', [_chip, _chip]),
  'dentaire-implantologie': ('implantologie', [_chip, _chip]),
  'dentaire-fraises': ('fraises', _blue),
  'dentaire-loupes': ('loupes', [_chip, _chip]),
  'dentaire-consommables': ('consommables', [_chip, _chip]),
  'dentaire-detartrage': ('detartrage', [_chip, _chip]),
  'dentaire-orthodontie': ('orthodontie', _warm),
};

const _white = {'endodontie', 'implantologie', 'loupes', 'detartrage'};

class _Rayon {
  final String slug, name, fullName;
  final int count;
  final String? photo; // photo du 1er produit, pour un rayon sans visuel
  const _Rayon(this.slug, this.name, this.fullName, this.count, this.photo);
}

/// « Implantologie & chirurgie » → « Implantologie »
String _short(String n) =>
    n.split(RegExp(r'\s+&\s+')).first.replaceAll(RegExp(r'\s+dentaires?$', caseSensitive: false), '');

/// Rayons qui contiennent des produits (les vides sont cachés), une fois par session.
final _rayonsProvider = FutureProvider<List<_Rayon>>((ref) async {
  final api = ref.read(productsApiProvider);
  final root = (await api.allCategories()).where((c) => c.slug == ProductsApi.medicalRootSlug).firstOrNull;
  final leaves = <Category>[
    for (final c in root?.children ?? const <Category>[]) ...(c.children.isEmpty ? [c] : c.children),
  ];
  final all = await Future.wait(leaves.map((c) async {
    try {
      final r = await api.catalog({'category': c.slug, 'include_descendants': 1, 'sort': '-sold_count', 'limit': 1});
      return _Rayon('${c.slug}', _short(c.name), c.name, r.total, r.items.firstOrNull?.primaryImage);
    } catch (_) {
      return _Rayon('${c.slug}', _short(c.name), c.name, 0, null);
    }
  }));
  final order = _visuals.keys.toList();
  int rank(_Rayon r) => r.slug == _packsSlug ? 999 : (order.contains(r.slug) ? order.indexOf(r.slug) : 500);
  return all.where((r) => r.count > 0).toList()..sort((a, b) => rank(a) - rank(b));
});

const _sorts = [
  ('relevance', 'Pertinence'),
  ('-sold_count', 'Meilleures ventes'),
  ('base_price_tnd', 'Prix croissant'),
  ('-base_price_tnd', 'Prix décroissant'),
  ('-created_at', 'Nouveautés'),
];
const _moqs = [('', 'Toutes quantités'), ('10', 'Min. ≤ 10'), ('50', 'Min. ≤ 50'), ('100', 'Min. ≤ 100')];

class MedicalScreen extends ConsumerStatefulWidget {
  final String category, query;
  final bool typing; // ouvre la page avec le clavier
  const MedicalScreen({super.key, this.category = '', this.query = '', this.typing = false});
  @override
  ConsumerState<MedicalScreen> createState() => _MedicalScreenState();
}

class _MedicalScreenState extends ConsumerState<MedicalScreen> {
  static const _size = 24;
  late final _search = TextEditingController(text: widget.query);
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _listKey = GlobalKey();

  List<Product> _items = [];
  List<Product>? _news;
  int _total = 0, _offset = 0, _gen = 0;
  bool _loading = true, _failed = false;
  String _sort = 'relevance', _moq = '';

  bool get _browsing => widget.category.isNotEmpty || widget.query.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
    if (!_browsing) _loadNews();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 2400) _more();
    });
    if (widget.typing) WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Map<String, dynamic> _params(int offset) => {
        'category': widget.category.isEmpty ? ProductsApi.medicalRootSlug : widget.category,
        'include_descendants': 1,
        'limit': _size,
        'offset': offset,
        'sort': _sort,
        if (widget.query.isNotEmpty) 'q': widget.query,
        if (_moq.isNotEmpty) 'max_moq': _moq,
      };

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final r = await ref.read(productsApiProvider).catalog(_params(0));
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
          _failed = _items.isEmpty;
        });
      }
    }
  }

  Future<void> _more() async {
    if (_loading || _failed || _offset >= _total) return;
    final gen = _gen;
    _loading = true;
    try {
      final r = await ref.read(productsApiProvider).catalog(_params(_offset));
      if (!mounted || gen != _gen) return;
      final seen = {for (final p in _items) p.id};
      setState(() {
        _items = [..._items, ...r.items.where((p) => seen.add(p.id))];
        _offset += _size;
      });
    } catch (_) {
      _offset = _total; // on s'arrête là : « tirer pour rafraîchir » relance
    } finally {
      if (gen == _gen) _loading = false;
    }
  }

  Future<void> _loadNews() async {
    try {
      final r = await ref
          .read(productsApiProvider)
          .catalog({'category': ProductsApi.medicalRootSlug, 'include_descendants': 1, 'sort': '-created_at', 'limit': 24});
      if (mounted) setState(() => _news = r.items);
    } catch (_) {
      if (mounted) setState(() => _news = const []);
    }
  }

  void _submit(String v) {
    final q = v.trim();
    _focus.unfocus();
    if (q == widget.query) return;
    final to = q.isEmpty ? '/medical' : '/medical?q=${Uri.encodeQueryComponent(q)}';
    _browsing ? context.pushReplacement(to) : context.push(to);
  }

  void _set({String? sort, String? moq}) {
    setState(() {
      _sort = sort ?? _sort;
      _moq = moq ?? _moq;
    });
    _load();
  }

  void _toRayon(String slug) {
    final to = slug.isEmpty ? '/medical' : '/medical?cat=${Uri.encodeQueryComponent(slug)}';
    if (slug.isEmpty) {
      context.canPop() ? context.pop() : context.go(to);
    } else {
      _browsing ? context.pushReplacement(to) : context.push(to);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rayons = ref.watch(_rayonsProvider).valueOrNull ?? const <_Rayon>[];
    final packs = rayons.where((r) => r.slug == _packsSlug).firstOrNull;
    final active = rayons.where((r) => r.slug == widget.category).firstOrNull;
    final news = _news?.where((p) => packs == null || p.categoryName != packs.fullName).take(4).toList();

    return PageTracker(
      pageType: widget.query.isNotEmpty
          ? 'medical_search'
          : widget.category.isNotEmpty
              ? 'medical_rayon'
              : 'medical_home',
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(children: [
          _header(),
          Expanded(
            child: NeutralRefresh(
              onRefresh: () async {
                ref.invalidate(_rayonsProvider);
                await Future.wait([_load(), if (!_browsing) _loadNews()]);
              },
              child: CustomScrollView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (!_browsing) ...[
                    SliverToBoxAdapter(child: _hero()),
                    if (rayons.isNotEmpty) SliverToBoxAdapter(child: _rail(rayons)),
                    if (news == null || news.isNotEmpty) ...[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 8, 6),
                          child: Row(children: [
                            Expanded(child: _h2('Nouveautés')),
                            TextButton(
                              onPressed: () {
                                _set(sort: '-created_at');
                                final c = _listKey.currentContext;
                                if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350));
                              },
                              child: Text('Tout voir',
                                  style: AppTheme.body(size: 15, weight: FontWeight.w600, color: _ink)
                                      .copyWith(decoration: TextDecoration.underline)),
                            ),
                          ]),
                        ),
                      ),
                      _grid(news, 4),
                    ],
                    if (packs != null) SliverToBoxAdapter(child: _packs(packs)),
                  ] else if (rayons.isNotEmpty)
                    SliverToBoxAdapter(child: _chips(rayons)),
                  SliverToBoxAdapter(key: _listKey, child: _listHead(active)),
                  if (_failed || (!_loading && _items.isEmpty))
                    SliverToBoxAdapter(child: _empty())
                  else
                    _grid(_loading && _items.isEmpty ? null : _items, 6),
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  // ── En-tête bleu : les deux logos, panier, recherche ──
  Widget _header() {
    final supplier = ref.watch(authProvider.select((a) => a.valueOrNull?.isSupplier ?? false));
    final count = ref.watch(cartProvider.select((c) => c.count));
    final back = _browsing || !(ModalRoute.of(context)?.isFirst ?? true);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Container(
        color: _sky,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 5, 12, 9),
            child: Column(children: [
              Row(children: [
                if (back)
                  Semantics(
                    button: true,
                    label: tr('Retour'),
                    child: InkResponse(
                      radius: 22,
                      onTap: () => context.canPop() ? context.pop() : context.go('/'),
                      child: const SizedBox(width: 34, height: 44, child: Icon(GsIcons.chevronLeft, size: 25, color: _ink)),
                    ),
                  )
                else
                  const SizedBox(width: 4),
                Expanded(
                  child: Row(children: [
                    Flexible(
                      child: GestureDetector(
                          onTap: () => context.go('/'), child: Image.asset('$_dir/logo_groshop.webp', height: 27, fit: BoxFit.contain)),
                    ),
                    Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 8), color: const Color(0xFF8FAACB)),
                    Flexible(
                      child: GestureDetector(
                          onTap: () => context.go('/medical'),
                          child: Image.asset('$_dir/logo_medical.webp', height: 41, fit: BoxFit.contain)),
                    ),
                  ]),
                ),
                if (!supplier)
                  FilledButton(
                    onPressed: () => context.go('/panier'),
                    style: FilledButton.styleFrom(
                        backgroundColor: _orange,
                        shape: const StadiumBorder(),
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 14)),
                    child: Text(count > 0 ? '${tr('Panier')}  $count' : 'Panier',
                        style: AppTheme.body(size: 15, weight: FontWeight.w600, color: Colors.white)),
                  ),
              ]),
              const SizedBox(height: 4),
              Container(
                height: 46,
                padding: const EdgeInsetsDirectional.only(start: 18, end: 3),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(23)),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      focusNode: _focus,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _submit,
                      style: AppTheme.body(size: 16, color: _ink),
                      decoration: InputDecoration(
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintText: tr('Que cherchez-vous ?'),
                          hintStyle: AppTheme.body(size: 16, color: _mute)),
                    ),
                  ),
                  TextButton(
                    onPressed: () => pickSearchImage(context, medical: true),
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 40)),
                    child: Text('Photo', style: AppTheme.body(size: 14.5, weight: FontWeight.w500, color: _ink)),
                  ),
                  FilledButton(
                    onPressed: () => _submit(_search.text),
                    style: FilledButton.styleFrom(
                        backgroundColor: _chip,
                        shape: const StadiumBorder(),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 16)),
                    child: Text('Chercher', style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: _ink)),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _h2(String t) =>
      Text(t, style: AppTheme.body(size: 25, weight: FontWeight.w500, color: _ink).copyWith(height: 1.1, letterSpacing: -.8));

  Widget _hero() => SizedBox(
        height: 150,
        child: Stack(fit: StackFit.expand, children: [
          Image.asset('$_dir/accueil.webp', fit: BoxFit.cover, alignment: const Alignment(1, -.1)),
          PositionedDirectional(
            start: 16,
            top: 0,
            bottom: 0,
            width: MediaQuery.sizeOf(context).width * .46,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text('La précision, au prix de gros.',
                  style: AppTheme.body(size: 23, weight: FontWeight.w500, color: _ink).copyWith(height: 1.06, letterSpacing: -.8)),
            ),
          ),
        ]),
      );

  Widget _rail(List<_Rayon> rayons) => SizedBox(
        height: 118,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          itemCount: rayons.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final r = rayons[i];
            final v = _visuals[r.slug];
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _toRayon(r.slug),
              child: SizedBox(
                width: 90,
                child: Column(children: [
                  Container(
                    height: 76,
                    width: 90,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: LinearGradient(colors: v?.$2 ?? const [_chip, _chip])),
                    child: v != null
                        ? Image.asset('$_dir/${v.$1}.webp', width: 62, height: 62, fit: BoxFit.contain,
                            // photos sur fond blanc : fondues dans la pastille
                            color: _white.contains(v.$1) ? _chip : null, colorBlendMode: BlendMode.multiply)
                        : (r.photo ?? '').isEmpty
                            ? const Icon(GsIcons.package, color: _mute)
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: CachedNetworkImage(
                                    cacheManager: AppImageCache.instance, imageUrl: r.photo!, width: 62, height: 62, memCacheWidth: 186, fit: BoxFit.cover)),
                  ),
                  const SizedBox(height: 6),
                  Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                      style: AppTheme.body(size: 13, weight: FontWeight.w500, color: _ink).copyWith(height: 1.3)),
                ]),
              ),
            );
          },
        ),
      );

  Widget _packs(_Rayon packs) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 0),
        child: GestureDetector(
          onTap: () => _toRayon(packs.slug),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(
              height: 180,
              child: Stack(fit: StackFit.expand, children: [
                const ColoredBox(color: Color(0xFFFF7A00)),
                Image.asset('$_dir/packs.webp', fit: BoxFit.cover, alignment: const Alignment(.44, .2)),
                PositionedDirectional(
                  start: 18,
                  top: 14,
                  bottom: 14,
                  width: (MediaQuery.sizeOf(context).width - 32) * .5,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Flexible(
                      child: Text('Équipez votre cabinet en un seul pack.', overflow: TextOverflow.ellipsis, maxLines: 4,
                          style: AppTheme.body(size: 20, weight: FontWeight.w600, color: Colors.white).copyWith(height: 1.1)),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                      child: Text('Voir les ${packs.count} packs', maxLines: 1,
                          style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: _ink)),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _chips(List<_Rayon> rayons) => SizedBox(
        height: 68,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          children: [
            for (final (slug, name) in [('', 'Accueil'), for (final r in rayons) (r.slug, r.name)])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Material(
                  color: slug.isNotEmpty && slug == widget.category ? _orange : const Color(0xFFE3EFFD),
                  borderRadius: BorderRadius.circular(22),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: slug.isNotEmpty && slug == widget.category ? null : () => _toRayon(slug),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Center(
                        child: Text(name,
                            style: AppTheme.body(
                                size: 15,
                                weight: slug.isNotEmpty && slug == widget.category ? FontWeight.w600 : FontWeight.w500,
                                color: slug.isNotEmpty && slug == widget.category ? Colors.white : _ink)),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _listHead(_Rayon? active) {
    final title = widget.query.isNotEmpty
        ? 'Résultats pour « ${widget.query} »'
        : widget.category.isEmpty
            ? 'Tous les produits'
            : (active?.fullName ?? '');
    Widget filter(List<(String, String)> options, String value, String name, ValueChanged<String> pick) => Expanded(
          child: Material(
            color: const Color(0xFFF1F5FA),
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () async {
                final v = await pickOption(context, title: name, options: options, value: value);
                if (v != null && v != value) pick(v);
              },
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  Expanded(
                    child: Text(options.firstWhere((o) => o.$1 == value).$2, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 15, weight: FontWeight.w600, color: _ink)),
                  ),
                  const Icon(GsIcons.chevronDown, size: 16, color: _ink),
                ]),
              ),
            ),
          ),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, _browsing ? 4 : 26, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title.isNotEmpty) _h2(title),
        if (!_failed && (!_loading || _items.isNotEmpty)) ...[
          const SizedBox(height: 6),
          Text('$_total ${_total > 1 ? 'produits' : 'produit'}', style: AppTheme.body(size: 16, color: _mute)),
        ],
        const SizedBox(height: 12),
        Row(children: [
          filter(_sorts, _sort, 'Trier', (v) => _set(sort: v)),
          const SizedBox(width: 8),
          filter(_moqs, _moq, 'Quantité', (v) => _set(moq: v)),
        ]),
      ]),
    );
  }

  Widget _grid(List<Product>? items, int bones) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.builder(
          // Deux cartes par ligne, toujours alignées (prix et bouton sur la même ligne).
          itemCount: items == null ? (bones / 2).ceil() : (items.length / 2).ceil(),
          itemBuilder: (_, row) {
            Widget cell(int i) => items == null
                ? AspectRatio(
                    aspectRatio: 1,
                    child: DecoratedBox(decoration: BoxDecoration(color: _pale, borderRadius: BorderRadius.circular(20))))
                : i < items.length
                    ? _MedCard(items[i], key: ValueKey(items[i].id))
                    : const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: cell(row * 2)),
                  const SizedBox(width: 10),
                  Expanded(child: cell(row * 2 + 1)),
                ]),
              ),
            );
          },
        ),
      );

  Widget _empty() {
    final filtered = widget.query.isNotEmpty || _moq.isNotEmpty;
    final (String title, String text, String label, VoidCallback tap) = _failed
        ? ('Impossible de charger les produits', 'Vérifiez votre connexion puis réessayez.', 'Réessayer', _load)
        : filtered
            ? (
                'Aucun produit ne correspond',
                'Essayez un autre mot-clé ou retirez le filtre de quantité.',
                'Réinitialiser',
                () => _moq.isNotEmpty ? _set(moq: '') : _toRayon('')
              )
            : widget.category.isNotEmpty
                ? (
                    'Pas encore de produits ici',
                    'Nos fournisseurs ajoutent régulièrement de nouveaux produits. En attendant, découvrez tout le catalogue médical.',
                    'Voir tous les produits médicaux',
                    () => _toRayon('')
                  )
                : (
                    'Les premiers fournisseurs médicaux arrivent',
                    'Vous vendez du matériel médical ou dentaire ? Rejoignez GROSHOP Médical.',
                    'Devenir fournisseur',
                    () => openExternal(context, '/devenir-fournisseur')
                  );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 36, 24, 24),
      child: Column(children: [
        Text(title, textAlign: TextAlign.center, style: AppTheme.body(size: 20, weight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 8),
        Text(text, textAlign: TextAlign.center, style: AppTheme.body(size: 15.5, color: _mute).copyWith(height: 1.45)),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: tap,
          style: FilledButton.styleFrom(
              backgroundColor: _orange, shape: const StadiumBorder(), minimumSize: const Size(0, 50), padding: const EdgeInsets.symmetric(horizontal: 26)),
          child: Text(label, style: AppTheme.body(size: 16, weight: FontWeight.w600, color: Colors.white)),
        ),
      ]),
    );
  }
}

/// Carte produit du Médical : photo entière sur fond bleu pâle, nom, prix, bouton « + » rond.
class _MedCard extends ConsumerStatefulWidget {
  final Product p;
  const _MedCard(this.p, {super.key});
  @override
  ConsumerState<_MedCard> createState() => _MedCardState();
}

class _MedCardState extends ConsumerState<_MedCard> {
  bool _busy = false, _done = false;

  void _open() => context.push('/medical/produit/${widget.p.id}');

  Future<void> _add() async {
    if (_busy) return;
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
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _done = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final (min, max) = p.priceRange;
    final old = p.oldPrice;
    final supplier = ref.watch(authProvider.select((a) => a.valueOrNull?.isSupplier ?? false));
    final tag = p.badgeFlash && !p.priceLocked
        ? ('Promo', const Color(0xFFFF0F5B))
        : p.isTopSeller
            ? ('Top ventes', const Color(0xFFFF8A00))
            : p.badgeChoice
                ? ('Choix+', const Color(0xFF2C6BFF))
                : p.isFreeShipping
                    ? ('Livraison offerte', const Color(0xFF00A85A))
                    : null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _open,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(aspectRatio: 1, child: ColoredBox(color: _pale, child: _FitPhoto(p.primaryImage))),
        ),
        const SizedBox(height: 7),
        Text.rich(
          TextSpan(children: [
            if (tag != null) ...[
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(color: tag.$2, borderRadius: BorderRadius.circular(3)),
                  child: Text(tag.$1, style: AppTheme.body(size: 10, weight: FontWeight.w700, color: Colors.white).copyWith(height: 1.4)),
                ),
              ),
              const TextSpan(text: ' '),
            ],
            TextSpan(text: p.name),
          ]),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.body(size: 15, weight: FontWeight.w500, color: _ink).copyWith(height: 1.3),
        ),
        const Spacer(),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: p.priceLocked
                ? Text('Prix réservé aux revendeurs', maxLines: 2,
                    style: AppTheme.body(size: 14, weight: FontWeight.w600, color: const Color(0xFF1F5FAE)))
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (old != null && old > min)
                      Text.raw(money(old),
                          style: AppTheme.body(size: 13, color: _mute).copyWith(decoration: TextDecoration.lineThrough)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text.rich(
                        TextSpan(children: [
                          if (max > min) TextSpan(text: '${tr('dès')} ', style: AppTheme.body(size: 12, weight: FontWeight.w500, color: _ink)),
                          TextSpan(text: money(min)),
                          TextSpan(text: ' TND', style: AppTheme.body(size: 12, weight: FontWeight.w500, color: _ink)),
                        ]),
                        maxLines: 1,
                        style: AppTheme.body(size: 18, weight: FontWeight.w600, color: _ink),
                      ),
                    ),
                    if ((p.moq ?? 1) > 1 && !p.isRetail) Text('Min. ${p.moq}', style: AppTheme.body(size: 13, color: _mute)),
                  ]),
          ),
          if (!supplier && !p.priceLocked) ...[
            const SizedBox(width: 6),
            Semantics(
              button: true,
              label: tr('Ajouter au panier'),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _add,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: _done ? const Color(0xFF00A85A) : _orange),
                  child: Opacity(
                      opacity: _busy ? .5 : 1, child: Icon(_done ? GsIcons.check : GsIcons.plus, size: 20, color: Colors.white)),
                ),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// Photo presque carrée : elle remplit la carte. Photo large ou haute : montrée en entier.
class _FitPhoto extends StatelessWidget {
  final String? url;
  const _FitPhoto(this.url);

  @override
  Widget build(BuildContext context) {
    final url = this.url ?? '';
    const none = Center(child: Icon(GsIcons.image, size: 30, color: Color(0xFFB9C7D8)));
    if (url.isEmpty) return none;
    return CachedNetworkImage(
      cacheManager: AppImageCache.instance,
      imageUrl: url,
      memCacheWidth: 540,
      fadeInDuration: const Duration(milliseconds: 120),
      placeholder: (_, __) => const SizedBox.shrink(),
      errorWidget: (_, __, ___) => none,
      imageBuilder: (_, provider) => _Fitted(provider),
    );
  }
}

class _Fitted extends StatefulWidget {
  final ImageProvider image;
  const _Fitted(this.image);
  @override
  State<_Fitted> createState() => _FittedState();
}

class _FittedState extends State<_Fitted> {
  BoxFit _fit = BoxFit.contain;
  ImageStream? _stream;
  late final _listener = ImageStreamListener((info, _) {
    final k = info.image.width / info.image.height;
    info.dispose();
    final f = k > .86 && k < 1.16 ? BoxFit.cover : BoxFit.contain;
    if (mounted && f != _fit) setState(() => _fit = f);
  }, onError: (_, __) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = widget.image.resolve(createLocalImageConfiguration(context));
    if (s.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = s..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  // Le blanc des photos se fond dans le bleu pâle de la carte.
  @override
  Widget build(BuildContext context) =>
      Image(image: widget.image, fit: _fit, color: _pale, colorBlendMode: BlendMode.multiply, gaplessPlayback: true);
}
