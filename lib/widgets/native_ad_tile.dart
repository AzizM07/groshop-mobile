import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';
import 'native_ad_pool.dart';
import 'native_ad_preload.dart';

/// Cellule native ad (Unity LevelPlay, modèle prédéfini « MEDIUM »).
///
/// Deux usages :
/// - Sans [width] / [height] / [autoHeight] : la cellule remplit la taille
///   imposée par le parent (comportement historique).
/// - Mode auto (dès qu'un de ces paramètres est donné) : la cellule calcule
///   elle-même sa hauteur = largeur (image carrée) + hauteur du texte, comme
///   une carte produit — [height] est alors ignoré. Elle se referme
///   complètement (0 × 0, [margin] compris) si aucune pub n'est dispo.
class NativeAdTile extends ConsumerStatefulWidget {
  const NativeAdTile({
    super.key,
    this.width,
    this.height,
    this.autoHeight = false,
    this.margin = EdgeInsets.zero,
  });

  /// Largeur imposée (obligatoire dans une rangée horizontale).
  final double? width;

  /// Ancien paramètre : conservé pour compatibilité, active le mode auto.
  final double? height;

  /// Mode auto sans largeur imposée (la cellule prend la largeur du parent).
  final bool autoHeight;

  /// Marge appliquée uniquement quand la cellule est visible.
  final EdgeInsets margin;

  bool get _selfSized => width != null || height != null || autoHeight;

  /// Hauteur d'une carte pub pour une largeur donnée : image carrée + texte.
  static double heightFor(BuildContext context, double width) {
    const fixed = 130.0; // ADS_V119 : place pour l'en-tete, le bouton d'action et la mention de la pub
    const text = 50.0;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    return width + fixed + text * scale;
  }

  @override
  ConsumerState<NativeAdTile> createState() => _NativeAdTileState();
}

class _NativeAdTileState extends ConsumerState<NativeAdTile>
    with AutomaticKeepAliveClientMixin {
  // NATIVE_PRELOAD_V131 : la pub vient de la réserve préchargée (NativePreloader).
  PooledNativeAd? _entry;
  bool _preloaded = false; // déjà chargée avant la création de la vue
  bool _retried = false;
  final AdWatchdog _watchdog = AdWatchdog();
  bool _loaded = false;
  bool _givenUp = false; // vrai = aucune pub dispo → on masque la cellule
  Timer? _timeout;
  // ADS_V126 : la vue native n'est creee que quand le fil ne defile pas.
  ValueNotifier<bool>? _scrolling;
  bool _viewAllowed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final n = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if (n != _scrolling) {
      _scrolling?.removeListener(_onScrollState);
      _scrolling = n;
      _scrolling?.addListener(_onScrollState);
    }
    if (!_viewAllowed && (_scrolling == null || !_scrolling!.value)) _viewAllowed = true;
  }

  void _onScrollState() {
    if (_viewAllowed || !mounted) return;
    if (!(_scrolling?.value ?? false)) setState(() => _viewAllowed = true);
  }

  @override
  void initState() {
    super.initState();
    if (!AdsConfig.enabled) {
      _givenUp = true; // pas de clé / pas Android : aucune pub
      return;
    }
    AdsService.init();
    AdsService.ready.addListener(_onReady);
    // SDK pas encore prêt : on lui laisse 15 s ; dès qu'il est prêt, la pub a 10 s pour arriver.
    _startTimeout(15);
    _createAd();
  }

  void _startTimeout(int seconds) {
    _timeout?.cancel();
    _timeout = Timer(Duration(seconds: seconds), () {
      if (!_loaded) AdsService.markNoFill();
      if (mounted && !_loaded) setState(() => _givenUp = true);
    });
  }

  void _onReady() {
    if (!mounted) return;
    if (_createAd()) setState(() {});
  }

  /// Prend une pub dans la réserve dès que le SDK est prêt. Renvoie true si prise.
  bool _createAd() {
    if (!AdsService.ready.value || _entry != null) return false;
    _startTimeout(30); // ADS_V127 : filet de securite, le vrai delai part quand la vue existe
    final e = NativePreloader.instance.take(placement: AdsConfig.nativePlacement);
    e.onChange = () => _onEntry(e);
    _entry = e;
    _preloaded = e.loaded;
    if (e.loaded) {
      _loaded = true; // déjà prête : affichage immédiat
      _timeout?.cancel();
      AdsService.markFilled();
    }
    return true;
  }

  void _onEntry(PooledNativeAd e) {
    if (e != _entry) return;
    if (e.loaded) {
      _timeout?.cancel();
      AdsService.markFilled();
      if (mounted) setState(() => _loaded = true);
    } else if (e.failed) {
      debugPrint('NATIVE AD FAIL >>> ${e.error}');
      AdsService.markNoFill();
      if (mounted) setState(() => _givenUp = true);
    }
  }

  void _onViewCreated() {
    final e = _entry;
    if (e == null) return;
    if (!_loaded) _startTimeout(12); // ADS_V127
    e.start(); // sans effet si le préchargement l'a déjà lancée
    if (_preloaded && !_retried) {
      // Sécurité : pub préchargée restée 6 s visible sans impression → pub neuve.
      _watchdog.watch(() => context, e, () {
        if (!mounted || _retried) return;
        _retried = true;
        final fresh = NativePreloader.instance
            .create(start: false, placement: AdsConfig.nativePlacement);
        fresh.onChange = () => _onEntry(fresh);
        e.destroy();
        setState(() {
          _entry = fresh;
          _loaded = false;
          _preloaded = false;
        });
      });
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _scrolling?.removeListener(_onScrollState);
    AdsService.ready.removeListener(_onReady);
    _watchdog.cancel();
    _entry?.destroy();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // Aucune pub : cellule refermée.
    if (_givenUp) return const SizedBox.shrink();

    final Widget body = LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth.isFinite ? c.maxWidth : 150.0;
      final h = c.maxHeight.isFinite ? c.maxHeight : NativeAdTile.heightFor(context, w);
      final e = _entry;
      return RepaintBoundary(child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: w,
          height: h,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (e != null && _viewAllowed)
                LevelPlayNativeAdView(
                  key: ObjectKey(e),
                  nativeAd: e.ad,
                  templateType: LevelPlayTemplateType.MEDIUM,
                  width: w,
                  height: h,
                  onPlatformViewCreated: _onViewCreated,
                ),
              // Skeleton tant que la pub n'est pas chargée.
              if (!_loaded || !_viewAllowed) const _AdSkeleton(),
            ],
          ),
        ),
      ));
    });

    if (!widget._selfSized) return body;

    return Padding(
      padding: widget.margin,
      child: LayoutBuilder(builder: (context, c) {
        final w = widget.width ?? (c.maxWidth.isFinite ? c.maxWidth : 150.0);
        return SizedBox(width: w, height: NativeAdTile.heightFor(context, w), child: body);
      }),
    );
  }
}

/// Skeleton animé (shimmer maison, sans package) affiché le temps qu'une pub
/// Skeleton fixe (sans animation) affiche le temps qu'une pub soit prete. Remplit la taille disponible.
class _AdSkeleton extends StatelessWidget {
  const _AdSkeleton();
  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0xFFF1F3F5),
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
      );
}
