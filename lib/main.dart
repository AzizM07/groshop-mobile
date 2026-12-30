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
  String? _uid; // compte pour lequel ce téléphone reçoit les notifications
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Comptes connectés sur ce téléphone : la liste suit le compte ouvert, les autres sessions restent valides.
    ref.read(accountsProvider);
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
    super.dispose();
  }

  void _listen() {
    ref.listenManual(authProvider, (prev, next) {
      final uid = next.valueOrNull?.user?.id;
      if (uid == _uid || next.isLoading) return;
      _uid = uid;
      if (uid != null) {
        PushService.instance.register(ref.read(dioProvider)); // autre compte : le téléphone passe au nouveau
      } else {
        PushService.instance.unregister();
      }
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}