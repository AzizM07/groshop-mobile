"""Mobile v99 : plus AUCUNE icône de secours pour les catégories + l'accueil se charge pendant le splash.
 - home_category_row.dart : suppression de _iconFor ; pendant le chargement -> simple pastille de couleur ;
   sans image / erreur -> première lettre du nom (jamais une icône). « Tout voir » garde son icône (c'est une action).
 - splash_screen.dart : charge catégories + produits + tendances et met en cache les images du 1er écran
   (3 s maximum, jamais bloquant, toute erreur ignorée).
Depuis la racine du projet mobile : python patch_sans_icones.py"""
from pathlib import Path

def load(path):
    p = Path(path)
    if not p.exists():
        raise SystemExit(f'ERREUR fichier introuvable : {path} (rien modifié)')
    return p, p.read_text(encoding='utf-8')

# ───────── 1. Pastilles de catégories de l'accueil ─────────
p1, s1 = load('lib/features/home/widgets/home_category_row.dart')
# ───────── 2. Splash ─────────
p2, s2 = load('lib/features/splash/splash_screen.dart')

done1 = 'fallback = icon != null' in s1
done2 = '_preloadHome' in s2

if not done1:
    a = s1.find("/// Icône devinée à partir du nom de la catégorie (si pas d'image).")
    endmark = "  return Icons.category_outlined;\n}\n"
    b = s1.find(endmark)
    if a < 0 or b < 0 or b < a:
        raise SystemExit('ERREUR ancrage _iconFor introuvable (rien modifié)')
    s1_new = s1[:a] + s1[b + len(endmark):]
    pairs1 = [
        ("              icon: _iconFor(shown[i].name),\n", ""),
        ("  final IconData icon;\n", "  final IconData? icon; // seulement « Tout voir » (une action, jamais un remplacement d'image)\n"),
        ("    required this.icon,\n", "    this.icon,\n"),
        ("    final fallback = Icon(icon, size: 24, color: fg);\n",
         "    // Jamais d'icône à la place d'une image : la 1re lettre du nom (ou rien pendant le chargement).\n"
         "    final fallback = icon != null\n"
         "        ? Icon(icon, size: 24, color: fg)\n"
         "        : Text(\n"
         "            label.isNotEmpty ? String.fromCharCode(label.runes.first).toUpperCase() : '?',\n"
         "            style: AppTheme.body(size: 20, weight: FontWeight.w600, color: fg),\n"
         "          );\n"),
        ("                        placeholder: (_, __) => fallback,\n",
         "                        placeholder: (_, __) => const SizedBox.shrink(),\n"),
    ]
    for old, new in pairs1:
        if s1_new.count(old) != 1:
            raise SystemExit(f'ERREUR ancrage introuvable ({s1_new.count(old)}) dans home_category_row.dart : {old[:70]} (rien modifié)')
    for old, new in pairs1:
        s1_new = s1_new.replace(old, new, 1)
else:
    s1_new = s1

if not done2:
    pairs2 = [
        ("import '../../state/auth_provider.dart';\n",
         "import '../../state/auth_provider.dart';\n"
         "import 'package:cached_network_image/cached_network_image.dart';\n"
         "import '../../data/api/products_api.dart';\n"),
        ("      Future.delayed(const Duration(milliseconds: 800)),\n      _waitAuthReady(),\n",
         "      Future.delayed(const Duration(milliseconds: 800)),\n      _waitAuthReady(),\n      _preloadHome(),\n"),
        ("  Future<void> _waitAuthReady() async {\n",
         "  /// Charge l'accueil pendant le splash (catégories, produits, tendances) et met en cache les images\n"
         "  /// du premier écran : à l'ouverture, tout est déjà là. Jamais bloquant : 3 s maximum, erreurs ignorées.\n"
         "  Future<void> _preloadHome() async {\n"
         "    try {\n"
         "      await _preloadHomeInner().timeout(const Duration(seconds: 3));\n"
         "    } catch (_) {}\n"
         "  }\n\n"
         "  Future<void> _preloadHomeInner() async {\n"
         "    final catsF = ref.read(categoriesProvider.future);\n"
         "    final recsF = ref.read(recommendedProvider.future);\n"
         "    recsF.ignore();\n"
         "    unawaited(ref.read(trendingProvider.future).then((_) {}, onError: (_) {}));\n"
         "    final cats = await catsF;\n"
         "    if (!mounted) return;\n"
         "    final dpr = MediaQuery.devicePixelRatioOf(context);\n"
         "    final jobs = <Future<void>>[];\n"
         "    for (final c in cats.take(12)) {\n"
         "      final u = c.imageUrl;\n"
         "      if (u == null || u.isEmpty) continue;\n"
         "      // même taille que les pastilles de l'accueil (52 px) → même entrée de cache\n"
         "      jobs.add(precacheImage(\n"
         "        ResizeImage.resizeIfNeeded((52 * dpr).round(), null, CachedNetworkImageProvider(u)),\n"
         "        context,\n"
         "      ).catchError((_) {}));\n"
         "    }\n"
         "    try {\n"
         "      final recs = await recsF;\n"
         "      if (mounted) {\n"
         "        for (final p in recs.take(4)) {\n"
         "          final u = p.primaryImage;\n"
         "          if (u != null && u.isNotEmpty) {\n"
         "            jobs.add(precacheImage(CachedNetworkImageProvider(u), context).catchError((_) {}));\n"
         "          }\n"
         "        }\n"
         "      }\n"
         "    } catch (_) {}\n"
         "    await Future.wait(jobs);\n"
         "  }\n\n"
         "  Future<void> _waitAuthReady() async {\n"),
    ]
    s2_new = s2
    for old, new in pairs2:
        if s2_new.count(old) != 1:
            raise SystemExit(f'ERREUR ancrage introuvable ({s2_new.count(old)}) dans splash_screen.dart : {old[:70]} (rien modifié)')
    for old, new in pairs2:
        s2_new = s2_new.replace(old, new, 1)
else:
    s2_new = s2

if done1 and done2:
    print('déjà fait')
else:
    p1.write_text(s1_new, encoding='utf-8'); p2.write_text(s2_new, encoding='utf-8')
    print('OK', p1, p2)
