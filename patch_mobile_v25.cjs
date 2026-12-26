// Appli mobile (groshop_mobile) — RUPTURE_LABEL_OFF : plus d'étiquette « Rupture » sur les cartes produit
// Usage (depuis C:\Users\moham\groshop_mobile) : node patch_mobile_v25.cjs
const fs = require('fs')
const p = 'lib/widgets/product_card.dart'
let s = fs.readFileSync(p, 'utf8')
if (s.includes('RUPTURE_LABEL_OFF')) { console.log(p, ': déjà patché'); process.exit(0) }
const re = /^[ \t]*if \(!p\.inStock\) _tag\('Rupture', _tagOut, 10\),[ \t]*\r?\n/m
if (!re.test(s)) { console.log('ERREUR : ligne « Rupture » introuvable dans', p); process.exit(1) }
s = s.replace(re, "      // RUPTURE_LABEL_OFF : plus d'étiquette « Rupture » sur les cartes\r\n".replace('\r\n', '\n'))
fs.writeFileSync(p, s)
console.log(p, ': étiquette Rupture retirée')
