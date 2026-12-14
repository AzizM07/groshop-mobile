import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../../core/theme.dart';
import '../../data/api/products_api.dart';
import '../../data/models/product.dart';
import '../../widgets/async_view.dart';
import '../../widgets/product_card.dart';
import '../../widgets/neutral_refresh.dart';

/// « Best Sellers » en plein écran (ouvert depuis le titre de la section
/// sur l'accueil). Avant, le lien pointait vers /tendances qui n'existait
/// pas → écran d'erreur de go_router.
class TrendingScreen extends ConsumerWidget {
  const TrendingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trending = ref.watch(trendingProvider);

    Future<void> refresh() async {
      ref.invalidate(trendingProvider);
      await ref.read(trendingProvider.future);
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Best Sellers', style: AppTheme.body(size: 18, weight: FontWeight.w700)),
      ),
      body: AsyncView<List<Product>>(
        value: trending,
        onRetry: refresh,
        data: (items) => NeutralRefresh(
          onRefresh: refresh,
          child: items.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    const SizedBox(height: 120),
                    Center(
                      child: Text('Aucun produit pour le moment',
                          style: AppTheme.body(size: 14, color: AppColors.muted)),
                    ),
                  ],
                )
              : MasonryGridView.count(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24) + EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 12,
                  itemCount: items.length,
                  itemBuilder: (_, i) => ProductCard(product: items[i]),
                ),
        ),
      ),
    );
  }
}
