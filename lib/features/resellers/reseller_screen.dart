// lib/features/resellers/reseller_screen.dart — GROSHOP
// RESELLERS_APP_V1 : Espace revendeurs (/revendeurs), comme le site (pages/ResellerPage.jsx).
// Produits des boutiques de core/resellers.dart. Le serveur masque les prix
// (price_locked) tant que le compte pro n'est pas vérifié. ?marque=<slug> ouvre une marque.
import 'package:groshop/core/gs_icons.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/i18n/text.dart';

import '../../core/resellers.dart';
import '../auth/ask_login.dart';
import '../../core/theme.dart';
import '../../data/api/business_api.dart';
import '../../data/models/product.dart';
import '../../data/product_feed.dart';
import '../../state/auth_provider.dart';
import '../../widgets/endless_products.dart';
import '../../widgets/neutral_refresh.dart';
import '../../widgets/product_card.dart';
import '../../widgets/search_header.dart';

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
  late ProductFeed _feed = _open();

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  /// Marques mélangées : Lexical 1, Florence 1, DSP 1, Lexical 2…
  ProductFeed _open() {
    final slugs = _brand.isEmpty ? resellerShops.map((s) => s.slug).toList() : [_brand];
    final limit = (_page / slugs.length).ceil();
    final api = ref.read(businessApiProvider);
    return ProductFeed((page) async {
      final offset = (page - 1) * limit;
      final res = await Future.wait(slugs.map((s) async {
        try {
          return await api.shopProducts(s, limit: limit, offset: offset);
        } catch (_) {
          return null;
        }
      }));
      final ok = res.whereType<({List<Product> items, int total})>().toList();
      if (ok.isEmpty) throw Exception('réseau');
      final longest = ok.fold<int>(0, (m, r) => r.items.length > m ? r.items.length : m);
      return (
        items: [for (var i = 0; i < longest; i++) for (final r in ok) if (i < r.items.length) r.items[i]],
        hasMore: ok.any((r) => r.total > offset + limit),
      );
    });
  }

  void _reload() {
    final old = _feed;
    setState(() => _feed = _open());
    // après l'affichage de la nouvelle liste, qui n'écoute alors plus l'ancienne
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _pickBrand(String slug) {
    if (slug == _brand) return;
    _brand = slug;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).valueOrNull?.user;
    final status = ref.watch(proStatusProvider).valueOrNull;

    Widget head;
    if (status == 'verified') {
      head = Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(GsIcons.check, size: 20, color: Color(0xFF22C55E)),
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
          onPressed: () async {
            if (await askLogin(context, reason: 'pro') && context.mounted) context.push(proVerifyPath);
          },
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
        body: Column(children: [
          const SearchHeader(),
          Expanded(child: NeutralRefresh(
          onRefresh: () async {
            ref.invalidate(proStatusProvider);
            _reload();
          },
          child: EndlessView(
            feeds: [_feed],
            slivers: (_) => [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 18, 14, 0),
                sliver: SliverList.list(children: [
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
                ]),
              ),
              _grid(),
            ],
          ),
        ))]),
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
    const pad = EdgeInsets.symmetric(horizontal: 14);
    if (_feed.items.isEmpty && !_feed.done) {
      if (_feed.failed) return const SliverToBoxAdapter(child: SizedBox(height: 60));   // « Réessayer » s'affiche dessous
      return SliverPadding(padding: pad, sliver: SliverToBoxAdapter(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
      ])));
    }
    if (_feed.items.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 60),
          child: Text('Aucun produit pour cette marque.', textAlign: TextAlign.center, style: AppTheme.body(size: 16, color: _sub)),
        ),
      );
    }
    return ProductGridSliver(items: _feed.items, card: (p) => ProductCard(product: p), rowGap: 12, padding: pad);
  }
}
