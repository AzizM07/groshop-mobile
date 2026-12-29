import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/app_links.dart';
import '../../../data/api/api_client.dart';
import '../../../data/storage/shared_preferences_provider.dart';

const _heroSlidesCacheKey = 'mobile_hero_slides';

// ═══════════════ Réglages rapides ═══════════════

/// Marge à gauche / droite de la bannière (0 = pleine largeur, bord à bord).
const _sideMargin = 0.0;

/// Espace entre les onglets du header et le haut de la bannière.
const _topGap = 0.0;

/// Arrondi des coins de la bannière.
const _radius = 0.0;

/// Proportion largeur / hauteur des images de bannière.
/// Mets la proportion réelle de tes visuels (ex. 1200×560 → 2.14) pour
/// qu'ils ne soient pas recadrés.
const _aspect = 2.14;

/// Chemin relatif — dioProvider porte déjà la base URL, qui inclut déjà `/api`
/// (base = https://api.groshop.tn/api). Donc PAS de `/api` ici, sinon on tape
/// `/api/api/banners/active/` → 404 Django → HTML → jsonDecode échoue.
const _bannersPath = '/banners/active/';

class HeroSlide {
  final String url;
  final String link;
  final String title;
  const HeroSlide({required this.url, required this.link, required this.title});

