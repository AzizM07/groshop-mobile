"""Accélère l'app : images décodées à la bonne taille, défilement préchargé, démarrage en parallèle.
À lancer UNE fois depuis la racine du projet mobile : python patch_perf.py
Chaque étape vérifie qu'elle trouve bien le code visé ; sinon elle est ignorée (rien n'est cassé)."""
import re
from pathlib import Path

root = Path('.')


def edit(rel, label, pattern, repl, marker, flags=re.M):
    p = root / rel
    if not p.exists():
        print(f'  ! {rel} introuvable : {label} ignoré')
        return
    t = p.read_text(encoding='utf-8')
    if marker in t:
        print(f'  = {label} (déjà fait)')
        return
    new, n = re.subn(pattern, repl, t, count=1, flags=flags)
    if n == 0:
        print(f'  ! {label} : code visé introuvable, ignoré (rien modifié)')
        return
    p.write_text(new, encoding='utf-8', newline='\n')
    print(f'  + {label}')


# 1) Images des cartes produit : décodées à la largeur réelle de l'écran (au lieu de 1200 px pleine taille)
edit('lib/widgets/product_card.dart', 'images de cartes : taille de décodage + fondu court',
     r'^(\s*)imageUrl: p\.primaryImage!,\n',
     r'''\g<0>\1memCacheWidth: w.isFinite ? (w * MediaQuery.devicePixelRatioOf(ctx)).round().clamp(200, 900).toInt() : null,
\1fadeInDuration: const Duration(milliseconds: 120),
\1fadeOutDuration: const Duration(milliseconds: 80),
''', 'memCacheWidth: w.isFinite')

# 2) Fil « Pour vous » : prépare les cartes un peu avant qu'elles arrivent à l'écran
edit('lib/features/home/home_screen.dart', 'fil d\'accueil : préchargement du défilement',
     r'^(\s*)controller: _scroll,\n(\s*)physics: const AlwaysScrollableScrollPhysics\(\),\n',
     r'\g<0>\2cacheExtent: 1200,\n', 'cacheExtent: 1200')

# 3) Démarrage : cache d'images plus grand + initialisations en parallèle
edit('lib/main.dart', 'cache d\'images plus grand',
     r'^(\s*)WidgetsFlutterBinding\.ensureInitialized\(\);\n',
     r'''\g<0>\1// Cache d'images plus grand : les photos déjà vues se réaffichent sans retélécharger.
\1PaintingBinding.instance.imageCache.maximumSizeBytes = 200 * 1024 * 1024;
\1PaintingBinding.instance.imageCache.maximumSize = 1500;
''', 'maximumSizeBytes')

edit('lib/main.dart', 'initialisations en parallèle',
     r'^(\s*)final dio = await buildDio\(store\);\n\s*final prefs = await SharedPreferences\.getInstance\(\);\n\s*await I18n\.init\(prefs\);[^\n]*\n\s*await AppUpdate\.init\(\);[^\n]*\n',
     r'''\1final dioF = buildDio(store);
\1final prefsF = SharedPreferences.getInstance();
\1final updateF = AppUpdate.init(); // n° de build installé : démarre tout de suite, en parallèle
\1final dio = await dioF;
\1final prefs = await prefsF;
\1await I18n.init(prefs); // langue choisie (fr / en / ar) + dictionnaires
\1await updateF;
''', 'final dioF = buildDio(store);')
print('Terminé.')
