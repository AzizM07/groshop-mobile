# -*- coding: utf-8 -*-
"""Fournisseur sans logo : meme icone boutique noire partout (comme le panier), sans fond orange."""
import sys, os

E = []  # (fichier, ancre, remplacement)

M = os.path.join('lib', 'features', 'messages', 'messages_screen.dart')
E.append((M, "const _soft = Color(0xFFFFF0E8);\n", ""))
E.append((M,
"""        Container(width: 48, height: 48,
          decoration: const BoxDecoration(color: _soft, shape: BoxShape.circle),
          clipBehavior: Clip.antiAlias,
          child: (logo != null && logo.isNotEmpty)
              ? CachedNetworkImage(imageUrl: logo, fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => const Icon(Icons.storefront, size: 22, color: _orange))
              : const Icon(Icons.storefront, size: 22, color: _orange)),""",
"""        Container(width: 48, height: 48,
          decoration: const BoxDecoration(shape: BoxShape.circle),
          clipBehavior: Clip.antiAlias,
          child: (logo != null && logo.isNotEmpty)
              ? CachedNetworkImage(imageUrl: logo, fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => const Icon(Icons.storefront_outlined, size: 28, color: _ink))
              : const Icon(Icons.storefront_outlined, size: 28, color: _ink)),"""))

D = os.path.join('lib', 'features', 'messages', 'draft_chat_screen.dart')
E.append((D, "const _soft = Color(0xFFFFF0E8);\n", ""))
E.append((D,
"""            decoration: const BoxDecoration(color: _soft, shape: BoxShape.circle),
            clipBehavior: Clip.antiAlias,
            child: (logo != null && logo.isNotEmpty)
                ? CachedNetworkImage(imageUrl: logo, fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const Icon(Icons.storefront, size: 30, color: _orange))
                : const Icon(Icons.storefront, size: 30, color: _orange),""",
"""            decoration: const BoxDecoration(shape: BoxShape.circle),
            clipBehavior: Clip.antiAlias,
            child: (logo != null && logo.isNotEmpty)
                ? CachedNetworkImage(imageUrl: logo, fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const Icon(Icons.storefront_outlined, size: 40, color: _ink))
                : const Icon(Icons.storefront_outlined, size: 40, color: _ink),"""))

C = os.path.join('lib', 'features', 'messages', 'chat_screen.dart')
E.append((C, "        border: Border.all(color: _ringC, width: 1),",
             "        border: has ? Border.all(color: _ringC, width: 1) : null,"))
E.append((C, "errorWidget: (_, __, ___) => Icon(Icons.storefront_outlined, size: size * 0.5, color: _faint),",
             "errorWidget: (_, __, ___) => Icon(Icons.storefront_outlined, size: size * 0.55, color: _ink),"))
E.append((C, "          : Icon(Icons.storefront_outlined, size: size * 0.5, color: _faint),",
             "          : Icon(Icons.storefront_outlined, size: size * 0.55, color: _ink),"))

P = os.path.join('lib', 'features', 'product', 'product_screen.dart')
E.append((P,
"""                : Center(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: AppTheme.body(size: 18, weight: FontWeight.w600, color: _orange))),""",
"""                : const Center(child: Icon(Icons.storefront_outlined, size: 24, color: _ink)),"""))

B = os.path.join('lib', 'features', 'boutiques', 'boutiques_suivies_screen.dart')
E.append((B,
"""    final initial = Container(
      color: SavedColors.soft,
      alignment: Alignment.center,
      child: Text(s.name.isNotEmpty ? s.name.characters.first.toUpperCase() : '?',
          style: AppTheme.body(size: 19, weight: FontWeight.w700, color: SavedColors.orange)),
    );""",
"""    final initial = const Center(
      child: Icon(Icons.storefront_outlined, size: 28, color: SavedColors.ink),
    );"""))

S = os.path.join('lib', 'features', 'supplier', 'supplier_profile_screen.dart')
E.append((S,
"""  Widget _logoFallback(String name) => Center(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
      style: AppTheme.body(size: 24, weight: FontWeight.w700, color: _orange)));""",
"""  Widget _logoFallback(String name) =>
      const Center(child: Icon(Icons.storefront_outlined, size: 30, color: _ink));"""))

files = sorted({f for f, _, _ in E})
for f in files:
    if not os.path.exists(f):
        print('ERREUR fichier introuvable:', f); sys.exit(1)

cache = {}
for f in files:
    raw = open(f, 'r', encoding='utf-8', newline='').read()
    cache[f] = ('\r\n' in raw, raw.replace('\r\n', '\n'))

if all(cache[f][1].count(b) >= 1 and cache[f][1].count(a) == 0 for f, a, b in E if b):
    print('Deja applique, rien a faire.'); sys.exit(0)

for f, a, b in E:
    n = cache[f][1].count(a)
    if n != 1:
        print('ERREUR ancrage introuvable (%d occurrences) dans %s :' % (n, f)); print(a[:150]); sys.exit(1)

for f, a, b in E:
    crlf, s = cache[f]
    cache[f] = (crlf, s.replace(a, b))
for f in files:
    crlf, s = cache[f]
    open(f, 'w', encoding='utf-8', newline='').write(s.replace('\n', '\r\n') if crlf else s)
print('OK : icone boutique neutre (%d fichiers)' % len(files))
