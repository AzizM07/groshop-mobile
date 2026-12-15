# patch_trend_cards_app_v114.py — app : « Best Sellers » de l'accueil avec la vraie carte produit (étoiles, note, avis, fournisseur...)
# (TREND_CARDS_APP_V114) — l'écran Tendances (grille) utilise déjà cette carte.
import io, os, sys
root = os.getcwd()
rel = 'lib/features/home/widgets/best_sellers.dart'
p = os.path.join(root, rel)
if not os.path.exists(p): print('ERREUR fichier introuvable :', rel); sys.exit(1)
with io.open(p, 'r', encoding='utf-8', newline='') as f: s = f.read()
n = '\r\n' if '\r\n' in s else '\n'
t = s.replace('\r\n', '\n')
if 'TREND_CARDS_APP_V114' in t: print('deja applique'); sys.exit(0)
def rep(old, new):
    global t
    if t.count(old) != 1: print('ERREUR ancrage introuvable :', old[:70]); sys.exit(1)
    t = t.replace(old, new)
rep("import '../../../data/models/product.dart';\n",
    "import '../../../data/models/product.dart';\nimport '../../../widgets/product_card.dart'; // TREND_CARDS_APP_V114\n")
rep("const _cardsPerScreen = 3.3;", "const _cardsPerScreen = 2.3;")
rep(".clamp(100.0, 220.0).toDouble();", ".clamp(160.0, 220.0).toDouble(); // >= 160 : la ligne d'étoiles de la carte ne déborde jamais")
rep("                  BestSellerCard(product: list[i], width: cardW),\n",
    "                  SizedBox(width: cardW, child: ProductCard(product: list[i])),\n")
with io.open(p, 'w', encoding='utf-8', newline='') as f: f.write(t.replace('\n', n))
print('OK', rel); print('Termine.')
