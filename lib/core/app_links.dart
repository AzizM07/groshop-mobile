import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'links.dart';

/// Pages du site sans équivalent dans l'app : elles s'ouvrent dans le navigateur.
const _webOnly = {
  'cgu', 'confidentialite', 'aide', 'a-propos', 'supprimer-compte', 'devenir-fournisseur', 'vendre', 'app',
  'reset-password', 'confirmer-email', 'livraison', 'admin-access', 'blogs', 'help', 'media', 'static', 'api',
  'commande', 'checkout', 'sitemap.xml', 'robots.txt', 'favicon.ico',
};

/// Transforme une adresse du site (groshop.tn/… ou boutique.groshop.tn) en page de l'app.
/// null = pas de page équivalente.
String? appRouteFor(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null) return null;
  if (u.hasScheme && u.scheme != 'http' && u.scheme != 'https') return null;
  final host = u.host.toLowerCase();
  final q = u.hasQuery ? '?${u.query}' : '';
  final seg = u.pathSegments.where((s) => s.isNotEmpty).toList();

  if (host.isNotEmpty && host != 'groshop.tn' && host != 'www.groshop.tn') {
    if (!host.endsWith('.groshop.tn')) return null;
    final sub = host.substring(0, host.length - '.groshop.tn'.length);
    if (const {'api', 'admin', 'support', 'www', 'mail'}.contains(sub) || sub.contains('.')) return null;
    // Boutique : nom.groshop.tn/produit/… ouvre le produit, le reste la boutique.
    if (seg.length >= 2 && seg[0] == 'produit') return '/produit/${seg[1]}';
    return '/fournisseur/$sub';
  }
  if (seg.isEmpty) return '/';

  switch (seg[0]) {
    case 'produit':
      return seg.length > 1 ? '/produit/${seg[1]}' : '/';
    case 'medical':
      return seg.length > 2 && seg[1] == 'produit' ? '/medical/produit/${seg[2]}' : '/medical$q';
    case 'search':
    case 'je-cherche':
    case 'revendeurs':
    case 'services':
    case 'categories':
    case 'panier':
    case 'recherche':
    case 'assistance':
      return '/${seg[0]}$q';
    case 'login':
    case 'signup':
      return '/${seg[0]}';
    case 'fournisseur':
      return seg.length > 1 ? '/fournisseur/${Uri.encodeComponent(seg[1])}' : '/';
    case 'dashboard':
      if (seg.length == 1) return '/dashboard';
      return switch (seg[1]) {
        'messages' => seg.length > 2 && seg[2] != 'new' ? '/messages/${seg[2]}' : '/dashboard/messages',
        'commandes' => '/commandes',
        'favoris' => '/favoris',
        'historique' => '/historique',
        'addresses' => '/adresses',
        'parametres' => seg.length > 2 && seg[2] == 'verification-pro' ? '/verification-pro' : '/parametres',
        'ma-boutique' => '/verification-pro',
        _ => '/dashboard',
      };
    case 'supplier':
      if (seg.length == 1) return '/supplier';
      if (seg[1] == 'products' && seg.length == 4) return '/supplier/products/${seg[2]}/edit';
      if (seg[1] == 'products' && seg.length == 3) return '/supplier/products/new';
      const ok = {'products', 'orders', 'messages', 'stats', 'ads', 'reviews', 'access', 'plan', 'settings', 'badge', 'verification'};
      return ok.contains(seg[1]) ? '/supplier/${seg[1]}$q' : '/supplier';
  }
  if (_webOnly.contains(seg[0])) return null;
  // groshop.tn/<boutique>
  return '/fournisseur/${Uri.encodeComponent(seg[0])}';
}

/// Ouvre un lien : dans l'app quand la page existe, sinon dans le navigateur.
void openLink(BuildContext context, String link) {
  if (link.trim().isEmpty) return;
  final route = appRouteFor(link);
  if (route == null) {
    openExternal(context, link);
  } else if (const {'/', '/categories', '/dashboard/messages', '/panier', '/dashboard'}.contains(route)) {
    context.go(route);
  } else {
    context.push(route);
  }
}
