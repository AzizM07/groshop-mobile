import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';
import '../core/theme.dart';
import '../features/search/pick_search_image.dart';
import '../features/shell/bottom_bar.dart' show CountDot;
import '../state/auth_provider.dart';
import '../state/cart_provider.dart';
import 'snow_cap.dart';

const _ink = Color(0xFF0F1419);

/// Barre de recherche ronde au bord dégradé orange → rose (recherche, fiche
/// produit, espaces), la même que sur le site mobile.
class GradientSearchPill extends StatelessWidget {
  final String? query;
  final String hint;
  final double height;
  final VoidCallback? onTap;

  /// Recherche par photo ; null = le sélecteur habituel.
  final VoidCallback? onCamera;
  const GradientSearchPill({super.key, this.query, this.hint = 'Rechercher un produit…', this.height = 44, this.onTap, this.onCamera});

  @override
  Widget build(BuildContext context) {
    final q = (query ?? '').trim();
    return Container(
      height: height,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height / 2),
        gradient: const LinearGradient(colors: [Color(0xFFF97316), Color(0xFFF2552C), Color(0xFFEC4899)], stops: [0, .45, 1]),
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(height / 2),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap ?? () => context.push('/recherche', extra: q.isEmpty ? null : q),
          child: Row(children: [
            const SizedBox(width: 13),
            const Icon(GsIcons.search, size: 20, color: Color(0xFFF97316)),
            const SizedBox(width: 9),
            Expanded(
              child: q.isEmpty
                  ? Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 14.5, color: const Color(0xFF8A94A0)))
                  : Text.raw(q, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 16, color: _ink)),
            ),
            Semantics(
              button: true,
              label: tr('Recherche par image'),
              child: InkResponse(
                radius: 22,
                onTap: onCamera ?? () => pickSearchImage(context),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Icon(GsIcons.camera, size: 20, color: Color(0xFF6B7785)),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Panier avec le nombre d'articles (caché pour un fournisseur).
class CartAction extends ConsumerWidget {
  final Color color;
  const CartAction({super.key, this.color = _ink});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(authProvider.select((a) => a.valueOrNull?.isSupplier ?? false))) return const SizedBox.shrink();
    final n = ref.watch(cartProvider.select((c) => c.count));
    return Semantics(
      button: true,
      label: tr('Panier'),
      child: InkResponse(
        radius: 24,
        onTap: () => context.go('/panier'),
        child: SizedBox(
          width: 40,
          height: 44,
          child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            Icon(GsIcons.shoppingCart, size: 24, color: color),
            if (n > 0) PositionedDirectional(top: 4, end: 0, child: CountDot(n)),
          ]),
        ),
      ),
    );
  }
}

/// Retour · barre de recherche · panier, sur fond blanc.
class SearchHeader extends StatelessWidget {
  final String? query;
  final String hint;
  final bool snow;
  final VoidCallback? onTap;
  final VoidCallback? onCamera;
  const SearchHeader({super.key, this.query, this.hint = 'Rechercher un produit…', this.snow = true, this.onTap, this.onCamera});

  /// Hauteur sous la barre d'état.
  static const height = 60.0;

  @override
  Widget build(BuildContext context) {
    final bar = GradientSearchPill(query: query, hint: hint, onTap: onTap, onCamera: onCamera);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Color(0x0F000000), blurRadius: 4, offset: Offset(0, 1))],
        ),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: height,
            child: Row(children: [
              const BackAction(),
              Expanded(child: snow ? SnowCap(height: 44, seed: 31, child: bar) : bar),
              const SizedBox(width: 6),
              const CartAction(),
              const SizedBox(width: 6),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Flèche retour (revient à l'accueil si la page a été ouverte par un lien).
class BackAction extends StatelessWidget {
  const BackAction({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('Retour'),
        child: InkResponse(
          radius: 24,
          onTap: () => context.canPop() ? context.pop() : context.go('/'),
          child: const SizedBox(width: 44, height: 44, child: Icon(GsIcons.chevronLeft, size: 26, color: _ink)),
        ),
      );
}
