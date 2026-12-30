import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../state/auth_provider.dart';
import '../state/cart_provider.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/signup_screen.dart';
import '../features/home/home_screen.dart';
import '../features/shell/buyer_shell.dart';
import '../features/categories/categories_screen.dart';
import '../features/search/search_screen.dart';
import '../features/search/search_entry_screen.dart';
import '../features/search/visual_search_screen.dart';
import '../features/supplier/supplier_shell.dart';
import '../core/supplier_mode.dart';
import '../features/supplier/supplier_dashboard_screen.dart';
import '../features/supplier/supplier_orders_screen.dart';
import '../features/supplier/supplier_order_detail_screen.dart';
import '../features/supplier/supplier_products_screen.dart';
import '../features/supplier/supplier_product_form_screen.dart';
import '../features/supplier/supplier_messages_screen.dart';
import '../features/supplier/supplier_settings_screen.dart';
import '../features/supplier/supplier_stats_screen.dart';
import '../features/supplier/supplier_reviews_screen.dart';
import '../features/supplier/supplier_access_screen.dart';
import '../features/supplier/supplier_profile_screen.dart';
import '../features/product/product_screen.dart';
import '../features/cart/cart_screen.dart';
import '../features/checkout/checkout_screen.dart';
import '../features/orders/order_confirmation_screen.dart';
import '../features/account/account_screen.dart';
import '../features/messages/messages_screen.dart';
import '../features/messages/chat_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/favoris/favoris_screen.dart';
import '../features/historique/historique_screen.dart';
import '../features/boutiques/boutiques_suivies_screen.dart';
import '../features/orders/commandes_screen.dart';
import '../features/assistance/assistance_screen.dart';
import '../features/settings/settings_screen.dart';
import '../widgets/page_kit.dart' show TabFrame;
import '../features/settings/notification_prefs_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/addresses/addresses_screen.dart';
import '../features/orders/submit_review_screen.dart';
import '../features/auth/pending_screen.dart';
import '../features/supplier/supplier_plan_screen.dart';
import '../features/supplier/supplier_verification_screen.dart';
import '../features/supplier/supplier_badge_screen.dart'; // BADGE_APP_V113
import '../features/supplier/supplier_ads_screen.dart';
import '../features/supplier/supplier_ads_create_screen.dart';
import '../features/trending/trending_screen.dart';
import '../features/resellers/reseller_screen.dart'; // RESELLERS_APP_V1
import '../core/after_login.dart';
import '../features/medical/medical_screen.dart';
import '../features/services/services_screen.dart';
import '../features/wanted/wanted_screen.dart';
import '../features/resellers/pro_verification_screen.dart';
import '../widgets/page_tracker.dart';

class _RouterNotifier extends ChangeNotifier {
  final Ref _ref;
  bool _wasIn = false;
  _RouterNotifier(this._ref) {
    _ref.listen(authProvider, (_, __) => notifyListeners());
  }

  String? redirect(BuildContext context, GoRouterState state) {
    final loc = state.matchedLocation;

    // Le splash gère lui-même sa sortie → on ne le redirige jamais.
    if (loc == '/splash') return null;

    final auth = _ref.read(authProvider);
    if (auth.isLoading) return null;

    final st = auth.valueOrNull ?? const AuthState();
    final loggedIn = st.isAuthenticated;
    final isSupplier = st.isSupplier;
    // « Ajouter un compte » : la page de connexion s'ouvre même connecté.
    final adding = state.uri.queryParameters['ajout'] == '1';
    final onAuthPage = !adding && (loc == '/login' || loc == '/signup');

    final protected = loc.startsWith('/dashboard') ||
        loc.startsWith('/supplier') ||
        loc.startsWith('/messages/') || // fil de discussion + brouillon /messages/new
        loc.startsWith('/checkout') || // /checkout + /checkout/paiement
        loc.startsWith('/commande/') || // /commande/confirmation
        loc == '/favoris' ||
        loc == '/adresses' ||
        loc == '/avis' ||
        loc == '/historique' ||
        loc == '/boutiques-suivies' ||
        loc == '/commandes' ||
        loc == '/verification-pro' ||
        loc == '/assistance' ||
        loc.startsWith('/parametres');

    if (!loggedIn) {
      if (supplierBrowsing.value) Future.microtask(() => supplierBrowsing.value = false);
      final leaving = _wasIn; // vient de se déconnecter : la page d'avant n'est pas à rouvrir
      _wasIn = false;
      if (protected && !leaving) AfterLogin.remember(state.uri.toString());
      return protected ? '/login' : null;
    }

    _wasIn = true;
    if (isSupplier && !supplierBrowsing.value && (loc == '/' || loc.startsWith('/dashboard'))) return '/supplier';

    if (loc.startsWith('/supplier')) {
      if (!isSupplier) return '/';
      final sup = st.supplier;
      if (sup == null) return '/pending';
      // Comme le site : dossier pas encore validé = espace ouvert (produits, dossier…), sans formule à payer ;
      // validé sans formule active = seulement la page Abonnement.
      if (!sup.isApproved) return loc == '/supplier/plan' ? '/supplier/verification' : null;
      if (!sup.hasActiveSubscription && loc != '/supplier/plan') return '/supplier/plan';
    }

    if (loc == '/pending' && isSupplier && st.supplier != null) return '/supplier';

    if (onAuthPage) {
      return AfterLogin.home(AfterLogin.take(), isSupplier);
    }
    return null;
  }
}

