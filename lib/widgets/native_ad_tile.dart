import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';
import 'native_ad_pool.dart';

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
    this.wide = false,
    this.margin = EdgeInsets.zero,
  });

  /// Largeur imposée (obligatoire dans une rangée horizontale).
  final double? width;

  /// Ancien paramètre : conservé pour compatibilité, active le mode auto.
  final double? height;

  /// Mode auto sans largeur imposée (la cellule prend la largeur du parent).
  final bool autoHeight;

  /// ADS_V121 : pub pleine largeur (format paysage, plus haute que large/2) au lieu d'une carte produit.
  final bool wide;

  /// Marge appliquée uniquement quand la cellule est visible.
  final EdgeInsets margin;

  bool get _selfSized => width != null || height != null || autoHeight;

  /// Hauteur d'une carte pub pour une largeur donnée : image carrée + texte.
  static double heightFor(BuildContext context, double width, {bool wide = false}) {
    const fixed = 130.0; // ADS_V119 : place pour l'en-tete, le bouton d'action et la mention de la pub
    const text = 50.0;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    // ADS_V121 : pleine largeur = media 16:9 + en-tete + texte + bouton + mention, avec de la marge.
    if (wide) return width * 0.5625 + 150 + 60 * scale;
    return width + fixed + text * scale;
  }

  @override
  ConsumerState<NativeAdTile> createState() => _NativeAdTileState();
}

class _NativeAdTileState extends ConsumerState<NativeAdTile>
    with AutomaticKeepAliveClientMixin {
  LevelPlayNativeAd? _ad;
  bool _loaded = false;
  bool _givenUp = false; // vrai = aucune pub dispo → on masque la cellule
  Timer? _timeout;

  @override
  bool get wantKeepAlive => true;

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

  /// Crée la pub dès que le SDK est prêt. Renvoie true si elle vient d'être créée.
  bool _createAd() {
    if (!AdsService.ready.value || _ad != null) return false;
    _startTimeout(10);
    _ad = LevelPlayNativeAd.builder()
        .withPlacementName(AdsConfig.nativePlacement)
        .withListener(_NativeListener(
          onLoaded: () {
            AdsService.markFilled();
            if (mounted) setState(() => _loaded = true);
          },
          onFailed: (msg) {
            debugPrint('NATIVE AD FAIL >>> $msg');
            AdsService.markNoFill();
            if (mounted) setState(() => _givenUp = true);
          },
        ))
        .build();
    return true;
  }

  @override
  void dispose() {
    _timeout?.cancel();
    AdsService.ready.removeListener(_onReady);
    try {
      _ad?.destroyAd();
    } catch (_) {}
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
      final ad = _ad;
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: w,
          height: h,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (ad != null)
                LevelPlayNativeAdView(
                  nativeAd: ad,
                  templateType: LevelPlayTemplateType.MEDIUM,
                  width: w,
                  height: h,
                  onPlatformViewCreated: () => ad.loadAd(),
                ),
              // Skeleton tant que la pub n'est pas chargée.
              if (!_loaded) const _AdSkeleton(),
            ],
          ),
        ),
      );
    });

    if (!widget._selfSized) return body;

    return Padding(
      padding: widget.margin,
      child: LayoutBuilder(builder: (context, c) {
        final w = widget.width ?? (c.maxWidth.isFinite ? c.maxWidth : 150.0);
        return SizedBox(width: w, height: NativeAdTile.heightFor(context, w, wide: widget.wide), child: body);
      }),
    );
  }
}

class _NativeListener extends LevelPlayNativeAdListener {
  _NativeListener({required this.onLoaded, required this.onFailed});
  final VoidCallback onLoaded;
  final void Function(String message) onFailed;

  @override
  void onAdLoaded(LevelPlayNativeAd nativeAd, AdInfo adInfo) => onLoaded();

  @override
  void onAdLoadFailed(LevelPlayNativeAd nativeAd, IronSourceError error) =>
      onFailed(error.toString());

  @override
  void onAdClicked(LevelPlayNativeAd nativeAd, AdInfo adInfo) {}

  @override
  void onAdImpression(LevelPlayNativeAd nativeAd, AdInfo adInfo) {}
}

/// Skeleton animé (shimmer maison, sans package) affiché le temps qu'une pub
/// soit prête. Remplit la taille disponible → aucun saut de layout.
class _AdSkeleton extends StatefulWidget {
  const _AdSkeleton();
  @override
  State<_AdSkeleton> createState() => _AdSkeletonState();
}

class _AdSkeletonState extends State<_AdSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
        ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(
              begin: Alignment(-1 - 2 * _c.value, 0),
              end: Alignment(1 - 2 * _c.value, 0),
              colors: const [Color(0xFFEDEFF1), Color(0xFFF6F7F8), Color(0xFFEDEFF1)],
              stops: const [0.35, 0.5, 0.65],
            ),
          ),
        );
      },
    );
  }
}
