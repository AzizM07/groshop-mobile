import 'dart:async';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lottie/lottie.dart';
import '../../../core/theme.dart';
import '../../../data/models/category.dart';
import '../../search/search_screen.dart' show CatalogPrefetch;
import 'mobile_hero_grid.dart' show heroColorProvider;

// ═══════════════ Réglages rapides ═══════════════

/// Logo GROSHOP en haut à gauche du header (accueil).
/// true = la ligne du logo se replie quand on fait défiler (gain de place),
/// false = le logo reste toujours visible.
const _hideLogoOnScroll = true;

/// Hauteur du logo dans le header.
const _logoHeight = 30.0;

/// L'ancienne animation Lottie du logo au lancement.
/// false = remplacée par le logo fixe à gauche (nouveau design).
const _playLogoIntro = false;

/// Animation du logo jouée au lancement, au-dessus de la barre de recherche.
/// Fichier Lottie (.json) — à déclarer dans pubspec.yaml (assets/lottie/).
const _introAsset = 'assets/lottie/logo_intro.json';

/// Hauteur réservée à l'animation (la barre de recherche est en dessous).
const _introHeight = 56.0;

/// Zoom VISUEL de l'animation : l'agrandit sans changer la hauteur ni
/// l'espace qu'elle occupe (1.0 = taille normale, 1.3 = +30 %).
/// Utile car beaucoup de fichiers Lottie ont une marge vide autour du dessin.
const _introScale = 1.5;

/// Position de l'animation dans son espace (Alignment.centerLeft = à gauche).
const _introAlignment = Alignment.center;

/// true = force l'animation en blanc (utile si elle est orange sur fond orange).
const _introWhite = false;

/// Pause après la fin de l'animation, puis durée du repli.
const _introHold = Duration(milliseconds: 250);
const _introCollapse = Duration(milliseconds: 420);

/// Sécurité : si l'animation ne se charge pas, on replie après ce délai.
const _introLoadTimeout = Duration(seconds: 3);

/// Logo (orange à l'origine) → teinté en blanc dans le header.
const _logoAsset = 'assets/images/groshop_logo1.png';

/// Reflet en haut à droite selon la bannière :
///  • bannière chaude (rouge, rose, jaune, orange) → reflet de sa couleur ;
///  • bannière froide (bleu, vert, gris…) → simple reflet clair, jamais de bleu.
const _warmGlowOpacity = 0.40;
const _lightGlowOpacity = 0.16;

/// Durée / courbe communes : trait sous l'onglet ET glissement du contenu.
const kCategorySwitchDuration = Duration(milliseconds: 300);
const kCategorySwitchCurve = Curves.easeOutCubic;

/// true dès que l'animation d'intro a été jouée (une seule fois par lancement).
final logoIntroDoneProvider = StateProvider<bool>((ref) => false);

/// Catégorie affichée sur l'accueil (null = « Pour vous »).
final homeCategoryProvider = StateProvider<String?>((ref) => null);

// ── Helpers couleur ──────────────────────────────────────────────

Color _lighter(Color c, double amount) {
  final h = HSLColor.fromColor(c);
  return h.withLightness((h.lightness + amount).clamp(0.0, 1.0)).toColor();
}

/// Couleur unie du BAS du header. À réutiliser derrière le haut des
/// bannières (mobile_hero_grid) pour un raccord parfait, sans démarcation.
Color homeHeaderBottomColor() => _lighter(AppColors.primary, 0.04);

/// Couleur du reflet : seulement si la bannière est « chaude », sinon blanc léger.
Color _glowFor(Color? banner) {
  if (banner != null) {
    final h = HSLColor.fromColor(banner);
    final warm = h.hue <= 55 || h.hue >= 320;
    if (warm && h.saturation >= 0.25) {
      return h
          .withSaturation(h.saturation.clamp(0.6, 1.0))
          .withLightness(h.lightness.clamp(0.55, 0.70))
          .toColor()
          .withOpacity(_warmGlowOpacity);
    }
  }
  return Colors.white.withOpacity(_lightGlowOpacity);
}