final _routerNotifierProvider = Provider<_RouterNotifier>((ref) => _RouterNotifier(ref));

final _rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(_routerNotifierProvider);
  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/splash',
    refreshListenable: notifier,
    redirect: notifier.redirect,
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),

      // ── Coque acheteur avec barre du bas (5 branches) ──
      StatefulShellRoute.indexedStack(
        pageBuilder: (_, state, shell) => NoTransitionPage(key: state.pageKey, child: BuyerShell(shell: shell)),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/', builder: (_, __) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/categories', builder: (_, __) => const CategoriesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/dashboard/messages', builder: (_, __) => const MessagesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/panier', builder: (_, __) => const PageTracker(pageType: 'cart', child: CartScreen()))]),
          StatefulShellBranch(routes: [GoRoute(path: '/dashboard', builder: (_, __) => const AccountScreen())]),
        ],
      ),

      // ── Hors coque (pas de barre du bas) ──
      // Page de saisie de recherche (historique + autocomplétion).
      GoRoute(
        path: '/recherche',
        builder: (_, s) => SearchEntryScreen(initialQuery: s.extra as String?),
      ),
      // Résultats : lit ?cat=<id> et ?q=<texte> (recherche texte, liens directs).
      // Les catégories de l'accueil s'affichent DANS l'accueil (header fixe).
      GoRoute(
        path: '/search',
        builder: (_, s) => SearchScreen(
          categoryId: s.uri.queryParameters['cat'],
          query: s.uri.queryParameters['q'],
        ),
      ),
      // Recherche par image : fichier local via extra, OU ?url=<image publique>.
      GoRoute(
        path: '/visual-search',
        builder: (_, s) => VisualSearchScreen(
          imagePath: s.extra is String ? s.extra as String : '',
          imageUrl: s.uri.queryParameters['url'],
          medical: s.uri.queryParameters['medical'] == '1',
        ),
      ),
      // Best Sellers plein écran (titre de la section sur l'accueil).
      GoRoute(path: '/tendances', builder: (_, __) => const TrendingScreen()),
      GoRoute(path: '/produit/:id', builder: (_, s) => ProductScreen(id: s.pathParameters['id']!)),
      // ── Espaces (comme le site) ──
      GoRoute(
        path: '/medical',
        builder: (_, s) => TabFrame(
          index: 0,
          medical: true,
          child: MedicalScreen(
            key: ValueKey('${s.uri}'),
            category: s.uri.queryParameters['cat'] ?? '',
            query: s.uri.queryParameters['q'] ?? '',
            typing: s.uri.queryParameters['recherche'] == '1',
          ),
        ),
      ),
      GoRoute(
        path: '/medical/produit/:id',
        builder: (_, s) => ProductScreen(id: s.pathParameters['id']!),
      ),
      GoRoute(path: '/services', builder: (_, __) => const TabFrame(index: -1, child: ServicesScreen())),
      GoRoute(
        path: '/je-cherche',
        builder: (_, s) {
          final q = s.uri.queryParameters;
          return TabFrame(
            index: -1,
            child: WantedScreen(
              key: ValueKey('${s.uri}'),
              open: q['d'] ?? '',
              offerToken: q['offre'] ?? '',
              requestToken: q['demande'] ?? '',
              writing: q['nouveau'] == '1',
              name: q['q'] ?? '',
            ),
          );
        },
      ),
      // Vitrine publique fournisseur (par slug).
      GoRoute(path: '/fournisseur/:slug', builder: (_, s) => SupplierProfileScreen(slug: s.pathParameters['slug']!)),

      // ── Messagerie ──
      // ⚠️ /messages/new AVANT /messages/:id, sinon « new » serait lu comme un id.
      // Fil BROUILLON ouvert depuis une fiche produit (contexte via `extra`) :
      // rien n'est créé en base avant le 1er message.
      GoRoute(
        path: '/messages/new',
        builder: (_, s) => ChatScreen(draft: s.extra is ChatDraft ? s.extra as ChatDraft : null),
      ),
      GoRoute(path: '/messages/:id', builder: (_, s) => ChatScreen(
          conversationId: s.pathParameters['id']!,
          hint: s.extra is ChatHint ? s.extra as ChatHint : null,
          // Un fournisseur répond à ses clients (sauf s'il parcourt GROSHOP comme acheteur)
          supplierSide: ref.read(authProvider).valueOrNull?.isSupplier ?? false)),

      // ── Checkout : livraison (adresse + mode) ──
      // Les lignes cochées arrivent du panier via `extra`. Sans extra (lien
      // direct, redémarrage à chaud), on retombe sur tout le panier.
      GoRoute(
        path: '/checkout',
        builder: (_, s) {
          final extra = s.extra;
          final lines = extra is List<CheckoutLine>
              ? extra
              : ref
                  .read(cartProvider)
                  .items
                  .map((it) => CheckoutLine(
                        cartItemId: it.id,
                        productId: it.productId.toString(),
                        quantity: it.quantity,
                      ))
                  .toList();
          return PageTracker(pageType: 'checkout', child: CheckoutScreen(lines: lines));
        },
      ),
      // Appelées par CheckoutScreen — écrans encore à construire.
      // Confirmation : commande passée via `extra` (juste après le POST)…
      GoRoute(
        path: '/commande/confirmation',
        builder: (_, s) => OrderConfirmationScreen(
          order: s.extra is Map ? Map<String, dynamic>.from(s.extra as Map) : null,
        ),
      ),
      // …ou rechargée par id (lien depuis « Mes commandes », notification…).
      GoRoute(
        path: '/commande/:id/confirmation',
        builder: (_, s) => OrderConfirmationScreen(orderId: s.pathParameters['id']),
      ),
      GoRoute(path: '/dashboard/addresses', builder: (_, __) => const TabFrame(child: AddressesScreen())),
      GoRoute(path: '/adresses', builder: (_, __) => const TabFrame(child: AddressesScreen())),
      GoRoute(
        path: '/avis',
        builder: (_, s) => SubmitReviewScreen(item: s.extra is Map ? Map<String, dynamic>.from(s.extra as Map) : null),
      ),

      GoRoute(path: '/login', builder: (_, s) => LoginScreen(
          adding: s.uri.queryParameters['ajout'] == '1', email: s.uri.queryParameters['email'] ?? '')),
      GoRoute(path: '/signup', builder: (_, s) => SignupScreen(adding: s.uri.queryParameters['ajout'] == '1')),
      GoRoute(path: '/pending', builder: (_, __) => const PendingScreen()),

      // ── Commandes acheteur (?tab=pending|in_production|shipped|delivered|review) ──
      GoRoute(
        path: '/commandes',
        builder: (_, s) => TabFrame(child: CommandesScreen(initialTab: s.uri.queryParameters['tab'])),
      ),

      // ── Assistance (chat centre d'aide) & paramètres ──
      GoRoute(path: '/assistance', builder: (_, __) => const AssistanceScreen()),
      GoRoute(path: '/parametres', builder: (_, __) => const TabFrame(child: SettingsScreen())),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/parametres/notifications', builder: (_, __) => const TabFrame(child: NotificationPrefsScreen())),

      // ── Mon activité ──
      // ── Espace revendeurs + vérification du compte pro (comme le site) ──
      GoRoute(
        path: '/revendeurs',
        builder: (_, s) => TabFrame(index: -1, child: ResellerScreen(initialBrand: s.uri.queryParameters['marque'])),
      ),
      GoRoute(path: '/verification-pro', builder: (_, __) => const TabFrame(child: ProVerificationScreen())),
      GoRoute(path: '/favoris', builder: (_, __) => const TabFrame(child: FavorisScreen())),
      GoRoute(path: '/historique', builder: (_, __) => const TabFrame(child: HistoriqueScreen())),
      GoRoute(path: '/boutiques-suivies', builder: (_, __) => const TabFrame(child: BoutiquesSuiviesScreen())),

      // ── Espace fournisseur (coque avec barre du bas) ──
      GoRoute(path: '/supplier', pageBuilder: (_, st) => NoTransitionPage(key: st.pageKey, child: const SupplierShell(index: 0, child: SupplierDashboardScreen()))),
      GoRoute(path: '/supplier/orders', pageBuilder: (_, s) => NoTransitionPage(key: s.pageKey, child: SupplierShell(index: 1, child: SupplierOrdersScreen(initialTab: s.uri.queryParameters['tab'])))),
      // Détail d'une commande (client, livraison, articles) + Accepter / Refuser
      GoRoute(
        path: '/supplier/orders/:id',
        builder: (_, s) => SupplierOrderDetailScreen(orderId: s.pathParameters['id'] ?? ''),
      ),
      GoRoute(path: '/supplier/products', pageBuilder: (_, st) => NoTransitionPage(key: st.pageKey, child: SupplierShell(index: 2, child: SupplierProductsScreen(key: ValueKey(st.uri.query), filter: st.uri.queryParameters['statut'])))),
      GoRoute(path: '/supplier/messages', pageBuilder: (_, st) => NoTransitionPage(key: st.pageKey, child: const SupplierShell(index: 3, child: SupplierMessagesScreen()))),
      GoRoute(path: '/supplier/settings', pageBuilder: (_, st) => NoTransitionPage(key: st.pageKey, child: const SupplierShell(index: -1, child: SupplierSettingsScreen()))),

      // ── Espace fournisseur (plein écran, sans barre du bas) ──
      GoRoute(path: '/supplier/stats', pageBuilder: (_, st) => NoTransitionPage(key: st.pageKey, child: const SupplierShell(index: 4, child: SupplierStatsScreen()))),
      GoRoute(path: '/supplier/reviews', builder: (_, __) => const SupplierShell(index: -1, child: SupplierReviewsScreen())),
      GoRoute(path: '/supplier/access', builder: (_, __) => const SupplierShell(index: -1, child: SupplierAccessScreen())),
      // Formulaire produit : ajout…
      GoRoute(
        path: '/supplier/products/new',
        builder: (_, __) => const SupplierProductFormScreen(),
      ),
      // …et modification d'un produit existant.
      GoRoute(
        path: '/supplier/products/:id/edit',
        builder: (_, s) => SupplierProductFormScreen(productId: s.pathParameters['id'], field: s.uri.queryParameters['champ']),
      ),
      GoRoute(path: '/supplier/plan', builder: (_, __) => Consumer(
          // Sans formule active, l'espace est fermé : pas de menu.
          builder: (_, ref, __) => (ref.watch(authProvider).valueOrNull?.supplier?.hasActiveSubscription ?? false)
              ? const SupplierShell(index: -1, child: SupplierPlanScreen())
              : const SupplierPlanScreen())),
      GoRoute(path: '/supplier/verification', builder: (_, __) => const SupplierShell(index: -1, child: SupplierVerificationScreen())),
      GoRoute(path: '/supplier/badge', builder: (_, __) => const SupplierShell(index: -1, child: SupplierBadgeScreen())),
      GoRoute(path: '/supplier/ads', builder: (_, __) => const SupplierShell(index: -1, child: SupplierAdsScreen())),
      GoRoute(path: '/supplier/ads/new', builder: (_, __) => const SupplierAdsCreateScreen()),
    ],
  );
});
