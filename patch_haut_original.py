"""GROSHOP mobile v97 : fiche produit -> la barre du haut (au repos, photo en haut) redevient comme avant
(retour · loupe ronde · partager). La nouvelle barre de recherche (bordure dégradée + appareil photo + panier)
n'apparaît QUE quand on fait défiler la page. Depuis la racine du projet : python patch_haut_original.py"""
from pathlib import Path

p = Path('lib/features/product/product_screen.dart')
s = p.read_text(encoding='utf-8')
if '_cartGlass' not in s:
    print('déjà fait'); raise SystemExit

def need(x):
    if s.count(x) != 1:
        raise SystemExit(f'ERREUR ancrage introuvable ({s.count(x)} trouvé), rien modifié :\n' + x[:90])

# 1) barre flottante du haut : version d'origine
B_NEW = """                const SizedBox(width: 8),
                Expanded(child: _searchPill(context)),
                const SizedBox(width: 8),
                _cartGlass(context),
"""
need(B_NEW)
s = s.replace(B_NEW, """                const Spacer(),
                _glassCircle(Icons.search_rounded, 21, () => context.push('/recherche')),
                const SizedBox(width: 8),
                _glassCircle(Icons.share_outlined, 20, _share),
""", 1)

# 2) bouton partager : retiré de la ligne du bas (il est de nouveau en haut)
C_NEW = """                const SizedBox(width: 10),
                _glassCircle(Icons.share_outlined, 20, _share),
                const SizedBox(width: 8),
                _glassCircle(
                  _wishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,"""
need(C_NEW)
s = s.replace(C_NEW, """                const SizedBox(width: 10),
                _glassCircle(
                  _wishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,""", 1)

# 3) le panier rond sur la photo n'est plus utilisé
A = "  /// Panier sur la photo (version ronde blanche).\n"
Z = "  /// Recherche par image : galerie ou appareil photo, puis /visual-search.\n"
need(A); need(Z)
i, j = s.index(A), s.index(Z)
if i > j:
    raise SystemExit('ERREUR : ordre inattendu, rien modifié')
s = s[:i] + s[j:]
p.write_text(s, encoding='utf-8')
print('OK : barre du haut redevenue comme avant ; la barre dégradée reste au défilement')
