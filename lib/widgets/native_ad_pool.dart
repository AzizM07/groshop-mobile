import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';
import 'native_ad_preload.dart';

/// Réglages des pubs (Unity LevelPlay).
///
/// La clé d'application n'est JAMAIS dans le code : elle est passée à la
/// compilation, par exemple
///   flutter run --dart-define=LEVELPLAY_APP_KEY=xxxx
///   flutter build appbundle --release --dart-define=LEVELPLAY_APP_KEY=xxxx
/// Sans clé (ou hors Android), aucune pub n'est chargée et les cases pub
/// se referment toutes seules : l'app fonctionne normalement.
class AdsConfig {
  static const appKey = String.fromEnvironment('LEVELPLAY_APP_KEY');

  /// Nom du placement « Native » créé dans LevelPlay (Setup > Placements).
  static const nativePlacement = 'Home_Screen';

  /// Diagnostic (jamais actif dans la version publiée) :
  ///   flutter run --release --dart-define=LEVELPLAY_APP_KEY=xxxx --dart-define=ADS_DEBUG=true
  static const adsDebug = bool.fromEnvironment('ADS_DEBUG');

  static bool get enabled => !kIsWeb && Platform.isAndroid && appKey.isNotEmpty;
}

/// Initialisation unique du SDK LevelPlay (sans jamais bloquer ni faire planter l'app).
class AdsService {
  static final ValueNotifier<bool> ready = ValueNotifier<bool>(false);

  /// Vrai dès qu'une demande de pub échoue (« no fill », réseau…) : le fil
  /// « Pour vous » arrête alors de réserver des emplacements vides pour les pubs.
  /// Repasse à faux si une pub se charge. Remis à zéro à chaque lancement de l'app.
  static final ValueNotifier<bool> noFill = ValueNotifier<bool>(false);
  static bool _started = false;

  /// Vaut true dès que LevelPlay est prêt (false si pas de pub / délai 20 s).
  static Future<bool> waitReady() async {
    if (!AdsConfig.enabled) return false;
    await init();
    if (ready.value) return true;
    final c = Completer<bool>();
    late VoidCallback l;
    l = () {
      if (ready.value && !c.isCompleted) {
        ready.removeListener(l);
        c.complete(true);
      }
    };
    ready.addListener(l);
    return c.future.timeout(const Duration(seconds: 20), onTimeout: () {
      ready.removeListener(l);
      return false;
    });
  }

  // Réessais automatiques après un échec (secondes) : 30 s, 1 min, 2 min, puis toutes les 5 min.
  static const _retryDelays = <int>[30, 60, 120, 300];
  static int _retryStep = 0;
  static Timer? _retryTimer;

  /// Une demande de pub a échoué : plus d'emplacement pub pour l'instant (aucun trou), puis l'app
  /// réessaie toute seule. La session n'est JAMAIS bloquée pour de bon.
  static void markNoFill() {
    noFill.value = true;
    if (_retryTimer?.isActive ?? false) return;
    final s = _retryDelays[_retryStep < _retryDelays.length ? _retryStep : _retryDelays.length - 1];
    _retryStep++;
    _retryTimer = Timer(Duration(seconds: s), () {
      _retryTimer = null;
      noFill.value = false; // les emplacements reviennent → une nouvelle demande de pub part
    });
  }

  /// Une pub s'est chargée : on repart à zéro.
  static void markFilled() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryStep = 0;
    noFill.value = false;
  }

  static Future<void> init() async {
    if (!AdsConfig.enabled || _started) return;
    _started = true;
    try {
      if (AdsConfig.adsDebug) {
        // journaux détaillés des réseaux (Meta, ironSource...) + Test Suite : seulement en diagnostic
        LevelPlay.setAdaptersDebug(true);
        LevelPlay.setMetaData({'is_test_suite': ['enable']});
      }
      final request = LevelPlayInitRequest.builder(AdsConfig.appKey).build();
      await LevelPlay.init(initRequest: request, initListener: _InitListener());
    } catch (e) {
      debugPrint('ADS INIT ERR >>> $e');
      _started = false; // on pourra réessayer au prochain affichage
    }
  }
}

class _InitListener implements LevelPlayInitListener {
  @override
  void onInitSuccess(LevelPlayConfiguration configuration) {
    debugPrint('ADS INIT OK');
    AdsService.ready.value = true;
    if (AdsConfig.adsDebug) LevelPlay.launchTestSuite();
  }

  @override
  void onInitFailed(LevelPlayInitError error) {
    debugPrint('ADS INIT FAIL >>> $error');
    AdsService._started = false; // permet de retenter l'init plus tard
  }
}

/// Conservé pour l'accueil (qui « précharge » les pubs à l'ouverture) :
/// il démarre juste le SDK, chaque case pub charge ensuite sa propre pub.
final nativeAdPoolProvider =
    NotifierProvider<NativeAdPool, List<Object>>(NativeAdPool.new);

class NativeAdPool extends Notifier<List<Object>> {
  @override
  List<Object> build() {
    AdsService.init();
    // NATIVE_PRELOAD_V131 : réserve de pubs natives préchargées dès l'ouverture.
    NativePreloader.instance.configure(
      placement: AdsConfig.nativePlacement,
      ensureInit: AdsService.waitReady,
    );
    NativePreloader.instance.warmUp();
    return const [];
  }
}
