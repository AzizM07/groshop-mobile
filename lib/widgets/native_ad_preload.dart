// native_ad_preload.dart — Préchargement des pubs natives (Meta via LevelPlay).
//
// PRINCIPE
//  • Dès que le SDK est prêt (warmUp), on charge [target] pubs natives EN
//    AVANCE, sans attendre qu'un écran en ait besoin.
//  • Un emplacement pub (case, carte…) prend une pub déjà chargée avec take() :
//    elle s'affiche tout de suite au lieu de charger 2-4 s.
//  • Chaque pub prise est aussitôt remplacée en arrière-plan (réserve pleine).
//  • Une pub n'est jamais réutilisée après destroy() (règle LevelPlay) : une
//    case = une pub, la réserve se remplit pour la suivante.
//  • Réserve : pubs trop vieilles (> 20 min) ou en échec jetées ; après 3
//    échecs de suite, pause de 5 min (pas de spam réseau).
//
// INTERRUPTEUR : kNativePreload = false → retour au comportement d'avant
// (chaque case charge sa pub quand elle apparaît à l'écran).
//
// SÉCURITÉ (AdWatchdog) : si une pub préchargée reste 6 s VISIBLE à l'écran
// sans impression, elle est remplacée par une pub neuve. Une case hors de
// l'écran (préparée en bas de liste) n'est jamais remplacée pour rien.
// Dans les logs : « [ADS] ⚠️ préchargée sans impression » = le préchargement
// ne marche pas sur cet appareil → mettre kNativePreload à false.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

/// true = préchargement ; false = ancien comportement.
const bool kNativePreload = true;

/// Une pub native + son état.
class PooledNativeAd {
  PooledNativeAd._(this._pool);

  final NativePreloader _pool;
  late final LevelPlayNativeAd ad;

  bool loadStarted = false;
  bool loaded = false;
  bool failed = false;
  bool impressed = false;
  String? error;
  final DateTime created = DateTime.now();

  /// Appelé quand la pub passe à « chargée » ou « échec ».
  VoidCallback? onChange;

  bool _destroyed = false;

  bool get stale =>
      DateTime.now().difference(created) > const Duration(minutes: 20);

  /// Lance le chargement (sans effet s'il est déjà lancé).
  void start() {
    if (loadStarted || _destroyed) return;
    loadStarted = true;
    try {
      ad.loadAd();
    } catch (e) {
      failed = true;
      error = '$e';
      onChange?.call();
    }
  }

  void destroy() {
    if (_destroyed) return;
    _destroyed = true;
    onChange = null;
    try {
      ad.destroyAd();
    } catch (_) {}
  }
}

class _PoolListener extends LevelPlayNativeAdListener {
  _PoolListener(this.e);
  final PooledNativeAd e;

  @override
  void onAdLoaded(LevelPlayNativeAd nativeAd, AdInfo adInfo) {
    e.loaded = true;
    e._pool._failures = 0;
    debugPrint('[ADS] ✅ Natif chargé (préchargement)');
    e.onChange?.call();
  }

  @override
  void onAdLoadFailed(LevelPlayNativeAd nativeAd, IronSourceError error) {
    e.failed = true;
    e.error = error.toString();
    debugPrint('[ADS] ❌ Natif échec : ${e.error}');
    e._pool._onFailure();
    e.onChange?.call();
  }

  @override
  void onAdClicked(LevelPlayNativeAd nativeAd, AdInfo adInfo) {}

  @override
  void onAdImpression(LevelPlayNativeAd nativeAd, AdInfo adInfo) {
    e.impressed = true;
    debugPrint('[ADS] 👁 Natif affiché (impression)');
  }
}

class NativePreloader {
  NativePreloader._();
  static final NativePreloader instance = NativePreloader._();

  /// Nombre de pubs gardées prêtes.
  static const int target = 2;

  String? _placement;
  Future<bool> Function()? _ensureInit;
  bool _started = false;
  int _failures = 0;
  Timer? _retry;
  final List<PooledNativeAd> _pool = [];

