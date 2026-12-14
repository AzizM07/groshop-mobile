"""GROSHOP mobile v93 : photos instantanées, plus jamais d'icônes de remplissage.
 - préchargement des photos dès que les listes produits arrivent (disque + mémoire)
 - préchargement des photos d'une fiche au contact du doigt
 - variante avec image vide => pastille texte (c'était la cause des icônes « image »)
 - plus d'icône en cas d'erreur / absence de photo : simple fond neutre
Depuis la racine du projet : python patch_images_instantanees.py"""
from pathlib import Path

def edit(path, pairs):
    p = Path(path); s = p.read_text(encoding='utf-8')
    for old, new, tag in pairs:
        if tag in s:
            continue
        if s.count(old) != 1:
            raise SystemExit(f'ERREUR ancrage introuvable dans {path} :\n{old[:90]}')
        s = s.replace(old, new, 1)
    p.write_text(s, encoding='utf-8'); print('OK', path)

# 0) service de préchargement
Path('lib/core/image_warmup.dart').write_text('''import 'dart:collection';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Télécharge à l'avance les photos (cache disque de CachedNetworkImage) pour
/// qu'elles s'affichent tout de suite, sans passer par un état « vide ».
final _seen = HashSet<String>();
final _queue = Queue<String>();
int _active = 0;

void warmImages(Iterable<String?> urls, {int max = 36}) {
  var n = 0;
  for (final u in urls) {
    if (u == null || !u.startsWith('http')) continue;
    if (n++ >= max) break;
    if (_seen.add(u)) _queue.add(u);
  }
  _pump();
}

void _pump() {
  while (_active < 6 && _queue.isNotEmpty) {
    final u = _queue.removeFirst();
    _active++;
    DefaultCacheManager()
        .getSingleFile(u)
        .then<void>((_) {}, onError: (_) {})
        .whenComplete(() {
      _active--;
      _pump();
    });
  }
}
''', encoding='utf-8')
print('OK lib/core/image_warmup.dart')

# 1) API produits : préchargement des listes + fiches
edit('lib/data/api/products_api.dart', [
 ("import '../models/category.dart';\n",
  "import '../models/category.dart';\nimport '../../core/image_warmup.dart';\n", "core/image_warmup.dart"),
 ("    return list.whereType<Map>().map((e) => Product.fromJson(e.cast<String, dynamic>())).toList();\n",
  "    final out = list.whereType<Map>().map((e) => Product.fromJson(e.cast<String, dynamic>())).toList();\n"
  "    warmImages(out.map((p) => p.primaryImage)); // photos prêtes avant l'affichage des cartes\n"
  "    return out;\n", "warmImages(out.map"),
 ("    detail(id).then((_) {}, onError: (_) {});\n",
  "    detail(id).then((d) => warmImages(d.images.take(6)), onError: (_) {});\n", "warmImages(d.images"),
])

# 2) variante sans image : texte, pas de case vide avec icône
edit('lib/data/models/product_detail.dart', [
 ("imageUrl: j['image_url']);",
  "imageUrl: ('${j['image_url'] ?? ''}'.trim().startsWith('http')) ? '${j['image_url']}'.trim() : null);",
  "startsWith('http')) ? "),
])

# 3) pas d'icône de secours sur la fiche produit
edit('lib/features/product/product_screen.dart', [
 ("""        errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF4F4F2),
            child: Icon(Icons.image_outlined, color: _faint)),""",
  """        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF4F4F2)),""", "fadeInDuration: Duration.zero,\n        fadeOutDuration"),
])

# 4) carte produit : fond neutre, pas d'icône, pas de fondu
edit('lib/widgets/product_card.dart', [
 ("""                                  fadeInDuration: const Duration(milliseconds: 120),
                                  fadeOutDuration: const Duration(milliseconds: 80),""",
  """                                  fadeInDuration: Duration.zero,
                                  fadeOutDuration: Duration.zero,""", "fadeInDuration: Duration.zero,\n                                  fadeOutDuration"),
 ("                                  errorWidget: (_, __, ___) => const Icon(Icons.image_outlined, color: Color(0xFFC0C6CC), size: 30),",
  "                                  errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF7F8FA)),", "errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF7F8FA))"),
 ("                              : const Icon(Icons.inventory_2_outlined, color: Color(0xFFC0C6CC), size: 30),",
  "                              : const ColoredBox(color: Color(0xFFF7F8FA)),", ": const ColoredBox(color: Color(0xFFF7F8FA)),"),
])
