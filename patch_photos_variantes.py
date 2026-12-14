"""Mobile v95 : les photos des variantes font partie de la galerie du haut.
Choisir une variante avec photo fait défiler la galerie jusqu'à sa photo et remonte la page.
Depuis la racine du projet mobile (groshop_mobile) : python patch_photos_variantes.py"""
from pathlib import Path

P = Path('lib/features/product/product_screen.dart')
s = P.read_text(encoding='utf-8')
if '_showVariantPhoto' in s:
    print('déjà fait'); raise SystemExit

def rep(old, new, count=1):
    global s
    n = s.count(old)
    if n != count:
        raise SystemExit(f'ERREUR ancrage introuvable ({n} trouvé, {count} attendu) :\n{old}')
    s = s.replace(old, new)

rep("  int get _galleryCount => (_hasVideo ? 1 : 0) + (_p?.images.length ?? 0);\n",
"""  /// Photos du produit + photos des variantes (sans doublon), dans cet ordre.
  List<String> get _imgs {
    final out = <String>[...(_p?.images ?? const <String>[])];
    for (final g in (_p?.choiceGroups ?? const <ChoiceGroup>[])) {
      for (final v in g.variants) {
        final u = v.imageUrl;
        if (u != null && u.startsWith('http') && !out.contains(u)) out.add(u);
      }
    }
    return out;
  }

  int get _galleryCount => (_hasVideo ? 1 : 0) + _imgs.length;

  /// Variante choisie : la galerie du haut défile jusqu'à sa photo et la page remonte.
  void _showVariantPhoto(String url) {
    final i = _imgs.indexOf(url);
    if (i < 0) return;
    final slide = i + (_hasVideo ? 1 : 0);
    _imgIndex = slide;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_page.hasClients) {
        _page.animateToPage(slide, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
      }
      if (_scroll.hasClients && _scroll.offset > 0) {
        _scroll.animateTo(0, duration: const Duration(milliseconds: 320), curve: Curves.easeOut);
      }
    });
  }
""")
rep("return _img(p.images[i - offset]);", "return _img(_imgs[i - offset]);")
rep(": _img(p.images[i - offset]),", ": _img(_imgs[i - offset]),")
# fenêtre d'achat (v91) + liste de variantes de la page : même comportement
n = s.count("if (v.imageUrl != null) _imgOverride = v.imageUrl;")
if n < 1:
    raise SystemExit('ERREUR ancrage introuvable : sélection de variante')
s = s.replace("if (v.imageUrl != null) _imgOverride = v.imageUrl;", "if (v.imageUrl != null) _showVariantPhoto(v.imageUrl!);")
P.write_text(s, encoding='utf-8')
print(f'OK ({n} sélection(s) de variante mise(s) à jour)')
