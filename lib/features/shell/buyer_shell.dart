import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/supplier_mode.dart';
import '../home/widgets/home_header.dart' show homeCategoryProvider;
import 'bottom_bar.dart';
import 'live_messages_refresh.dart';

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
        GsBottomBar(
          index: shell.currentIndex,
          onTap: (i) {
            // « Accueil » : toujours l'onglet « Pour vous » (même si on avait ouvert une catégorie).
            if (i == 0) ref.read(homeCategoryProvider.notifier).state = null;
            shell.goBranch(i, initialLocation: i == shell.currentIndex);
          },
        ),
      ]),
    ));
  }
}