  factory HeroSlide.fromJson(Map<String, dynamic> j) => HeroSlide(
        url: j['url'] as String? ?? '',
        link: j['link'] as String? ?? '',
        title: j['title'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {'url': url, 'link': link, 'title': title};
}

List<HeroSlide> _decodeSlides(String? raw) {
  if (raw == null) return const [];
  try {
    final parsed = jsonDecode(raw);
    if (parsed is! List) return const [];
    return parsed
        .whereType<Map<String, dynamic>>()
        .map(HeroSlide.fromJson)
        .toList();
  } catch (_) {
    return const [];
  }
}

// Ordre d'affichage des slides selon la zone. Toutes les zones sont incluses ;
// ce map ne fait que fixer l'ordre (aligné sur ZONE_ORDER dans MobileHome.jsx).
// Une zone inconnue tombe en dernier (99).
const _zoneOrder = {
  'hero_bg': 0,
  'bottom_slider': 1,
  'hero_slider': 2,
  'side_card': 3,
};

List<HeroSlide> _parseBanners(dynamic data) {
  // res.data peut arriver en String (JSON non décodé par dio) au lieu d'une
  // List/Map — on décode ici si nécessaire.
  dynamic decoded = data;
  if (decoded is String) {
    try {
      decoded = jsonDecode(decoded);
    } catch (_) {
      return const [];
    }
  }

  final list = (decoded is List)
      ? decoded
      : (decoded is Map ? (decoded['results'] as List? ?? const []) : const []);

  // Toutes les bannières actives, ordonnées par zone puis par position.
  final banners = list
      .whereType<Map>()
      .where((b) => b['is_active'] == true)
      .toList()
    ..sort((a, b) {
      final za = _zoneOrder[a['zone']] ?? 99;
      final zb = _zoneOrder[b['zone']] ?? 99;
      if (za != zb) return za.compareTo(zb);
      final pa = (a['position'] as num?) ?? 0;
      final pb = (b['position'] as num?) ?? 0;
      return pa.compareTo(pb);
    });

  // Chaque bannière peut porter plusieurs images (galerie) : on aplatit tout
  // en une liste de slides. Fallback sur image_url si `images` est vide.
  final out = <HeroSlide>[];
  for (final b in banners) {
    final rawImages = b['images'];
    final imgs = <String>[
      if (rawImages is List && rawImages.isNotEmpty)
        ...rawImages.whereType<String>()
      else if (b['image_url'] is String)
        b['image_url'] as String,
    ].where((u) => u.isNotEmpty).toList();

    for (final url in imgs) {
      out.add(HeroSlide(
        url: url,
        link: b['link'] as String? ?? '',
        title: b['title'] as String? ?? '',
      ));
    }
  }
  return out;
}

class MobileHeroGrid extends ConsumerStatefulWidget {
  const MobileHeroGrid({super.key});
  @override
  ConsumerState<MobileHeroGrid> createState() => _MobileHeroGridState();
}

class _MobileHeroGridState extends ConsumerState<MobileHeroGrid> {
  static const _autoScrollInterval = Duration(milliseconds: 4500);

  late List<HeroSlide> _slides;
  late final PageController _controller;
  int _i = 0;
  bool _paused = false;
  bool _waiting = true; // toute première ouverture : la place de la bannière est gardée
  Timer? _timer;

  @override
  void initState() {
    super.initState();

    // Peinture instantanée depuis le cache (0 flash au remontage).
    final prefs = ref.read(sharedPreferencesProvider);
    _slides = _decodeSlides(prefs.getString(_heroSlidesCacheKey));

    _controller = PageController(initialPage: 0);

    _startAutoScroll();
    _refreshInBackground();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  // Rafraîchit en arrière-plan et met le cache à jour.
  Future<void> _refreshInBackground() async {
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get(_bannersPath);
      if (!mounted) return;
      // Serveur occupé : on garde les bannières déjà connues.
      if ((res.statusCode ?? 500) >= 300) {
        setState(() => _waiting = false);
        return;
      }

      final slides = _parseBanners(res.data);

      // Mêmes bannières qu'au dernier lancement : rien à redessiner.
      final raw = jsonEncode(slides.map((s) => s.toJson()).toList());
      if (raw == jsonEncode(_slides.map((s) => s.toJson()).toList())) {
        if (_waiting) setState(() => _waiting = false);
        return;
      }

      setState(() {
        _slides = slides;
        _waiting = false;
        _i = 0;
      });

      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setString(_heroSlidesCacheKey, raw);

      if (_controller.hasClients) {
        _controller.jumpToPage(0);
      }
      _startAutoScroll();
    } catch (_) {
      if (mounted && _waiting) setState(() => _waiting = false);
    }
  }

  void _startAutoScroll() {
    _timer?.cancel();
    if (_slides.length <= 1) return;
    _timer = Timer.periodic(_autoScrollInterval, (_) {
      if (_paused || !mounted || !_controller.hasClients || _slides.length <= 1) return;
      // Page en train de défiler, ou bannière déjà passée au-dessus : on ne bouge rien.
      final page = Scrollable.maybeOf(context)?.position;
      if (page != null && (page.isScrollingNotifier.value || page.pixels > 260)) return;
      final next = (_i + 1) % _slides.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  void _goToSlide(int idx) {
    _controller.animateToPage(
      idx,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  void _openLink(String link) => openLink(context, link);

  @override
  Widget build(BuildContext context) {
    if (_slides.isEmpty) {
      if (!_waiting) return const SizedBox.shrink();
      return LayoutBuilder(
        builder: (_, c) => Container(
          height: (c.maxWidth - _sideMargin * 2) / _aspect,
          margin: const EdgeInsets.fromLTRB(_sideMargin, _topGap, _sideMargin, 0),
          decoration: BoxDecoration(color: const Color(0xFFF4F5F7), borderRadius: BorderRadius.circular(_radius)),
        ),
      );
    }

    // AspectRatio : taille fixe, donc les points et les photos de la bannière ne font plus recalculer la page.
    return AspectRatio(aspectRatio: _aspect, child: LayoutBuilder(builder: (context, c) {
      final cardW = c.maxWidth - _sideMargin * 2;
      final cardH = cardW / _aspect;
      final dpr = MediaQuery.devicePixelRatioOf(context);

      return SizedBox(
        height: _topGap + cardH,
        child: Stack(
          children: [
            // Fond blanc uni (le header est blanc : aucun raccord à gérer).
            const Positioned.fill(child: ColoredBox(color: Colors.white)),

            // Bannière : marges latérales + coins arrondis + ombre douce.
            Positioned(
              top: _topGap,
              left: _sideMargin,
              right: _sideMargin,
              height: cardH,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_radius),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(_radius),
                  child: Stack(
                    children: [
                      Listener(
                        onPointerDown: (_) => _paused = true,
                        onPointerUp: (_) => _paused = false,
                        onPointerCancel: (_) => _paused = false,
                        child: PageView.builder(
                          controller: _controller,
                          itemCount: _slides.length,
                          onPageChanged: (idx) {
                            setState(() => _i = idx);
                          },
                          itemBuilder: (_, k) {
                            final s = _slides[k];
                            return GestureDetector(
                              onTap: s.link.isNotEmpty
                                  ? () => _openLink(s.link)
                                  : null,
                              child: CachedNetworkImage(cacheManager: AppImageCache.instance, 
                                imageUrl: s.url,
                                width: cardW,
                                height: cardH,
                                fit: BoxFit.cover,
                                memCacheHeight: (cardH * dpr).round(),
                                fadeInDuration:
                                    const Duration(milliseconds: 200),
                                placeholder: (_, __) => const ColoredBox(
                                    color: Color(0xFFF1F3F5)),
                                errorWidget: (_, __, ___) => const ColoredBox(
                                    color: Color(0xFFF1F3F5)),
                              ),
                            );
                          },
                        ),
                      ),
                      // Points GRIS dans le bas de la bannière
                      if (_slides.length > 1)
                        Positioned(
                          bottom: 8,
                          left: 0,
                          right: 0,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(_slides.length, (k) {
                              final active = k == _i;
                              return GestureDetector(
                                onTap: () => _goToSlide(k),
                                behavior: HitTestBehavior.opaque,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 250),
                                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                                  width: active ? 16 : 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: active ? const Color(0xFF6B7280) : const Color(0xB3D1D5DB),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }));
  }
}