import 'package:flutter/foundation.dart';

import 'models/product.dart';

typedef ProductPage = ({List<Product> items, bool hasMore});

/// Liste de produits sans fin, chargée page par page : une seule demande à la fois, sans doublon.
/// Utilisée par Catégories, la recherche et l'espace revendeurs (même logique que useEndlessProducts sur le site).
class ProductFeed extends ChangeNotifier {
  /// `page` commence à 1.
  final Future<ProductPage> Function(int page) load;
  ProductFeed(this.load);

  List<Product> items = const [];
  bool loading = false, failed = false, done = false;
  int _page = 0;
  bool _closed = false;
  final _seen = <String>{};

  bool get started => _page > 0 || loading || failed;

  Future<void> next() async {
    if (loading || done || _closed) return;
    loading = true;
    if (failed) {
      failed = false;
      notifyListeners();
    }
    try {
      final r = await load(_page + 1);
      if (_closed) return;
      _page++;
      // nouvelle liste : les grilles comparent l'objet, pas chaque produit
      items = [...items, ...r.items.where((p) => _seen.add(p.id))];
      done = !r.hasMore;
    } catch (_) {
      failed = true;
    }
    loading = false;
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
