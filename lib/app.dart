import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/i18n/i18n.dart';
import 'core/theme.dart';
import 'core/update_gate.dart';
import 'data/api/products_api.dart';
import 'data/api/subscriptions_api.dart';
import 'features/search/search_screen.dart' show searchResultsProvider;
import 'state/account_data.dart';
import 'state/cart_provider.dart';
import 'state/conversation_provider.dart';
import 'state/notif_inbox_provider.dart';
import 'routing/app_router.dart';

class GroshopApp extends ConsumerWidget {
  const GroshopApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'GROSHOP',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
      // Architecture toujours de gauche à droite (onglets, barre du bas…), même
      // en arabe : seuls les textes et les blocs de contenu passent en RTL.
      builder: (context, child) => ValueListenableBuilder<String>(
        valueListenable: I18n.lang,
        builder: (context, lang, _) => Directionality(
          textDirection: TextDirection.ltr,
          child: UpdateGate(
            child: ValueListenableBuilder<bool>(
              valueListenable: accountChanging,
              builder: (_, changing, __) => changing
                  ? const ColoredBox(color: Colors.white, child: Center(child: CircularProgressIndicator(color: Color(0xFFFF8A00))))
                  : _LangRebuilder(lang: lang, child: child ?? const SizedBox.shrink()),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quand la langue change, reconstruit tout l'arbre (sans perdre l'état des
/// écrans) pour que les textes passés par `tr()` (hint, tooltip…) se mettent à jour.
class _LangRebuilder extends StatefulWidget {
  const _LangRebuilder({required this.lang, required this.child});
  final String lang;
  final Widget child;
  @override
  State<_LangRebuilder> createState() => _LangRebuilderState();
}

class _LangRebuilderState extends State<_LangRebuilder> {
  @override
  void didUpdateWidget(covariant _LangRebuilder old) {
    super.didUpdateWidget(old);
    if (old.lang != widget.lang) {
      // Les données serveur (noms de produits, catégories…) sont traduites par le
      // backend selon X-Lang : on les recharge dans la nouvelle langue.
      final c = ProviderScope.containerOf(context, listen: false);
      c.invalidate(recommendedProvider);
      c.invalidate(trendingProvider);
      c.invalidate(categoriesProvider);
      c.invalidate(categoryProductsProvider);
      c.invalidate(plansProvider);
      c.invalidate(mySubscriptionProvider);
      c.invalidate(notifInboxProvider);
      c.invalidate(searchResultsProvider);
      c.invalidate(conversationsProvider);
      c.read(cartProvider.notifier).refresh().catchError((_) {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        void rebuild(Element el) {
          el.markNeedsBuild();
          el.visitChildren(rebuild);
        }

        (context as Element).visitChildren(rebuild);
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