  /// À appeler une fois au démarrage de l'app.
  /// [placement] : nom du placement Native LevelPlay (vide/null = défaut).
  /// [ensureInit] : future qui vaut true quand LevelPlay est initialisé.
  void configure({String? placement, required Future<bool> Function() ensureInit}) {
    _placement = placement;
    _ensureInit = ensureInit;
  }

  /// Démarre le préchargement dès que le SDK est prêt.
  Future<void> warmUp() async {
    final init = _ensureInit;
    if (!kNativePreload || init == null || _started) return;
    final bool ok = await init();
    if (!ok) return;
    _started = true;
    _refill();
  }

  PooledNativeAd create({required bool start, String? placement}) {
    final e = PooledNativeAd._(this);
    var builder = LevelPlayNativeAd.builder();
    final String? p = placement ?? _placement;
    if (p != null && p.isNotEmpty) {
      builder = builder.withPlacementName(p);
    }
    e.ad = builder.withListener(_PoolListener(e)).build();
    if (start) e.start();
    return e;
  }

  /// Donne une pub à un emplacement : une pub déjà chargée si possible,
  /// sinon une pub en cours de chargement, sinon une pub neuve (non lancée :
  /// elle se lance quand sa vue est créée).
  PooledNativeAd take({String? placement}) {
    if (kNativePreload && _started) {
      PooledNativeAd? got;
      final int i =
          _pool.indexWhere((e) => e.loaded && !e.failed && !e.stale);
      if (i >= 0) {
        got = _pool.removeAt(i);
      } else {
        final int j = _pool.indexWhere((e) => !e.failed && !e.stale);
        if (j >= 0) got = _pool.removeAt(j);
      }
      scheduleMicrotask(_refill);
      if (got != null) return got;
    }
    return create(start: false, placement: placement);
  }

  void _refill() {
    if (!_started || !kNativePreload) return;
    _pool.removeWhere((e) {
      if (e.failed || e.stale) {
        e.destroy();
        return true;
      }
      return false;
    });
    while (_pool.length < target && _failures < 3) {
      _pool.add(create(start: true));
    }
  }

  void _onFailure() {
    _failures++;
    _retry?.cancel();
    final int seconds = _failures >= 3 ? 300 : 30 * _failures;
    _retry = Timer(Duration(seconds: seconds), () {
      _retry = null;
      if (_failures >= 3) _failures = 0;
      _refill();
    });
  }
}

/// Vrai si le widget est réellement visible à l'écran (au moins 30 %).
bool adOnScreen(BuildContext context) {
  final ro = context.findRenderObject();
  if (ro is! RenderBox || !ro.attached || !ro.hasSize) return false;
  final size = MediaQuery.maybeSizeOf(context);
  if (size == null) return false;
  final Offset o = ro.localToGlobal(Offset.zero);
  final Rect r = o & ro.size;
  final Rect vis = r.intersect(Offset.zero & size);
  if (vis.isEmpty || r.height <= 0) return false;
  return vis.height / r.height >= 0.3;
}

/// Surveille une pub préchargée : si elle reste 6 s visible sans impression,
/// [onStuck] est appelé (une seule fois). S'arrête dès l'impression.
class AdWatchdog {
  Timer? _t;
  int _visibleSeconds = 0;

  void watch(BuildContext Function() ctx, PooledNativeAd e, VoidCallback onStuck) {
    cancel();
    _visibleSeconds = 0;
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (e.impressed || e._destroyed) {
        cancel();
        return;
      }
      BuildContext c;
      try {
        c = ctx();
      } catch (_) {
        cancel();
        return;
      }
      if (!c.mounted) {
        cancel();
        return;
      }
      if (adOnScreen(c)) {
        _visibleSeconds++;
      } else {
        _visibleSeconds = 0;
      }
      if (_visibleSeconds >= 6) {
        cancel();
        debugPrint('[ADS] ⚠️ préchargée sans impression → remplacée par une pub neuve');
        onStuck();
      }
    });
  }

  void cancel() {
    _t?.cancel();
    _t = null;
  }
}
