"""Mobile v96 : bandeau « Bienvenue dans Groshop » (page Catégories) aux couleurs de l'accueil
(dégradé orange → rose → violet du bandeau de lancement). Depuis la racine mobile : python patch_bandeau_categories.py"""
from pathlib import Path
P = Path('lib/features/categories/categories_screen.dart')
s = P.read_text(encoding='utf-8')
if 'FFD946EF' in s:
    print('déjà fait'); raise SystemExit
old = """      width: double.infinity,
      color: _orange,
      // Hauteur de la bande"""
new = """      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFFF9A3C), Color(0xFFFF6B5E), Color(0xFFFF5E7E), Color(0xFFD946EF)],
          stops: [0.0, 0.38, 0.62, 1.0],
        ),
      ),
      // Hauteur de la bande"""
if s.count(old) != 1:
    raise SystemExit(f'ERREUR ancrage introuvable ({s.count(old)} trouvé)')
P.write_text(s.replace(old, new), encoding='utf-8'); print('OK')
