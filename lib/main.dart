import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'core/app_ping.dart';
import 'core/app_update.dart';
import 'core/bugs.dart';
import 'core/i18n/i18n.dart';
import 'core/push_service.dart';
import 'data/api/api_client.dart';
import 'data/storage/cookie_store.dart';
import 'data/storage/shared_preferences_provider.dart';
import 'firebase_options.dart';
import 'state/accounts_provider.dart';
import 'state/auth_provider.dart';
// ⚠️ Fichier où est déclaré `routerProvider` : adapte le nom s'il diffère
// (dans VS Code : Ctrl+Shift+F → « final routerProvider »).
import 'routing/app_router.dart';
import 'features/auth/choose_shop.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Bugs.watch(); // BUGS_V1 : les erreurs arrivent dans l'admin (Publicités → Bugs)
  // Cache d'images plus grand : les photos déjà vues se réaffichent sans retélécharger.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 200 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 1500;

  // Firebase (notifications push). Une erreur ici ne doit jamais bloquer l'app.
  // PERF_V117 : démarre tout de suite, en parallèle du reste (attendu plus bas)
  final firebaseF = Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
      .then((_) => true)
      .catchError((Object e) {
    debugPrint('🔔 Firebase non initialisé : $e');
    return false;
  });

  // FAST_START_V1 : on n'attend que ce qui est local et rapide (cookies, préférences,
  // langue), puis le premier écran (ton splash animé) s'affiche tout de suite.
  // Firebase et les notifications finissent de démarrer EN ARRIÈRE-PLAN :
  // avant, l'app les attendait et Android gardait son icône à l'écran plusieurs secondes.
  final store = CookieStore();
  final dioF = buildDio(store);
  final prefsF = SharedPreferences.getInstance();
  final updateF = AppUpdate.init(); // n° de build installé (très rapide)
  final dio = await dioF;
  final prefs = await prefsF;
  await I18n.init(prefs); // langue choisie (fr / en / ar) + dictionnaires
  await updateF;

  // Conteneur créé ici (au lieu de ProviderScope) pour donner le routeur
  // au service de notifications : un tap sur une notification qui a lancé
  // l'app ouvre ainsi le bon écran.
  final container = ProviderContainer(overrides: [
    cookieStoreProvider.overrideWithValue(store),
    dioProvider.overrideWithValue(dio),
    sharedPreferencesProvider.overrideWithValue(prefs),
  ]);

  Bugs.start(dio, prefs, () => container.read(routerProvider).routerDelegate.currentConfiguration.uri.path);

  // Notifications prêtes quand Firebase l'est (sans bloquer le premier écran).
  final pushReady = firebaseF.then((ok) async {
    if (!ok) return false;
    try {
      await PushService.instance.init(router: container.read(routerProvider));
      return true;
    } catch (e) {
      debugPrint('🔔 PushService non initialisé : $e');
      return false;
    }
  });

  runApp(UncontrolledProviderScope(
    container: container,
    child: AppPingGate(child: _PushGate(ready: pushReady, child: const GroshopApp())),
  ));
}

/// Enregistre le téléphone pour les notifications dès que l'utilisateur est
/// connecté (au démarrage s'il l'est déjà, ou juste après sa connexion),
/// et le retire quand il se déconnecte.
class _PushGate extends ConsumerStatefulWidget {
  final Future<bool> ready;
  final Widget child;
  const _PushGate({required this.ready, required this.child});

  @override
  ConsumerState<_PushGate> createState() => _PushGateState();
}

class _PushGateState extends ConsumerState<_PushGate> {
  String? _uid, _sent; // comptes pour lesquels ce téléphone reçoit les notifications
  Timer? _later;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Comptes connectés sur ce téléphone : la liste suit le compte ouvert, les autres sessions restent valides.
    ref.read(accountsProvider);
    AuthNotifier.chooseShop = (shops) async {
      final root = ref.read(routerProvider).routerDelegate.navigatorKey.currentContext;
      return root == null || !root.mounted ? null : chooseShopPage(root, shops);
    };
    PushService.instance
      ..currentAccount = (() => ref.read(authProvider).valueOrNull?.user?.id)
      ..switchAccount = _openAccount;
    _life = AppLifecycleListener(onResume: _keepAlive);
    Future.delayed(const Duration(seconds: 8), _keepAlive);
    widget.ready.then((ok) {
      if (ok && mounted) _listen();
    });
  }

  void _keepAlive() {
    if (mounted) ref.read(accountsProvider.notifier).keepAlive();
  }

  @override
  void dispose() {
    _life.dispose();
    _later?.cancel();
    super.dispose();
  }

  /// Une notification concerne un autre compte de ce téléphone : on l'ouvre. Faux = ne pas ouvrir la page.
  Future<bool> _openAccount(String id) async {
    final a = ref.read(accountsProvider).where((x) => x.userId == id).firstOrNull;
    if (a == null) return false; // retiré de ce téléphone
    final router = ref.read(routerProvider);
    final r = await ref.read(accountsProvider.notifier).open(a);
    if (!mounted) return false;
    if (r == SwitchResult.done) router.go(a.isSupplier ? '/supplier' : '/');
    if (r == SwitchResult.expired) router.push('/login?ajout=1&email=${Uri.encodeQueryComponent(shownEmail(a.email))}');
    return r == SwitchResult.done;
  }

  void _listen() {
    ref.listenManual(accountsProvider, (_, __) => _syncPush());
    ref.listenManual(authProvider, (prev, next) {
      final uid = next.valueOrNull?.user?.id;
      if (uid == _uid || next.isLoading) return;
      _uid = uid;
      _syncPush();
    }, fireImmediately: true);
  }

  /// MULTI_PUSH_V1 : ce téléphone sonne pour le compte ouvert ET pour les autres comptes connectés.
  /// Petite attente : à la connexion, le compte et la liste changent l'un après l'autre.
  void _syncPush() {
    _later?.cancel();
    _later = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      if (ref.read(authProvider).isLoading) return _syncPush();
      final uid = ref.read(authProvider).valueOrNull?.user?.id, open = ref.read(cookieStoreProvider).slot;
      final others = {
        for (final a in ref.read(accountsProvider))
          if (!a.expired && a.userId != uid && a.slot != open) a.slot: a.userId,
      };
      final key = '$uid|${(others.values.toList()..sort()).join(',')}';
      if (key == _sent) return;
      _sent = key;
      if (uid == null && others.isEmpty) {
        PushService.instance.unregister();
      } else {
        PushService.instance.register(ref.read(dioProvider), others: others);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}