// ─────────────────────────────────────────────────────────────────
/// Logo GROSHOP en image, teinté en [color] (blanc dans le header).
class BrandWordmark extends StatelessWidget {
  final Color color;
  final double size;
  const BrandWordmark({super.key, required this.color, this.size = 22});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      _logoAsset,
      height: size,
      fit: BoxFit.contain,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      errorBuilder: (_, __, ___) => Text(
        'groshop',
        style: AppTheme.body(size: size * 0.9, weight: FontWeight.w800, color: color),
      ),
    );
  }
}

/// Header partagé (accueil + résultats de recherche).
///
/// • Fond TOUJOURS orange ; seul un léger reflet en haut à droite suit la
///   bannière affichée (couleurs chaudes uniquement).
/// • Au lancement (accueil uniquement) : l'animation du logo occupe l'espace
///   au-dessus de la recherche, puis se replie → la recherche remonte tout en haut.
/// • Sur l'accueil ([isHome] = true) : les onglets changent [homeCategoryProvider].
/// • Ailleurs : toucher un onglet ramène à l'accueil sur cette catégorie.
class HomeHeader extends ConsumerWidget {
  final bool scrolled;
  final List<Category> categories;
  final String? initialQuery;
  final bool isHome;
  final String? activeCategoryId;
  const HomeHeader({
    super.key,
    required this.scrolled,
    required this.categories,
    this.initialQuery,
    this.isHome = false,
    this.activeCategoryId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (categories.isNotEmpty) CatalogPrefetch.start(context, categories);

    final topPad = MediaQuery.paddingOf(context).top;
    final introDone = ref.watch(logoIntroDoneProvider);
    final showIntro = _playLogoIntro && isHome && !introDone && !scrolled;
    final showLogo = isHome && !showIntro && !(_hideLogoOnScroll && scrolled);
    if (_playLogoIntro && kDebugMode && !introDone) {
      debugPrint('LOGO INTRO >>> header : isHome=$isHome scrolled=$scrolled → affichée=$showIntro');
    }
    final bannerColor = ref.watch(heroColorProvider);

    final tabs = <(String?, String)>[
      (null, 'Pour vous'),
      ...categories.map((c) => (c.id.toString(), c.name)),
    ];
    final int active;
    if (isHome) {
      final selected = ref.watch(homeCategoryProvider);
      active = tabs.indexWhere((t) => t.$1 == selected);
    } else {
      active = activeCategoryId == null ? -1 : tabs.indexWhere((t) => t.$1 == activeCategoryId);
    }

    void select(int i) {
      ref.read(homeCategoryProvider.notifier).state = tabs[i].$1;
      if (!isHome) context.go('/');
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: _HeaderBackground(glow: _glowFor(bannerColor), showGlow: !scrolled),
            ),
            Padding(
              padding: EdgeInsets.only(top: topPad),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Animation du logo : seulement au lancement, puis repliée.
                    if (showIntro) const _LogoIntro(),
                    // Logo fixe, aligné à gauche (remplace « Livrer à » + notifications).
                    if (showLogo)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Semantics(
                            label: 'Groshop',
                            child: const BrandWordmark(color: Colors.white, size: _logoHeight),
                          ),
                        ),
                      ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(12, (showIntro || showLogo) ? 6 : 8, 12, 4),
                      child: HomeSearchBar(dark: true, query: initialQuery, showSearchButton: false),
                    ),
                    _CategoryTabs(
                      tabs: tabs,
                      activeIndex: active,
                      onSelect: select,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Animation du logo (Lottie) jouée UNE fois au lancement, au-dessus de la
/// barre de recherche. À la fin : courte pause, fondu + repli → la barre de
/// recherche remonte tout en haut et l'accueil retrouve sa mise en page.
class _LogoIntro extends ConsumerStatefulWidget {
  const _LogoIntro();
  @override
  ConsumerState<_LogoIntro> createState() => _LogoIntroState();
}

class _LogoIntroState extends ConsumerState<_LogoIntro> with TickerProviderStateMixin {
  late final AnimationController _play = AnimationController(vsync: this);
  late final AnimationController _collapse =
      AnimationController(vsync: this, duration: _introCollapse);
  late final CurvedAnimation _fold =
      CurvedAnimation(parent: _collapse, curve: Curves.easeInOutCubic);
  late final StateController<bool> _done; // lu dans initState (ref interdit dans dispose)
  Timer? _timeout;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _done = ref.read(logoIntroDoneProvider.notifier);
    _log('démarrage — chargement de $_introAsset');
    _timeout = Timer(_introLoadTimeout, () {
      _log('⚠️ pas chargée après ${_introLoadTimeout.inSeconds}s → repli');
      _finish();
    });
    _play.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        _log('animation terminée → repli');
        Future.delayed(_introHold, _finish);
      }
    });
    _collapse.addStatusListener((s) {
      if (s == AnimationStatus.completed) _done.state = true;
    });
  }

  /// Logs de diagnostic (visibles seulement en debug, dans la console).
  void _log(String m) {
    if (kDebugMode) debugPrint('LOGO INTRO >>> $m');
  }

  void _finish() {
    if (!mounted || _finishing) return;
    _finishing = true;
    _timeout?.cancel();
    _collapse.forward();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _fold.dispose();
    _play.dispose();
    _collapse.dispose();
    // Retiré avant la fin (ex. défilement) → on ne la rejoue pas.
    if (!_done.state) Future.microtask(() => _done.state = true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget anim = Lottie.asset(
      _introAsset,
      controller: _play,
      height: _introHeight,
      fit: BoxFit.contain,
      onLoaded: (c) {
        _log('chargée ✅ durée = ${c.duration.inMilliseconds} ms');
        _timeout?.cancel();
        _play
          ..duration = c.duration
          ..forward();
      },
      errorBuilder: (_, error, ___) {
        _log('❌ ERREUR de chargement : $error');
        WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
        return const SizedBox.shrink();
      },
    );
    if (_introWhite) {
      anim = ColorFiltered(
        colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
        child: anim,
      );
    }

    final visible = ReverseAnimation(_fold);
    return SizeTransition(
      sizeFactor: visible,
      axisAlignment: -1,
      child: FadeTransition(
        opacity: visible,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: SizedBox(
            height: _introHeight,
            width: double.infinity,
            child: Align(
              alignment: _introAlignment,
              // Transform.scale n'agit que sur le dessin, pas sur la mise en page.
              child: Transform.scale(scale: _introScale, child: anim),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fond orange fixe + reflet discret en haut à droite.
/// Le bas reste uni ([homeHeaderBottomColor]) pour se raccorder aux bannières.
class _HeaderBackground extends StatelessWidget {
  final Color glow;
  final bool showGlow;
  const _HeaderBackground({required this.glow, required this.showGlow});

  @override
  Widget build(BuildContext context) {
    final brand = AppColors.primary;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [brand, homeHeaderBottomColor()],
            ),
          ),
        ),
        AnimatedOpacity(
          opacity: showGlow ? 1 : 0,
          duration: const Duration(milliseconds: 350),
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: glow),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOut,
            builder: (_, c, __) {
              final g = c ?? glow;
              return DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(1.0, -1.0),
                    radius: 1.0,
                    colors: [g, g.withOpacity(0)],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ═══════ Header en superposition ═══════
/// Hauteur actuelle du header superposé, transmise aux contenus pour qu'ils
/// commencent juste en dessous (tout en pouvant défiler DERRIÈRE lui).
class HeaderInset extends InheritedWidget {
  final ValueListenable<double> inset;
  const HeaderInset({super.key, required this.inset, required super.child});

  static ValueListenable<double>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HeaderInset>()?.inset;

  @override
  bool updateShouldNotify(HeaderInset old) => old.inset != inset;
}

/// Espace en haut d'un CustomScrollView = hauteur du header superposé
/// (0 hors de l'accueil).
class HeaderInsetSliver extends StatelessWidget {
  const HeaderInsetSliver({super.key});

  @override
  Widget build(BuildContext context) {
    final inset = HeaderInset.of(context);
    if (inset == null) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverToBoxAdapter(
      child: ValueListenableBuilder<double>(
        valueListenable: inset,
        builder: (_, h, __) => SizedBox(height: h),
      ),
    );
  }
}

/// Rapporte la taille de son enfant après chaque mise en page où elle change.
class MeasureSize extends SingleChildRenderObjectWidget {
  final ValueChanged<Size> onChange;
  const MeasureSize({super.key, required this.onChange, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasureSize(onChange);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasureSize renderObject) {
    renderObject.onChange = onChange;
  }
}

class _RenderMeasureSize extends RenderProxyBox {
  ValueChanged<Size> onChange;
  Size? _old;
  _RenderMeasureSize(this.onChange);

  @override
  void performLayout() {
    super.performLayout();
    final s = size;
    if (s == _old) return;
    _old = s;
    WidgetsBinding.instance.addPostFrameCallback((_) => onChange(s));
  }
}

/// Barre de recherche GROSHOP : texte + recherche par photo + bouton loupe orange.
/// Publique : réutilisée par l'accueil (dans [HomeHeader]) ET l'écran Catégories.
/// [dark] = true sur fond orange (pas de bordure), false sur fond blanc (bordure grise).
class HomeSearchBar extends StatefulWidget {
  final bool dark;
  final String? query;

  /// false = pas de bouton loupe orange à droite ; une loupe grise est
  /// affichée à gauche à la place (header de l'accueil, nouveau design).
  final bool showSearchButton;
  const HomeSearchBar({super.key, this.dark = false, this.query, this.showSearchButton = true});

  @override
  State<HomeSearchBar> createState() => _HomeSearchBarState();
}

class _HomeSearchBarState extends State<HomeSearchBar> {
  final _picker = ImagePicker();

  void _openEntry() => context.push('/recherche', extra: widget.query);

  Future<void> _visualSearch() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir dans la galerie'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre une photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final x = await _picker.pickImage(source: source, imageQuality: 85);
      if (x == null || !mounted) return;
      context.push('/visual-search', extra: x.path);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d’ouvrir l’image.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasQuery = (widget.query ?? '').trim().isNotEmpty;
    final withButton = widget.showSearchButton;
    return Container(
      height: 42,
      padding: EdgeInsets.only(left: withButton ? 16 : 12, right: withButton ? 4 : 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: widget.dark ? null : Border.all(color: const Color(0xFFD1D5DB), width: 1.4),
        boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Row(children: [
        if (!withButton)
          GestureDetector(
            onTap: _openEntry,
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.only(right: 8),
              child: Icon(Icons.search_rounded, size: 21, color: Color(0xFF6B7280)),
            ),
          ),
        Expanded(
          child: GestureDetector(
            onTap: _openEntry,
            behavior: HitTestBehavior.opaque,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                hasQuery ? widget.query!.trim() : 'Rechercher sur Groshop.tn',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(
                  size: 14,
                  color: hasQuery ? const Color(0xFF0F1419) : const Color(0xFF8A939E),
                ),
              ),
            ),
          ),
        ),
        GestureDetector(
          onTap: _visualSearch,
          behavior: HitTestBehavior.opaque,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Icon(Icons.photo_camera_outlined, size: 22, color: Color(0xFF374151)),
          ),
        ),
        if (withButton) ...[
          const SizedBox(width: 2),
          GestureDetector(
            onTap: _openEntry,
            child: Container(
              width: 48,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Icon(Icons.search_rounded, size: 21, color: Colors.white),
            ),
          ),
        ],
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
/// Onglets catégories sur fond orange : texte blanc, actif en gras,
/// petit trait blanc qui glisse sous l'onglet actif.
class _CategoryTabs extends StatefulWidget {
  final List<(String?, String)> tabs;
  final int activeIndex; // -1 = aucun
  final ValueChanged<int> onSelect;
  const _CategoryTabs({
    required this.tabs,
    required this.activeIndex,
    required this.onSelect,
  });

  @override
  State<_CategoryTabs> createState() => _CategoryTabsState();
}

class _CategoryTabsState extends State<_CategoryTabs> {
  static const _tabPad = 10.0;
  static const _listPad = 6.0;
  static const _height = 38.0;

  final _scroll = ScrollController();
  final _stackKey = GlobalKey();
  List<GlobalKey> _keys = const [];
  List<Rect> _rects = const [];
  bool _animate = false;
  bool _measureScheduled = false;

  String _signature(List<(String?, String)> t) => t.map((e) => '${e.$1}:${e.$2}').join('|');

  @override
  void didUpdateWidget(covariant _CategoryTabs old) {
    super.didUpdateWidget(old);
    if (_signature(old.tabs) != _signature(widget.tabs)) {
      _rects = const [];
      _animate = false;
    }
    if (old.activeIndex != widget.activeIndex) {
      _animate = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _centerOn(widget.activeIndex);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final box = _stackKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final rects = <Rect>[];
      for (final k in _keys) {
        final rb = k.currentContext?.findRenderObject() as RenderBox?;
        if (rb == null || !rb.hasSize) return;
        rects.add(rb.localToGlobal(Offset.zero, ancestor: box) & rb.size);
      }
      final first = _rects.isEmpty;
      setState(() => _rects = rects);
      if (first) _centerOn(widget.activeIndex, animate: false);
    });
  }

  void _centerOn(int i, {bool animate = true}) {
    if (!_scroll.hasClients || i < 0 || i >= _rects.length) return;
    final pos = _scroll.position;
    final target =
        (_listPad + _rects[i].center.dx - pos.viewportDimension / 2).clamp(0.0, pos.maxScrollExtent);
    if (animate) {
      _scroll.animateTo(target, duration: kCategorySwitchDuration, curve: kCategorySwitchCurve);
    } else {
      _scroll.jumpTo(target);
    }
  }

  void _tap(int i) {
    if (i == widget.activeIndex) {
      _centerOn(i);
      return;
    }
    HapticFeedback.selectionClick();
    widget.onSelect(i);
  }

  @override
  Widget build(BuildContext context) {
    final tabs = widget.tabs;
    if (_keys.length != tabs.length) {
      _keys = List.generate(tabs.length, (_) => GlobalKey());
      _rects = const [];
    }
    if (_rects.length != tabs.length) _scheduleMeasure();

    final active = widget.activeIndex;
    final showBar = active >= 0 && active < _rects.length;

    return SizedBox(
      height: _height,
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: _listPad),
        child: Stack(
          key: _stackKey,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < tabs.length; i++)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _tap(i),
                    child: Container(
                      key: _keys[i],
                      height: _height,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: _tabPad),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Opacity(
                            opacity: 0,
                            child: Text(tabs[i].$2,
                                maxLines: 1,
                                style: AppTheme.body(size: 14.5, weight: FontWeight.w800, color: Colors.white)),
                          ),
                          AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                            style: AppTheme.body(
                              size: 14.5,
                              weight: i == active ? FontWeight.w800 : FontWeight.w500,
                              color: i == active ? Colors.white : Colors.white.withOpacity(0.82),
                            ),
                            child: Text(tabs[i].$2, maxLines: 1),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (showBar)
              AnimatedPositioned(
                duration: _animate ? kCategorySwitchDuration : Duration.zero,
                curve: kCategorySwitchCurve,
                left: _rects[active].left + _tabPad,
                width: (_rects[active].width - _tabPad * 2).clamp(12.0, double.infinity),
                bottom: 4,
                height: 3,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.all(Radius.circular(2)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}