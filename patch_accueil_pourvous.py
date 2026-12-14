"""GROSHOP mobile v89 : toucher « Accueil » ramène sur l'onglet « Pour vous ».
Depuis la racine du projet : python patch_accueil_pourvous.py"""
from pathlib import Path

p = Path('lib/features/shell/buyer_shell.dart')
s = p.read_text(encoding='utf-8')
OLD = "        onTap: () => shell.goBranch(index, initialLocation: index == shell.currentIndex),\n"
NEW = ("        onTap: () {\n"
       "          // « Accueil » : toujours l'onglet « Pour vous » (même si on avait ouvert une catégorie).\n"
       "          if (index == 0) ref.read(homeCategoryProvider.notifier).state = null;\n"
       "          shell.goBranch(index, initialLocation: index == shell.currentIndex);\n"
       "        },\n")
if "if (index == 0) ref.read(homeCategoryProvider.notifier).state = null;" in s:
    print('déjà appliqué')
elif OLD not in s:
    raise SystemExit("ERREUR : ligne d'ancrage introuvable dans buyer_shell.dart (rien modifié)")
else:
    p.write_text(s.replace(OLD, NEW, 1), encoding='utf-8')
    print('OK : buyer_shell.dart modifié')
