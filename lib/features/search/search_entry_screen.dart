import 'package:groshop/core/gs_icons.dart';
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/app_image_cache.dart';
import '../../core/theme.dart';
import '../../data/api/search_api.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'pick_search_image.dart';

/// Page de recherche dédiée (ouverte au tap sur la barre du header).
/// Vide → recherches récentes. En frappe (≥2 car.) → autocomplétion.
class SearchEntryScreen extends ConsumerStatefulWidget {
  final String? initialQuery;
  const SearchEntryScreen({super.key, this.initialQuery});

  @override
  ConsumerState<SearchEntryScreen> createState() => _SearchEntryScreenState();
}

class _SearchEntryScreenState extends ConsumerState<SearchEntryScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;

  List<String> _recent = const [];
  AutoResult _auto = AutoResult.empty;
  bool _loadingAuto = false;
  List<String> _pool = const []; // « Voir plus »
  int _batch = 0;

  String get _q => _controller.text.trim();
  bool get _isRecentMode => _q.length < 2;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.initialQuery ?? '';
    _controller.addListener(_onChanged);
    _loadRecent();
    // autofocus + clavier
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  // Historique : toujours gardé sur le téléphone (même sans compte) + fusionné avec celui du serveur.
  static const _localKey = 'recent_searches_local';

  Future<List<String>> _readLocal() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getStringList(_localKey) ?? const <String>[];
    } catch (_) {
      return const <String>[];
    }
  }

  Future<void> _saveLocal(String term) async {
    try {
      final p = await SharedPreferences.getInstance();
      final cur = p.getStringList(_localKey) ?? <String>[];
      final next = <String>[term, ...cur.where((e) => e.toLowerCase() != term.toLowerCase())];
      await p.setStringList(_localKey, next.take(20).toList());
    } catch (_) {}
  }

  List<String> _merge(List<String> a, List<String> b) {
    final seen = <String>{};
    final out = <String>[];
    for (final t in [...a, ...b]) {
      final k = t.trim().toLowerCase();
      if (k.isEmpty || !seen.add(k)) continue;
      out.add(t.trim());
      if (out.length >= 12) break;
    }
    return out;
  }

  Future<void> _loadRecent() async {
    final local = await _readLocal();
    if (mounted && local.isNotEmpty) setState(() => _recent = _merge(local, const []));
    final server = await ref.read(searchApiProvider).recentSearches();
    if (!mounted) return;
    setState(() => _recent = _merge(local, server));
    _loadMoreIdeas();
  }

  /// « Voir plus » : suites des dernières recherches + catégories pour vous.
  Future<void> _loadMoreIdeas() async {
    final api = ref.read(searchApiProvider);
    final seeds = _recent.take(3).toList();
    final res = await Future.wait([
      for (final s in seeds) api.autocomplete(s).then((r) => r.completions),
      api.categoriesForYou(),
    ]);
    final known = {for (final r in _recent) r.toLowerCase()};
    final out = <String>[];
    for (final s in res.expand((l) => l)) {
      if (s.trim().isNotEmpty && known.add(s.trim().toLowerCase())) out.add(s.trim());
    }
    if (mounted) setState(() => _pool = out);
  }

  List<String> get _ideas {
    if (_pool.isEmpty) return const [];
    final start = (_batch * 9) % _pool.length;
    return [..._pool.skip(start), ..._pool.take(start)].take(9).toList();
  }

  void _onChanged() {
    _debounce?.cancel();
    final q = _q;
    if (q.length < 2) {
      setState(() {
        _auto = AutoResult.empty;
        _loadingAuto = false;
      });
      return;
    }
    setState(() => _loadingAuto = true);
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final res = await ref.read(searchApiProvider).autocomplete(q);
      if (!mounted || _q != q) return;
      setState(() {
        _auto = res;
        _loadingAuto = false;
      });
    });
  }

  void _goSearch(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    _saveLocal(t);
    _focus.unfocus();
    context.pushReplacement('/search?q=${Uri.encodeComponent(t)}');
  }

  void _goProduct(AutoProduct p) {
    _focus.unfocus();
    context.push(p.inMedical ? '/medical/produit/${p.id}' : '/produit/${p.id}');
  }

  Future<void> _clearRecent() async {
    await ref.read(searchApiProvider).clearRecentSearches();
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_localKey);
    } catch (_) {}
    if (mounted) setState(() => _recent = const []);
  }

  void _visualSearch() {
    _focus.unfocus();
    pickSearchImage(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: _isRecentMode ? _recentView() : _autocompleteView(),
            ),
          ],
        ),
      ),
    );
  }

  // ── Barre du haut : back + champ (caméra | input | bouton noir) ──
  Widget _topBar() => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(2, 8, 2, 8),
        child: Row(children: [
          IconButton(
            tooltip: tr('Retour'),
            icon: const Icon(GsIcons.chevronLeft, size: 27, color: Color(0xFF0F1419)),
            onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          Expanded(
            child: Container(
              height: 44,
              padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
              decoration: BoxDecoration(color: const Color(0xFFF2F2F2), borderRadius: BorderRadius.circular(999)),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _goSearch,
                    style: AppTheme.body(size: 16, color: const Color(0xFF0F1419)),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintText: '\u2068${tr('Rechercher sur GROSHOP')}\u2069', // garde l'ordre des mots en arabe
                      hintStyle: AppTheme.body(size: 16, color: const Color(0xFF9AA3AE)),
                    ),
                  ),
                ),
                if (_controller.text.isNotEmpty)
                  IconButton(
                    tooltip: tr('Effacer'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      _controller.clear();
                      _focus.requestFocus();
                    },
                    icon: const Icon(GsIcons.circleX, size: 19, color: Color(0xFF9AA3AE)),
                  )
                else
                  IconButton(
                    tooltip: tr('Recherche par image'),
                    visualDensity: VisualDensity.compact,
                    onPressed: _visualSearch,
                    icon: const Icon(GsIcons.camera, size: 20, color: Color(0xFF6B7785)),
                  ),
              ]),
            ),
          ),
          IconButton(
            tooltip: tr('Rechercher'),
            icon: const Icon(GsIcons.search, size: 24, color: Color(0xFF0F1419)),
            onPressed: () => _goSearch(_controller.text),
          ),
        ]),
      );

  // ── Vue « vide » : historique + idées ──
  Widget _recentView() {
    final ideas = _ideas;
    if (_recent.isEmpty && ideas.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 44, 24, 0),
        child: Text('Tapez un produit, une marque ou une catégorie.',
            textAlign: TextAlign.center, style: AppTheme.body(size: 14, color: const Color(0xFF9AA3AE))),
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
      children: [
        if (_recent.isNotEmpty) ...[
          _title('Historique de recherche', GsIcons.trash2, "Effacer l'historique", _clearRecent),
          _chips(_recent),
          const SizedBox(height: 16),
        ],
        if (ideas.isNotEmpty) ...[
          _title('Voir plus', GsIcons.refreshCw, 'Autres suggestions', () => setState(() => _batch++)),
          _chips(ideas),
        ],
      ],
    );
  }

  Widget _title(String t, IconData icon, String tip, VoidCallback tap) => Row(children: [
        Expanded(child: Text(t, style: AppTheme.body(size: 17, weight: FontWeight.w700, color: const Color(0xFF0F1419)))),
        IconButton(
            tooltip: tr(tip), visualDensity: VisualDensity.compact, onPressed: tap, icon: Icon(icon, size: 20, color: const Color(0xFF9AA3AE))),
      ]);

  Widget _chips(List<String> items) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(spacing: 10, runSpacing: 10, children: [
          for (final t in items)
            Material(
              color: const Color(0xFFF2F2F2),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => _goSearch(t),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                  child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 14.5, color: const Color(0xFF0F1419)).copyWith(height: 1.3)),
                ),
              ),
            ),
        ]),
      );

  // ── Vue "frappe" : autocomplétion ──
  Widget _autocompleteView() {
    // Toujours proposer la recherche telle quelle
    final rows = <Widget>[_completionRow(_q)];

    // Complétions
    for (final c in _auto.completions.where((c) => c.toLowerCase() != _q.toLowerCase())) {
      rows.add(_completionRow(c));
    }
    // Produits
    if (_auto.products.isNotEmpty) {
      rows.add(_sectionHeader('Produits'));
      for (final p in _auto.products) {
        rows.add(_productRow(p));
      }
    }
    // Catégories
    if (_auto.categories.isNotEmpty) {
      rows.add(_sectionHeader('Catégories'));
      for (final c in _auto.categories) {
        rows.add(_categoryRow(c));
      }
    }

    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 24) + EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
      children: rows,
    );
  }

  Widget _sectionHeader(String label) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
        child: Text(label.toUpperCase(),
            style: AppTheme.body(
                size: 11, weight: FontWeight.w700, color: const Color(0xFF9AA3AE))),
      );

  Widget _completionRow(String text) {
    final q = _q.toLowerCase();
    final matchesPrefix = q.isNotEmpty && text.toLowerCase().startsWith(q);
    final content = matchesPrefix
        ? Text.rich(TextSpan(
            style: AppTheme.body(size: 14, color: const Color(0xFF333333)),
            children: [
              TextSpan(text: text.substring(0, q.length)),
              TextSpan(
                  text: text.substring(q.length),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ))
        : Text(text, style: AppTheme.body(size: 14, color: const Color(0xFF333333)));

    return InkWell(
      onTap: () => _goSearch(text),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        child: Row(
          children: [
            const Icon(GsIcons.search, size: 16, color: Color(0xFFBBBBBB)),
            const SizedBox(width: 12),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }

  Widget _productRow(AutoProduct p) {
    return InkWell(
      onTap: () => _goProduct(p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 38,
                height: 38,
                color: const Color(0xFFF4F5F7),
                child: (p.image != null && p.image!.isNotEmpty)
                    ? CachedNetworkImage(
                        cacheManager: AppImageCache.instance, imageUrl: p.image!, fit: BoxFit.cover, memCacheWidth: 114,
                        errorWidget: (_, __, ___) => const SizedBox())
                    : const SizedBox(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text.raw(p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 14, color: const Color(0xFF333333))),
            ),
            if (p.price != null) ...[
              const SizedBox(width: 10),
              Text('${p.price!.toStringAsFixed(2)} TND',
                  style: AppTheme.body(
                      size: 13, weight: FontWeight.w700, color: const Color(0xFF0F1419))),
            ],
          ],
        ),
      ),
    );
  }

  Widget _categoryRow(AutoCategory c) {
    return InkWell(
      onTap: () {
        _focus.unfocus();
        context.pushReplacement('/search?cat=${c.id}');
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        child: Row(
          children: [
            const Icon(GsIcons.layoutGrid, size: 16, color: Color(0xFF9AA3AE)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 14, color: const Color(0xFF333333))),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F5F7),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text('CATÉGORIE',
                  style: AppTheme.body(
                      size: 10, weight: FontWeight.w600, color: const Color(0xFF9AA3AE))),
            ),
          ],
        ),
      ),
    );
  }
}