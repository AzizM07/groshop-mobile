# patch_transition_app_v116.py — app : transition de page opaque (slide) partout -> plus de login « fantôme » transparent sur l'accueil au retour (PAGE_TRANSITION_V116)
import io, os, sys
root = os.getcwd()
rel = 'lib/core/theme.dart'
p = os.path.join(root, rel)
if not os.path.exists(p): print('ERREUR fichier introuvable :', rel); sys.exit(1)
with io.open(p, 'r', encoding='utf-8', newline='') as f: s = f.read()
n = '\r\n' if '\r\n' in s else '\n'
t = s.replace('\r\n', '\n')
if 'PAGE_TRANSITION_V116' in t: print('deja applique'); sys.exit(0)
old = "    return base.copyWith(\n      scaffoldBackgroundColor: AppColors.white,\n"
if t.count(old) != 1: print('ERREUR ancrage introuvable :', rel); sys.exit(1)
new = ("    return base.copyWith(\n"
       "      // PAGE_TRANSITION_V116 : glissement opaque (pas de fondu/zoom) -> aucune page « fantôme » transparente pendant le retour\n"
       "      pageTransitionsTheme: const PageTransitionsTheme(builders: {\n"
       "        TargetPlatform.android: CupertinoPageTransitionsBuilder(),\n"
       "        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),\n"
       "      }),\n"
       "      scaffoldBackgroundColor: AppColors.white,\n")
t = t.replace(old, new)
with io.open(p, 'w', encoding='utf-8', newline='') as f: f.write(t.replace('\n', n))
print('OK', rel); print('Termine.')
