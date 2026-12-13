import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme.dart';
import '../../../data/api/products_api.dart';
import '../../../data/models/category.dart';
import 'home_header.dart' show homeCategoryProvider;

// ═══════════════ Réglages rapides ═══════════════

/// Diamètre des pastilles.
const _circle = 52.0;

/// Largeur de chaque élément (pastille + libellé).
const _itemWidth = 70.0;

/// Nombre maximum de catégories affichées (+ « Tout voir » à la fin).
const _maxItems = 12;

/// Couleurs pastel (fond, icône) utilisées à tour de rôle quand une
/// catégorie n'a pas d'image.
const _palette = <(Color, Color)>[
  (Color(0xFFFFF1E5), Color(0xFFC2410C)),
  (Color(0xFFEEF2FF), Color(0xFF4338CA)),
  (Color(0xFFECFDF5), Color(0xFF047857)),
  (Color(0xFFFEF2F2), Color(0xFFB91C1C)),
  (Color(0xFFF5F3FF), Color(0xFF6D28D9)),
  (Color(0xFFEFF6FF), Color(0xFF1D4ED8)),
  (Color(0xFFFDF2F8), Color(0xFFBE185D)),
  (Color(0xFFF0FDF4), Color(0xFF15803D)),
];

/// Icône devinée à partir du nom de la catégorie (si pas d'image).
IconData _iconFor(String name) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['téléphone', 'telephone', 'smartphone', 'mobile'])) return Icons.smartphone_rounded;
  if (has(['montre', 'watch'])) return Icons.watch_outlined;
  if (has(['électroménager', 'electromenager'])) return Icons.kitchen_outlined;
  if (has(['cuisine', 'kitchen'])) return Icons.restaurant_outlined;
  if (has(['audio', 'vidéo', 'video', 'son', 'casque'])) return Icons.headphones_outlined;
  if (has(['informatique', 'ordinateur', 'pc', 'laptop'])) return Icons.laptop_mac_outlined;
  if (has(['électronique', 'electronique', 'tech'])) return Icons.devices_other_outlined;
  if (has(['maison', 'bureau', 'déco', 'deco', 'meuble'])) return Icons.chair_outlined;
  if (has(['beauté', 'beaute', 'cosmétique', 'cosmetique', 'santé', 'sante'])) return Icons.spa_outlined;
  if (has(['sport', 'fitness'])) return Icons.sports_soccer_outlined;
  if (has(['mode', 'vêtement', 'vetement', 'habit', 'chaussure'])) return Icons.checkroom_outlined;
  if (has(['enfant', 'bébé', 'bebe', 'jouet'])) return Icons.toys_outlined;
  if (has(['auto', 'voiture', 'moto'])) return Icons.directions_car_outlined;
  if (has(['jardin', 'bricolage', 'outil'])) return Icons.handyman_outlined;
  return Icons.category_outlined;
}

/// Catégories de l'accueil sur UNE seule ligne qui défile horizontalement.
/// Toucher une catégorie l'ouvre dans l'accueil (même effet que l'onglet
/// du header) ; « Tout voir » ouvre l'onglet Catégories.
class HomeCategoryRow extends ConsumerWidget {
  const HomeCategoryRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const <Category>[];
    if (cats.isEmpty) return const SizedBox.shrink();
    final shown = cats.take(_maxItems).toList();

    // Pas de hauteur fixe : la ligne s'adapte à la taille de police (aucun débordement).
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < shown.length; i++)
            _Item(
              label: shown[i].name,
              imageUrl: shown[i].imageUrl,
              icon: _iconFor(shown[i].name),
              colors: _palette[i % _palette.length],
              onTap: () {
                HapticFeedback.selectionClick();
                ref.read(homeCategoryProvider.notifier).state = shown[i].id;
              },
            ),
          _Item(
            label: 'Tout voir',
            icon: Icons.grid_view_rounded,
            colors: const (Color(0xFFF3F4F6), Color(0xFF374151)),
            onTap: () => context.go('/categories'),
          ),
        ],
      ),
    );
  }
}

class _Item extends StatelessWidget {
  final String label;
  final String? imageUrl;
  final IconData icon;
  final (Color, Color) colors;
  final VoidCallback onTap;
  const _Item({
    required this.label,
    required this.icon,
    required this.colors,
    required this.onTap,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = colors;
    final fallback = Icon(icon, size: 24, color: fg);
    final hasImage = (imageUrl ?? '').isNotEmpty;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: _itemWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: _circle,
                height: _circle,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: hasImage
                    ? CachedNetworkImage(
                        imageUrl: imageUrl!,
                        width: _circle,
                        height: _circle,
                        fit: BoxFit.cover,
                        memCacheWidth: (_circle * dpr).round(),
                        placeholder: (_, __) => fallback,
                        errorWidget: (_, __, ___) => fallback,
                      )
                    : fallback,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTheme.body(size: 11.5, weight: FontWeight.w500, color: const Color(0xFF2A2A2A))
                    .copyWith(height: 1.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
