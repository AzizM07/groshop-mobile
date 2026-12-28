import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../../core/theme.dart';
import '../../../data/api/products_api.dart';
import '../../../data/models/product.dart';
import '../../../widgets/product_card.dart';

const _maxItems = 15; // nombre de produits dans le rail
const _ink = Color(0xFF141414);
const _muted = Color(0xFF6B7785);
const _all = '__all__';

/// « Produits tendances » de l'accueil : titre, filtres par catégorie et rail
/// horizontal de cartes, comme le site mobile. Données : [trendingProvider].
class BestSellers extends ConsumerStatefulWidget {
  const BestSellers({super.key});
  @override
  ConsumerState<BestSellers> createState() => _BestSellersState();
}

class _BestSellersState extends ConsumerState<BestSellers> {
  final _rail = ScrollController();
  String _cat = _all;

  @override
  void dispose() {
    _rail.dispose();
    super.dispose();
  }

  void _pick(String c) {
    if (c == _cat) return;
    setState(() => _cat = c);
    if (_rail.hasClients) _rail.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(trendingProvider).valueOrNull ?? const <Product>[];
    if (items.isEmpty) return const SizedBox.shrink();
    final cats = <String>{for (final p in items) if ((p.categoryName ?? '').isNotEmpty) p.categoryName!}.toList();
    final cat = cats.contains(_cat) ? _cat : _all;
    final list = (cat == _all ? items : items.where((p) => p.categoryName == cat)).take(_maxItems).toList();

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            const Icon(Icons.local_fire_department_rounded, size: 22, color: Color(0xFFFF7A2B)),
            const SizedBox(width: 6),
            Expanded(
              child: Text('Produits tendances',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 19, weight: FontWeight.w600, color: _ink)
                      .copyWith(letterSpacing: -.3, height: 1.15)),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          child: Text('Les plus consultés cette semaine', style: AppTheme.body(size: 13, color: _muted).copyWith(height: 1.2)),
        ),
        if (cats.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Row(children: [
              for (final c in [_all, ...cats])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: GestureDetector(
                    onTap: () => _pick(c),
                    child: Container(
                      height: 34,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                          color: c == cat ? _ink : const Color(0xFFF2F3F6), borderRadius: BorderRadius.circular(999)),
                      child: Text(c == _all ? 'Tout' : c,
                          maxLines: 1,
                          style: AppTheme.body(
                              size: 13,
                              weight: c == cat ? FontWeight.w500 : FontWeight.w400,
                              color: c == cat ? Colors.white : const Color(0xFF3D4853)).copyWith(height: 1.2)),
                    ),
                  ),
                ),
            ]),
          ),
        // Aucune hauteur fixe : la ligne prend la hauteur de ses cartes, quelle que soit
        // la taille de police du téléphone → jamais de débordement.
        SingleChildScrollView(
          controller: _rail,
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              SizedBox(width: 156, child: ProductCard(product: list[i])),
            ],
          ]),
        ),
      ]),
    );
  }
}
