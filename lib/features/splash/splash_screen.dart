import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/push_service.dart';
import '../../core/theme.dart';
import '../../state/auth_provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../data/api/products_api.dart';
import 'dart:convert';
import '../../core/image_warmup.dart';
import '../../data/storage/shared_preferences_provider.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});
  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _fadeOut = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    await Future.wait([
      Future.delayed(const Duration(milliseconds: 500)),
      _waitAuthReady(),
      _preloadHome(),
    ]);
    if (!mounted) return;
    setState(() => _fadeOut = true);
    await Future.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    final auth = ref.read(authProvider).valueOrNull;
    final dest = (auth?.isSupplier ?? false) ? '/supplier' : '/';
    context.go(dest);
    PushService.instance.openPendingLink(); // notification qui a lancé l'app → ouvre la bonne page
  }

  /// Charge l'accueil pendant le splash (catégories, produits, tendances) et met en cache les images
  /// du premier écran : à l'ouverture, tout est déjà là. Jamais bloquant : 3 s maximum, erreurs ignorées.
  Future<void> _preloadHome() async {
    try {
      await _preloadHomeInner().timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<void> _preloadHomeInner() async {
    // Bannière d'accueil (connue du lancement précédent) : téléchargée dès maintenant, prête à l'ouverture.
    try {
      final raw = ref.read(sharedPreferencesProvider).getString('mobile_hero_slides');
      if (raw != null) {
        final l = jsonDecode(raw);
        if (l is List) warmImages(l.take(3).map((e) => e is Map ? e['url'] as String? : null));
      }
    } catch (_) {}
    final catsF = ref.read(categoriesProvider.future);
    final recsF = ref.read(recommendedProvider.future);
    recsF.ignore();
    unawaited(ref.read(trendingProvider.future).then((_) {}, onError: (_) {}));
    final cats = await catsF;
    if (!mounted) return;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final jobs = <Future<void>>[];
    for (final c in cats.take(12)) {
      final u = c.imageUrl;
      if (u == null || u.isEmpty) continue;
      // même taille que les pastilles de l'accueil (52 px) → même entrée de cache
      jobs.add(precacheImage(
        ResizeImage.resizeIfNeeded((52 * dpr).round(), null, CachedNetworkImageProvider(u)),
        context,
      ).catchError((_) {}));
    }
    try {
      final recs = await recsF;
      if (mounted) {
        for (final p in recs.take(4)) {
          final u = p.primaryImage;
          if (u != null && u.isNotEmpty) {
            jobs.add(precacheImage(CachedNetworkImageProvider(u), context).catchError((_) {}));
          }
        }
      }
    } catch (_) {}
    await Future.wait(jobs);
  }

  Future<void> _waitAuthReady() async {
    if (!ref.read(authProvider).isLoading) return;
    final c = Completer<void>();
    final sub = ref.listenManual(authProvider, (_, next) {
      if (!next.isLoading && !c.isCompleted) c.complete();
    });
    await c.future;
    sub.close();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: AnimatedOpacity(
          opacity: _fadeOut ? 0 : 1,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.92, end: 1),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
            builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28), // ⬅️ cadre arrondi
              child: Image.asset(
                'assets/images/logo.png',
                width: 130,
                height: 130,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Text(
                  'GROSHOP',
                  style: AppTheme.display(size: 34, color: AppColors.primary),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}