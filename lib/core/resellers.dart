// lib/core/resellers.dart — GROSHOP
// RESELLERS_APP_V1 : Espace revendeurs, comme le site (src/lib/resellers.js).
// Boutiques dont les prix sont réservés aux comptes pro vérifiés.
// Pour ajouter une marque : une ligne (slug, nom). Le slug = adresse de la boutique.

const resellerHome = '/revendeurs';
const proVerifyPath = '/verification-pro';

const resellerShops = <({String slug, String name})>[
  (slug: 'lexical', name: 'Lexical'),
  (slug: 'florence', name: 'Florence'),
  (slug: 'dsp', name: 'DSP'),
];

/// « Lexical, Florence, DSP »
String get resellerNames => resellerShops.map((s) => s.name).join(', ');
