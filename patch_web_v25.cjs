// Site web (gros-dashboard) — RUPTURE_LABEL_OFF + LIVRAISON_FOURNISSEUR_V1
//  1. plus d'étiquette « Rupture » sur les cartes produit (la photo reste normale)
//  2. la livraison est faite par le FOURNISSEUR : « Livré par GROSHOP » → « Livré par le fournisseur » (fr / en / ar)
// Usage (depuis C:\Users\moham\gros-dashboard) : node patch_web_v25.cjs
const fs = require('fs')
let bad = false
const read = (p) => fs.readFileSync(p, 'utf8')

// 1. étiquette Rupture
{
  const p = 'src/components/ProductBadges.jsx'
  let s = read(p)
  if (s.includes('RUPTURE_LABEL_OFF')) console.log(p, ': déjà patché')
  else {
    const re = /^[ \t]*if \(outOfStock\) list\.push\(<Tag key="out"[^\n]*\n/m
    if (!re.test(s)) { console.log('ERREUR : ligne « Rupture » introuvable dans', p); bad = true }
    else {
      s = s.replace(re, "  // RUPTURE_LABEL_OFF : plus d'étiquette « Rupture » sur les cartes (un produit en rupture reste affiché normalement)\n")
      fs.writeFileSync(p, s); console.log(p, ': étiquette Rupture retirée')
    }
  }
}

// 2. textes de livraison
const TEXTS = {
  'src/locales/fr.json': [
    ['"by": "Livré par GROSHOP"', '"by": "Livré par le fournisseur"'],
    ['"paiementEtLivraisonProteges": "Paiement et livraison protégés par groshop"', '"paiementEtLivraisonProteges": "Paiement protégé par groshop"'],
  ],
  'src/locales/en.json': [
    ['"by": "Shipped by GROSHOP"', '"by": "Delivered by the supplier"'],
    ['"paiementEtLivraisonProteges": "Payment and delivery protected by groshop"', '"paiementEtLivraisonProteges": "Payment protected by groshop"'],
  ],
  'src/locales/ar.json': [
    ['"by": "توصيل بواسطة GROSHOP"', '"by": "التوصيل من طرف المورّد"'],
    ['"paiementEtLivraisonProteges": "الدفع والتوصيل محميّان من groshop"', '"paiementEtLivraisonProteges": "الدفع محميّ من groshop"'],
  ],
}
for (const [p, pairs] of Object.entries(TEXTS)) {
  let s = read(p); let n = 0
  for (const [a, b] of pairs) {
    if (s.includes(a)) { s = s.split(a).join(b); n++ }
    else if (s.includes(b)) console.log(p, ': déjà patché :', b.slice(0, 40))
    else { console.log('ERREUR : texte introuvable dans', p, ':', a.slice(0, 50)); bad = true }
  }
  if (n) { fs.writeFileSync(p, s); console.log(p, ':', n, 'texte(s) corrigé(s)') }
  JSON.parse(read(p))   // le JSON doit rester valide
}
process.exit(bad ? 1 : 0)
