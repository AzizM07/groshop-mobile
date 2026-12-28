// Note d'une fiche produit (0 à 100) et conseils. Mêmes poids que le serveur (products/quality.py)
// et que le site (lib/productScore.js) : recalculée en direct dans le formulaire.
import 'package:flutter/widgets.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';

typedef _Issue = ({int points, String field, IconData icon, String title, String why});

const _issues = <String, _Issue>{
  'photo': (points: 30, field: 'images', icon: GsIcons.imageOff, title: 'Ajoutez des photos', why: 'Un produit sans photo ne se vend presque jamais.'),
  'price': (points: 30, field: 'price_tiers', icon: GsIcons.circleDollarSign, title: 'Indiquez votre prix', why: 'Sans prix, l’acheteur ne peut pas commander.'),
  'description': (points: 20, field: 'description', icon: GsIcons.textAlignStart, title: 'Écrivez une description', why: 'À quoi il sert, ce qu’il y a dans la boîte, ses avantages.'),
  'category': (points: 15, field: 'category', icon: GsIcons.folderOpen, title: 'Choisissez la catégorie', why: 'Sans elle, les acheteurs ne trouvent pas le produit.'),
  'specs': (points: 15, field: 'specs_raw', icon: GsIcons.listChecks, title: 'Ajoutez les caractéristiques', why: 'Matière, taille, couleur, puissance…'),
  'duplicate': (points: 10, field: 'name', icon: GsIcons.copy, title: 'Vous avez déjà un produit du même nom', why: 'Gardez-en un seul, ou précisez la différence dans le nom.'),
  'photos_few': (points: 8, field: 'images', icon: GsIcons.images, title: 'Ajoutez d’autres photos', why: 'Montrez-en au moins 3 : de face, de dos, un détail.'),
  'tiers': (points: 8, field: 'price_tiers', icon: GsIcons.circleDollarSign, title: 'Vérifiez vos prix par quantité', why: 'Acheter plus coûte ici plus cher la pièce.'),
  'desc_short': (points: 6, field: 'description', icon: GsIcons.textAlignStart, title: 'Complétez la description', why: 'Deux ou trois phrases suffisent : usage, contenu, avantages.'),
  'specs_few': (points: 5, field: 'specs_raw', icon: GsIcons.listChecks, title: 'Complétez les caractéristiques', why: 'Il en faut au moins 3 : elles servent aux filtres de recherche.'),
  'name': (points: 5, field: 'name', icon: GsIcons.type, title: 'Précisez le nom', why: 'Ajoutez la marque, le modèle ou la taille.'),
  'stock': (points: 0, field: 'in_stock', icon: GsIcons.packageX, title: 'Produit marqué épuisé', why: 'Les acheteurs ne peuvent pas le commander.'),
};

typedef _Advice = ({IconData icon, String? field, String? act, String title, String why});

// Conseils tirés des chiffres (analytics/product_perf.py : advice).
const _advice = <String, _Advice>{
  'restock': (icon: GsIcons.packageX, field: null, act: 'restock', title: 'Remettez-le en stock', why: 'Il est marqué épuisé : personne ne peut le commander.'),
  'cart_no_order': (icon: GsIcons.shoppingCart, field: 'shipping', act: null, title: '{} ajouts au panier, aucune commande', why: 'Regardez vos frais de livraison et la quantité minimum.'),
  'views_no_cart': (icon: GsIcons.eye, field: 'price_tiers', act: null, title: '{} vues, aucun ajout au panier', why: 'Le prix ou la quantité minimum freine peut-être les acheteurs.'),
  'leave_fast': (icon: GsIcons.clock3, field: 'images', act: null, title: 'Les visiteurs repartent après {} secondes', why: 'Changez la première photo : c’est elle qu’on voit d’abord.'),
  'likes_promo': (icon: GsIcons.heart, field: 'price_tiers', act: null, title: '{} personnes l’aiment, aucune commande', why: 'Une petite promotion peut les décider.'),
  'sells_well': (icon: GsIcons.trendingUp, field: null, act: null, title: 'Il se vend bien : {} commandes', why: 'Gardez du stock pour ne pas perdre de ventes.'),
  'one_tier': (icon: GsIcons.tags, field: 'price_tiers', act: null, title: 'Ajoutez un prix de gros', why: 'Un prix plus bas pour une grande quantité donne envie d’acheter plus.'),
  'few_views': (icon: GsIcons.eye, field: null, act: 'share', title: 'Peu de visites pour l’instant', why: 'Partagez son lien sur Facebook, WhatsApp ou Instagram.'),
};

class Tip {
  final String key;
  final IconData icon;
  final String? field, act;
  final int points;
  final String title, why;
  const Tip(this.key, this.icon, this.title, this.why, {this.field, this.act, this.points = 0});
}

Tip? issueTip(String key) {
  final i = _issues[key];
  return i == null ? null : Tip(key, i.icon, tr(i.title), tr(i.why), field: i.field, points: i.points);
}

Tip? adviceTip(Map a) {
  final i = _advice['${a['key']}'];
  if (i == null) return null;
  // Le nombre est mis en place avant la traduction : le modèle « {} vues… » le retrouve.
  return Tip('${a['key']}', i.icon, tr(i.title.replaceFirst('{}', '${a['n'] ?? ''}')), tr(i.why), field: i.field, act: i.act);
}

int scoreOf(Iterable<String> keys) => (100 - keys.fold<int>(0, (a, k) => a + (_issues[k]?.points ?? 0))).clamp(0, 100).toInt();

String scoreLevel(int s) => s >= 85 ? 'Très bonne fiche' : s >= 55 ? 'Fiche à améliorer' : 'Fiche à compléter';

Color scoreColor(int s) => s >= 85 ? const Color(0xFF12B76A) : s >= 55 ? const Color(0xFFFF8A00) : const Color(0xFFE5484D);

/// Ce qui manque dans le formulaire, du plus important au moins important.
List<String> formIssues({
  required String name,
  required String category,
  required String description,
  required int specs,
  required int photos,
  required List<({int qty, double price})> tiers,
  bool duplicate = false,
}) {
  final d = description.trim().length;
  final on = <String, bool>{
    'photo': photos == 0,
    'photos_few': photos > 0 && photos < 3,
    'price': tiers.isEmpty,
    'tiers': tiers.any((a) => tiers.any((b) => b.qty < a.qty && b.price < a.price)),
    'category': category.isEmpty,
    'description': d < 30,
    'desc_short': d >= 30 && d < 120,
    'specs': specs == 0,
    'specs_few': specs > 0 && specs < 3,
    'name': name.trim().length < 12,
    'duplicate': duplicate,
  };
  return [for (final k in _issues.keys) if (on[k] == true) k];
}
