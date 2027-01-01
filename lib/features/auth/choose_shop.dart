// MULTI_SHOPS_V1 — « Choisissez votre boutique » : un e-mail et un mot de passe qui ouvrent plusieurs boutiques.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/app_image_cache.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../../data/api/auth_api.dart';

const _orange = Color(0xFFFF8A00);
const _ink = Color(0xFF1F2937);
const _mute = Color(0xFF6B7280);

/// Renvoie l'identifiant choisi (retour arrière : null, la première boutique s'ouvre).
Future<String?> chooseShopPage(BuildContext root, List<ShopChoice> shops) =>
    Navigator.of(root, rootNavigator: true).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _ChooseShop(shops)));

class _ChooseShop extends StatelessWidget {
  final List<ShopChoice> shops;
  const _ChooseShop(this.shops);

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                children: [
                  Text('Choisissez votre boutique', style: AppTheme.body(size: 24, weight: FontWeight.w600, color: _ink)),
                  const SizedBox(height: 8),
                  Text('Elles restent toutes connectées : changez quand vous voulez avec « Changer de compte ».',
                      style: AppTheme.body(size: 14.5, color: _mute).copyWith(height: 1.45)),
                  const SizedBox(height: 20),
                  for (final s in shops) Padding(padding: const EdgeInsets.only(bottom: 10), child: _card(context, s)),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _card(BuildContext context, ShopChoice s) {
    final letter = Text.raw(s.name.isEmpty ? '?' : s.name.characters.first.toUpperCase(),
        style: AppTheme.body(size: 18, weight: FontWeight.w600, color: _orange));
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE2E5EA))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.pop(context, s.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(color: Color(0xFFFFF1E3), shape: BoxShape.circle),
              child: (s.photo ?? '').isEmpty
                  ? letter
                  : CachedNetworkImage(
                      cacheManager: AppImageCache.instance,
                      imageUrl: s.photo!,
                      width: 46,
                      height: 46,
                      memCacheWidth: 180,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => const SizedBox.shrink(),
                      errorWidget: (_, __, ___) => Center(child: letter)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.raw(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 16.5, weight: FontWeight.w500, color: _ink)),
                if (s.role != 'supplier')
                  Text('Compte client', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 13, color: _mute)),
              ]),
            ),
            const SizedBox(width: 10),
            const Icon(GsIcons.chevronRight, size: 20, color: _orange),
          ]),
        ),
      ),
    );
  }
}
