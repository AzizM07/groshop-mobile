// lib/features/resellers/reseller_screen.dart — GROSHOP
// RESELLERS_APP_V1 : Espace revendeurs (/revendeurs), comme le site (pages/ResellerPage.jsx).
// Produits des boutiques de core/resellers.dart. Le serveur masque les prix
// (price_locked) tant que le compte pro n'est pas vérifié. ?marque=<slug> ouvre une marque.
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/i18n/text.dart';

import '../../core/resellers.dart';
import '../../core/theme.dart';
import '../../data/api/business_api.dart';
import '../../data/models/product.dart';
import '../../state/auth_provider.dart';
import '../../widgets/neutral_refresh.dart';
import '../../widgets/product_card.dart';

const _orange = Color(0xFFFF7A2B);
const _ink = Color(0xFF0F1419);
const _sub = Color(0xFF5B6470);
const _page = 24; // produits par lot (partagés entre les marques sur « Toutes »)

class ResellerScreen extends ConsumerStatefulWidget {
  final String? initialBrand;
  const ResellerScreen({super.key, this.initialBrand});
  @override
  ConsumerState<ResellerScreen> createState() => _ResellerScreenState();
}

class _ResellerScreenState extends ConsumerState<ResellerScreen> {
  late String _brand = resellerShops.any((s) => s.slug == widget.initialBrand) ? widget.initialBrand! : '';
  final List<Product> _items = [];
  int _offset = 0;
  bool _more = false;
  bool _loading = false;
  bool _error = false;
  int _gen = 0; // ignore les réponses d'un ancien onglet

  @override
  void initState() {
    super.initState();
    _reload();
  }

  List<String> get _slugs => _brand.isEmpty ? resellerShops.map((s) => s.slug).toList() : [_brand];

  Future<void> _reload() async {
    _gen++;
    setState(() {
      _items.clear();
      _offset = 0;
      _more = false;
      _error = false;
    });
    await _next();
  }

  /// Lot suivant : Lexical 1, Florence 1, DSP 1, Lexical 2… (marques mélangées).
  Future<void> _next() async {
    if (_loading) return;
    final gen = _gen;
    final slugs = _slugs;
    final limit = (_page / slugs.length).ceil();
    setState(() => _loading = true);
    final api = ref.read(businessApiProvider);
    final res = await Future.wait(slugs.map((s) async {
      try {
        return await api.shopProducts(s, limit: limit, offset: _offset);
      } catch (_) {
        return null;
      }
    }));
    if (!mounted || gen != _gen) return;
    final ok = res.whereType<({List<Product> items, int total})>().toList();
    setState(() {
      _loading = false;
      if (ok.isEmpty) {
        _error = _items.isEmpty;
        return;
      }
      final seen = {for (final p in _items) p.id};
      final maxLen = ok.fold<int>(0, (m, r) => r.items.length > m ? r.items.length : m);
      for (var i = 0; i < maxLen; i++) {
        for (final r in ok) {
          if (i < r.items.length && seen.add(r.items[i].id)) _items.add(r.items[i]);
        }
      }
      _more = ok.any((r) => r.total > _offset + limit);
      _offset += limit;
    });
  }

  void _pickBrand(String slug) {
    if (slug == _brand) return;
    setState(() => _brand = slug);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).valueOrNull?.user;
    final status = ref.watch(proStatusProvider).valueOrNull;

    Widget head;
    if (status == 'verified') {
      head = Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.check_rounded, size: 20, color: Color(0xFF22C55E)),
        const SizedBox(width: 8),
        Text('Compte pro vérifié', style: AppTheme.body(size: 16.5, weight: FontWeight.w700, color: _ink)),
      ]);
    } else if (status == 'pending') {
      head = Text('Vérification de votre compte pro en cours', style: AppTheme.body(size: 16, color: _sub));
    } else if (user?.isSupplier == true) {
      head = const SizedBox.shrink();
    } else {
      head = SizedBox(
        height: 50,
        child: ElevatedButton(
          onPressed: () => context.push(user == null ? '/login' : proVerifyPath),
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: _orange,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 28),
            shape: const StadiumBorder(),
          ),
          child: Text('Vérifier mon compte pro', style: AppTheme.body(size: 16.5, weight: FontWeight.w700, color: Colors.white)),
        ),
      );
    }

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: _ink,
        ),
        body: NeutralRefresh(
          onRefresh: () async {
            ref.invalidate(proStatusProvider);
            await _reload();
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (_more && !_loading && n.metrics.extentAfter < 600) _next();
              return false;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 40),
              children: [
                Text('Espace revendeurs',
                    style: AppTheme.body(size: 30, weight: FontWeight.w700, color: _ink).copyWith(height: 1.08, letterSpacing: -0.9)),
                const SizedBox(height: 12),
                Text('Les marques que vous revendez, au prix de gros. Les prix sont visibles pour les comptes pro vérifiés.',
                    style: AppTheme.body(size: 16, color: _sub).copyWith(height: 1.5)),
                const SizedBox(height: 18),
                Align(alignment: AlignmentDirectional.centerStart, child: head),
                const SizedBox(height: 22),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(1),
                  child: Row(children: [
                    _tab('', 'Toutes les marques', translate: true),
                    for (final s in resellerShops) ...[const SizedBox(width: 9), _tab(s.slug, s.name)],
                  ]),
                ),
                const SizedBox(height: 18),
                _grid(),
                if (_loading && _items.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: _orange))),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(String slug, String name, {bool translate = false}) {
    final on = _brand == slug;
    final style = AppTheme.body(size: 16.5, weight: FontWeight.w700, color: _ink);
    return Material(
      color: Colors.white,
      shape: StadiumBorder(side: BorderSide(color: on ? _orange : const Color(0xFFDDE1E6), width: on ? 2 : 1)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => _pickBrand(slug),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          alignment: Alignment.center,
          child: translate ? Text(name, style: style) : Text.raw(name, style: style),
        ),
      ),
    );
  }

  Widget _grid() {
    if (_error) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Column(children: [
          Text('Impossible de charger les produits.', textAlign: TextAlign.center, style: AppTheme.body(size: 16, color: _sub)),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _reload,
            style: OutlinedButton.styleFrom(
              foregroundColor: _ink,
              minimumSize: const Size(0, 50),
              padding: const EdgeInsets.symmetric(horizontal: 28),
              shape: const StadiumBorder(),
              side: const BorderSide(color: Color(0xFFC9CED6)),
            ),
            child: Text('Réessayer', style: AppTheme.body(size: 16.5, weight: FontWeight.w700, color: _ink)),
          ),
        ]),
      );
    }
    if (_items.isEmpty && _loading) {
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var c = 0; c < 2; c++) ...[
          if (c == 1) const SizedBox(width: 10),
          Expanded(
            child: Column(children: [
              for (var i = 0; i < 3; i++)
                Container(
                  height: 230,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: const Color(0xFFF4F5F7), borderRadius: BorderRadius.circular(14)),
                ),
            ]),
          ),
        ],
      ]);
    }
    if (_items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Text('Aucun produit pour cette marque.', textAlign: TextAlign.center, style: AppTheme.body(size: 16, color: _sub)),
      );
    }
    final left = <Widget>[], right = <Widget>[];
    for (var i = 0; i < _items.length; i++) {
      (i.isEven ? left : right).add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ProductCard(product: _items[i]),
      ));
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
    ]);
  }
}
