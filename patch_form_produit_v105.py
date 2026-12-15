# -*- coding: utf-8 -*-
"""Formulaire produit (app) : meme ordre et memes sections que le web
Produit > Disponibilite > Prix de gros > Livraison > Choix & variantes > Caracteristiques > Personnalisation.
Aucun champ ni logique modifie : seulement l'ordre et les titres."""
import sys, os

F = os.path.join('lib', 'features', 'supplier', 'supplier_product_form_screen.dart')
if not os.path.exists(F):
    print('ERREUR fichier introuvable:', F); sys.exit(1)
raw = open(F, 'r', encoding='utf-8', newline='').read()
crlf = '\r\n' in raw
s = raw.replace('\r\n', '\n')
if 'FORM_PRODUIT_V105' in s:
    print('Deja applique, rien a faire.'); sys.exit(0)

def once(a, name):
    n = s.count(a)
    if n != 1:
        print('ERREUR ancrage introuvable (%d occurrences) : %s' % (n, name)); sys.exit(1)

# 1) extraire le bloc « Caractéristiques » de la section Général
START = "        // Caractéristiques\n        _label('Caractéristiques'),\n"
END = "        _addBtn('Ajouter une caractéristique', () => setState(() => _specs.add(_SpecRow()))),\n"
once(START, 'debut caracteristiques'); once(END, 'fin caracteristiques')
i = s.index(START); j = s.index(END) + len(END)
block = s[i:j]
s = s[:i] + s[j:]
inner = block.replace(START, '')  # boucle for + bouton ajouter
# 2) nouvelle section dediee (comme le web)
anchor = "  // ═══════ Section : prix ═══════\n"
once(anchor, 'ancre prix')
NEW = "  // FORM_PRODUIT_V105\n  // ═══════ Section : caractéristiques (comme le web) ═══════\n  Widget _specsSection() => _section(\n        icon: Icons.list_alt_rounded,\n        title: 'Caractéristiques',\n        children: [\n" + inner.replace('\n        ', '\n          ').replace('        for (final r', '          for (final r', 1) + "        ],\n      );\n\n"
s = s.replace(anchor, NEW + anchor)

# 3) titre + ordre des sections
once("      title: 'Prix par tranche',", 'titre prix')
s = s.replace("      title: 'Prix par tranche',", "      title: 'Prix de gros',")
old = """          _mediaSection(),
          _generalSection(),
          _priceSection(),
          _variantsSection(),
          _customizationSection(),
          _stockSection(),
          _shippingSection(),
"""
once(old, 'ordre sections')
s = s.replace(old, """          _mediaSection(),
          _generalSection(),
          _stockSection(),
          _priceSection(),
          _shippingSection(),
          _variantsSection(),
          _specsSection(),
          _customizationSection(),
""")
open(F, 'w', encoding='utf-8', newline='').write(s.replace('\n', '\r\n') if crlf else s)
print('OK : formulaire produit v105 applique')
