import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Activité récente gardée sur le téléphone, pour personnaliser l'accueil des
/// visiteurs sans compte (équivalent de src/lib/recentActivity.js côté web).
class RecentActivity {
  static const _viewsKey = 'recent_views_local';
  static const _searchesKey = 'recent_searches_local'; // écrit par l'écran de recherche

  /// Une graine par ouverture de l'app : l'ordre du fil change à chaque ouverture,
  /// et reste stable pendant le défilement.
  static final String seed = Random().nextInt(0x7fffffff).toRadixString(36);

  static Future<void> recordView(String productId) async {
    try {
      final p = await SharedPreferences.getInstance();
      final cur = p.getStringList(_viewsKey) ?? <String>[];
      await p.setStringList(_viewsKey, <String>[productId, ...cur.where((e) => e != productId)].take(5).toList());
    } catch (_) {}
  }

  /// Paramètres ajoutés à l'appel du fil « recommandés ».
  static Future<Map<String, dynamic>> feedParams() async {
    final out = <String, dynamic>{'seed': seed};
    try {
      final p = await SharedPreferences.getInstance();
      final views = p.getStringList(_viewsKey) ?? const <String>[];
      final searches = p.getStringList(_searchesKey) ?? const <String>[];
      if (views.isNotEmpty) out['recent'] = views.join(',');
      if (searches.isNotEmpty) out['searches'] = searches.take(5).map((s) => s.replaceAll('|', ' ')).join('|');
    } catch (_) {}
    return out;
  }
}
