import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api/account_api.dart';
import '../data/api/products_api.dart';
import 'auth_provider.dart';

/// FAV_HEART_V36 (comme le site) : favoris partagés par toutes les cartes produit.
/// UNE seule demande au serveur pour toute l'app (relue au plus une fois par minute),
/// puis chaque carte sait si son cœur est plein. Un clic change le cœur tout de suite ;
/// si le serveur refuse, il revient comme avant.
class FavoritesNotifier extends Notifier<Set<String>> {
  static const _fresh = Duration(minutes: 1);
  String? _uid;
  DateTime _at = DateTime.fromMillisecondsSinceEpoch(0);
  bool _loading = false;
  int _gen = 0; // change à chaque clic : une liste demandée avant le clic ne l'efface pas

  @override
  Set<String> build() {
    _uid = ref.watch(authProvider.select((a) => a.valueOrNull?.user?.id));
    _at = DateTime.fromMillisecondsSinceEpoch(0);
    _loading = false;
    if (_uid != null) Future.microtask(refresh);
    return const <String>{};
  }

  /// Relit la liste si elle a plus d'une minute (rien pour un visiteur).
  Future<void> refresh() async {
    final uid = _uid;
    if (uid == null || _loading || DateTime.now().difference(_at) < _fresh) return;
    _loading = true;
    _at = DateTime.now();
    final gen = _gen;
    try {
      final list = await ref.read(accountApiProvider).favorites();
      if (_uid == uid && _gen == gen) state = {for (final p in list) p.id.toString()};
    } catch (_) {
      // cœurs vides : l'app reste utilisable
    } finally {
      _loading = false;
    }
  }

  /// Ajoute/retire localement (après un changement fait ailleurs : fiche produit, page Favoris).
  void setLocal(String id, bool on) {
    _gen++;
    final next = {...state};
    on ? next.add(id) : next.remove(id);
    state = next;
  }

  /// Ajouté juste après la connexion : le cœur se remplit et la liste du compte est relue. Faux si refusé.
  Future<bool> addAfterLogin(String id) async {
    try {
      await ref.read(productsApiProvider).addFavorite(id);
    } catch (_) {
      return false;
    }
    setLocal(id, true);
    _at = DateTime.fromMillisecondsSinceEpoch(0);
    _loading = false;
    refresh();
    return true;
  }

  Future<void> toggle(String id) async {
    final add = !state.contains(id);
    final uid = _uid;
    setLocal(id, add);
    try {
      final api = ref.read(productsApiProvider);
      add ? await api.addFavorite(id) : await api.removeFavorite(id);
    } catch (_) {
      if (_uid == uid) setLocal(id, !add);
    }
  }
}

final favoritesProvider = NotifierProvider<FavoritesNotifier, Set<String>>(FavoritesNotifier.new);
