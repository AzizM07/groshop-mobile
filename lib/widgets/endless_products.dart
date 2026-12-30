import 'package:flutter/material.dart' hide Text;
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:groshop/core/i18n/text.dart';

import '../core/theme.dart';
import '../data/models/product.dart';
import '../data/product_feed.dart';

/// Distance du bas (≈ 3 écrans) à laquelle la page suivante est demandée : on n'attend jamais au bout.
const endlessAhead = 2400.0;

/// Page qui défile sans fin : [feeds] sont lus l'un après l'autre (catégorie, puis conseillés).
/// Seules les cartes proches de l'écran sont construites.
class EndlessView extends StatefulWidget {
  final List<ProductFeed> feeds;
  final List<Widget> Function(BuildContext context) slivers;
  final double bottom;
  const EndlessView({super.key, required this.feeds, required this.slivers, this.bottom = 32});

  @override
  State<EndlessView> createState() => _EndlessViewState();
}

class _EndlessViewState extends State<EndlessView> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_check);
    _listen(widget.feeds);
    _checkSoon();
  }

  @override
  void didUpdateWidget(covariant EndlessView old) {
    super.didUpdateWidget(old);
    for (final f in old.feeds) {
      f.removeListener(_changed);
    }
    _listen(widget.feeds);
    _checkSoon();
  }

  @override
  void dispose() {
    for (final f in widget.feeds) {
      f.removeListener(_changed);
    }
    _scroll.dispose();
    super.dispose();
  }

  void _listen(List<ProductFeed> feeds) {
    for (final f in feeds) {
      f.addListener(_changed);
    }
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _checkSoon();
  }

  /// Après l'affichage : l'écran n'est peut-être pas encore rempli.
  void _checkSoon() => WidgetsBinding.instance.addPostFrameCallback((_) => _check());

  ProductFeed? get _current {
    for (final f in widget.feeds) {
      if (!f.done) return f;
    }
    return null;
  }

  void _check() {
    if (!mounted || !_scroll.hasClients) return;
    final f = _current;
    if (f != null && !f.failed && (!f.started || _scroll.position.extentAfter < endlessAhead)) f.next();
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ...widget.slivers(context),
          SliverToBoxAdapter(child: EndlessTail(active: _current != null, failed: _current?.failed ?? false, onRetry: () => _current?.next())),
          SliverToBoxAdapter(child: SizedBox(height: widget.bottom)),
        ],
      );
}

/// Bas de liste : petite roue pendant le chargement, « Réessayer » si le réseau a échoué.
class EndlessTail extends StatelessWidget {
  final bool active, failed;
  final VoidCallback onRetry;
  const EndlessTail({super.key, required this.active, required this.failed, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (!active) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: failed
            ? OutlinedButton(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44), shape: const StadiumBorder(), side: const BorderSide(color: Color(0xFFDDE1E6))),
                child: Text('Réessayer', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: const Color(0xFF0F1419))),
              )
            : const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFFFF8A00))),
      ),
    );
  }
}

/// Grille de 2 colonnes, chaque carte à sa hauteur, construite au fil du défilement.
class ProductGridSliver extends StatelessWidget {
  final List<Product> items;
  final Widget Function(Product) card;
  final double gap, rowGap;
  final EdgeInsets padding;
  const ProductGridSliver({super.key, required this.items, required this.card, this.gap = 10, this.rowGap = 14, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: padding,
        sliver: SliverMasonryGrid.count(
          crossAxisCount: 2,
          crossAxisSpacing: gap,
          mainAxisSpacing: rowGap,
          childCount: items.length,
          itemBuilder: (_, i) => KeyedSubtree(key: ValueKey(items[i].id), child: card(items[i])),
        ),
      );
}
