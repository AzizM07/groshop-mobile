# -*- coding: utf-8 -*-
"""Panier mobile : ligne fournisseur -> page fournisseur ; ligne produit entiere -> page produit."""
import sys, os
P = os.path.join('lib', 'features', 'cart', 'cart_screen.dart')
if not os.path.exists(P):
    print('ERREUR fichier introuvable:', P); sys.exit(1)
raw = open(P, 'r', encoding='utf-8', newline='').read()
crlf = '\r\n' in raw
s = raw.replace('\r\n', '\n')

if 'PANIER_LIENS_V101' in s:
    print('Deja applique, rien a faire.'); sys.exit(0)

edits = []

# 1) Ligne fournisseur cliquable
a1 = """          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            GestureDetector(
              onTap: () => setState(() => all ? ids.forEach(_selected.remove) : _selected.addAll(ids)),"""
b1 = """          padding: const EdgeInsets.symmetric(vertical: 10),
          // PANIER_LIENS_V101 : toute la ligne ouvre la page du fournisseur
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: (sup?.slug ?? '').isNotEmpty ? () => context.push('/fournisseur/${sup!.slug}') : null,
            child: Row(children: [
            GestureDetector(
              onTap: () => setState(() => all ? ids.forEach(_selected.remove) : _selected.addAll(ids)),"""
a1b = """            const Icon(Icons.chevron_right, size: 15, color: _faint),
          ]),
        ),
        ...items.map("""
b1b = """            const Icon(Icons.chevron_right, size: 15, color: _faint),
          ]),
          ),
        ),
        ...items.map("""
edits += [(a1, b1), (a1b, b1b)]

# 2) Ligne produit entiere cliquable
a2 = """    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: ["""
b2 = """    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/produit/${it.productId}'),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: ["""
a2b = """        ])),
      ]),
    );
  }

  Widget _actionBar("""
b2b = """        ])),
      ]),
      ),
    );
  }

  Widget _actionBar("""
edits += [(a2, b2), (a2b, b2b)]

# 3) Le selecteur de quantite absorbe ses taps (evite d'ouvrir le produit sur un bouton desactive)
a3 = """            const SizedBox(width: 6),
            Container(
              decoration: BoxDecoration(border: Border.all(color: _line), borderRadius: BorderRadius.circular(20)),"""
b3 = """            const SizedBox(width: 6),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: Container(
              decoration: BoxDecoration(border: Border.all(color: _line), borderRadius: BorderRadius.circular(20)),"""
a3b = """                _stepBtn(Icons.add, true, () => ref.read(cartProvider.notifier).setQty(it.id, it.quantity + 1)),
              ]),
            ),
          ]),"""
b3b = """                _stepBtn(Icons.add, true, () => ref.read(cartProvider.notifier).setQty(it.id, it.quantity + 1)),
              ]),
            ),
            ),
          ]),"""
edits += [(a3, b3), (a3b, b3b)]

for a, _ in edits:
    n = s.count(a)
    if n != 1:
        print('ERREUR ancrage introuvable (%d occurrences):' % n)
        print(a[:140]); sys.exit(1)

for a, b in edits:
    s = s.replace(a, b)

if crlf:
    s = s.replace('\n', '\r\n')
open(P, 'w', encoding='utf-8', newline='').write(s)
print('OK : panier modifie (%s)' % ('CRLF' if crlf else 'LF'))
