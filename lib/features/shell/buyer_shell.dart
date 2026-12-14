import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/supplier_mode.dart';
import '../../core/theme.dart';
import '../../state/cart_provider.dart';
import '../../state/unread_provider.dart';
import '../home/widgets/home_header.dart' show homeCategoryProvider;
import 'live_messages_refresh.dart';

const _idle = Color(0xFF8A93A0);
const _badge = Color(0xFFFF7F02);

class BuyerShell extends ConsumerWidget {
  final StatefulNavigationShell shell;
  const BuyerShell({super.key, required this.shell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeCat = ref.watch(homeCategoryProvider);
    // Retour système : depuis Messages / Panier / Catégories / Compte on revient
    // d'abord à l'Accueil ; l'app ne se ferme que depuis l'Accueil.
    return PopScope(
      // Depuis une catégorie de l'accueil : retour sur « Pour vous » avant de quitter.
      canPop: shell.currentIndex == 0 && homeCat == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (shell.currentIndex == 0) {
          ref.read(homeCategoryProvider.notifier).state = null;
        } else {
          shell.goBranch(0);
        }
      },
      child: Scaffold(
      body: LiveMessagesRefresh(child: shell),
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        const SupplierBackBanner(),
        Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE8EAED), width: 0.5)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 54,
            child: Row(
              children: [
                _Tab(icon: LucideIcons.house, label: 'Accueil', index: 0, shell: shell),
                _Tab(icon: LucideIcons.layoutGrid, label: 'Catégories', index: 1, shell: shell),
                _Tab(icon: LucideIcons.messageCircle, label: 'Messages', index: 2, shell: shell),
                _Tab(icon: LucideIcons.shoppingCart, label: 'Panier', index: 3, shell: shell, showCartBadge: true),
                _Tab(icon: LucideIcons.circleUser, label: 'Compte', index: 4, shell: shell),
              ],
            ),
          ),
        ),
      ),
      ]),
    ));
  }
}

class _Tab extends ConsumerWidget {
  final IconData icon;
  final String label;
  final int index;
  final StatefulNavigationShell shell;
  final bool showCartBadge;
  const _Tab({
    required this.icon,
    required this.label,
    required this.index,
    required this.shell,
    this.showCartBadge = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = shell.currentIndex == index;
    final color = active ? AppColors.primary : _idle;
    final count = showCartBadge
        ? ref.watch(cartProvider).count
        : (label == 'Messages' ? ref.watch(unreadMessagesProvider) : 0);

    return Expanded(
      child: InkWell(
        onTap: () {
          // « Accueil » : toujours l'onglet « Pour vous » (même si on avait ouvert une catégorie).
          if (index == 0) ref.read(homeCategoryProvider.notifier).state = null;
          shell.goBranch(index, initialLocation: index == shell.currentIndex);
        },
        child: Column(
          children: [
            // Ligne d'accent en haut (style C)
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 2.5,
              color: active ? AppColors.primary : Colors.transparent,
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(icon, size: 20, color: color),
                      if (count > 0)
                        Positioned(
                          top: -6, right: -10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            constraints: const BoxConstraints(minWidth: 17),
                            height: 17,
                            decoration: BoxDecoration(
                              color: _badge,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              count > 99 ? '99+' : '$count',
                              style: AppTheme.body(size: 10, weight: FontWeight.w700, color: Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(label, style: AppTheme.body(size: 10, weight: active ? FontWeight.w600 : FontWeight.w500, color: color)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
