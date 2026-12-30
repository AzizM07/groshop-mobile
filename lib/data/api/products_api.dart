import '../../state/account_data.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../product_feed.dart';
import '../models/product.dart';
import '../models/product_detail.dart';
import '../models/category.dart';
import '../../core/image_warmup.dart';
import 'api_client.dart';
import '../storage/recent_activity.dart';

final productsApiProvider = Provider<ProductsApi>((ref) => ProductsApi(ref.read(dioProvider)));

/// Bannière de catégorie/recherche — GET /products/category-banner/?q=
class CategoryBanner {
  final String imageUrl;
  final String? link;
  const CategoryBanner({required this.imageUrl, this.link});
}

/// Une page de résultats de recherche, avec ce que le serveur propose en plus :
/// recherche élargie, catégories proches et produits populaires quand il n'y a rien.
class SearchBatch {
  final List<Product> items;
  final int page;
  final bool hasMore;
  final bool relaxed;
  final List<Category> categories;
  final List<Product> popular;
  const SearchBatch({
    this.items = const [],
    this.page = 1,
    this.hasMore = false,
    this.relaxed = false,
    this.categories = const [],
    this.popular = const [],
  });
}

class ProductsApi {
  final Dio _dio;
  ProductsApi(this._dio);

  // ── Cache mémoire + préchargement : la fiche produit s'affiche instantanément ──
  static const _ttl = Duration(minutes: 3);
  static final Map<String, ({DateTime at, Object value})> _memo = {};
  static final Map<String, Future<Object>> _inflight = {};

  /// À appeler quand la langue change (les textes du cache ne seraient plus les bons).
  static void clearCache() => _memo.clear();

  T? _peek<T extends Object>(String key) {
    final hit = _memo[key];
    if (hit == null || DateTime.now().difference(hit.at) >= _ttl) return null;
    return hit.value as T;
  }

  ProductDetail? cachedDetail(String id) => _peek<ProductDetail>('d:$id');
  List<Product>? cachedSimilar(String id) => _peek<List<Product>>('s:$id');
  List<Product>? cachedReco(String id) => _peek<List<Product>>('c:$id');
  List<Review>? cachedReviews(String id) => _peek<List<Review>>('r:$id');

  Future<T> _cached<T extends Object>(String key, Future<T> Function() load, {bool force = false}) {
    final hit = force ? null : _peek<T>(key);
    if (hit != null) return Future.value(hit);
    final running = _inflight[key];
    if (running != null) return running.then((v) => v as T);
    final f = load().then<Object>((v) {
      _memo[key] = (at: DateTime.now(), value: v);
      return v;
    }).whenComplete(() {
      _inflight.remove(key); // ⚠️ bloc {} : ne JAMAIS renvoyer la future (whenComplete l'attendrait)
    });
    _inflight[key] = f;
    return f.then((v) => v as T);
  }

  /// Lance en avance le chargement d'une fiche (au contact du doigt sur la carte produit).
  void prefetch(String id) {
    detail(id).then((d) => warmImages(d.images.take(6)), onError: (_) {});
    similar(id).then((_) {}, onError: (_) {});
    recommendations(id).then((_) {}, onError: (_) {});
    reviews(id).then((_) {}, onError: (_) {});
  }

  /// [medical] : false = GROSHOP (sans les produits médicaux), true = GROSHOP Médical, null = tout.
  List<Product> _parseList(dynamic data, {bool? medical = false}) {
    final list = (data is Map) ? (data['results'] ?? []) : (data ?? []);
    if (list is! List) return const [];
    final out = list.whereType<Map>().map((e) => Product.fromJson(e.cast<String, dynamic>()))
        .where((p) => medical == null || p.inMedical == medical).toList();
    warmImages(out.map((p) => p.primaryImage)); // photos prêtes avant l'affichage des cartes
    return out;
  }

  /// Une page du fil « Pour vous » (même API paginée que le web : page, page_size, has_more).
  Future<({List<Product> items, bool hasMore})> recommendedPage({int page = 1, int pageSize = 30}) async {
    final extra = await RecentActivity.feedParams();
    final d = (await _dio.get('/products/recommended/',
            queryParameters: {'page': page, 'page_size': pageSize, ...extra}))
        .data;
    return (items: _parseList(d), hasMore: d is Map && d['has_more'] == true);
  }

  /// 1re page (accueil, panier…).
  Future<List<Product>> recommended() async => (await recommendedPage()).items;
  Future<List<Product>> trending() async => _parseList((await _dio.get('/products/trending/')).data);

  Future<List<Product>> list({String? categoryId, bool includeDescendants = false, int? pageSize}) async {
    final qp = <String, dynamic>{};
    if (categoryId != null) qp['category_id'] = categoryId;
    if (includeDescendants) qp['include_descendants'] = 1;
    if (pageSize != null) qp['page_size'] = pageSize;
    return _parseList((await _dio.get('/products/', queryParameters: qp)).data);
  }

  /// Premiers produits d'une boutique.
  Future<List<Product>> ofSupplier(String slug, {int limit = 8}) async =>
      _parseList((await _dio.get('/products/', queryParameters: {'supplier': slug, 'limit': limit})).data);

  /// Une page de produits d'une catégorie (sous-catégories comprises). `page` commence à 1.
  Future<({List<Product> items, bool hasMore})> categoryPage(String categoryId, {int page = 1, int size = 30}) async {
    final offset = (page - 1) * size;
    final d = (await _dio.get('/products/', queryParameters: {
      'category_id': categoryId, 'include_descendants': 1, 'limit': size, 'offset': offset,
    }))
        .data;
    final total = d is Map ? int.tryParse('${d['total'] ?? ''}') ?? 0 : 0;
    return (items: _parseList(d), hasMore: offset + size < total);
  }

  // Recherche texte — équivalent web productsApi.search(query, { category_id, include_descendants }).
  // NB : chemin SANS /api (la base dio inclut déjà /api).
  Future<SearchBatch> search(String query,
      {String? categoryId, bool includeDescendants = false, int page = 1, bool medical = false}) async {
    final qp = <String, dynamic>{'q': query, if (page > 1) 'page': page};
    if (categoryId != null) qp['category_id'] = categoryId;
    if (includeDescendants) qp['include_descendants'] = 1;
    final d = (await _dio.get('/products/search/', queryParameters: qp)).data;
    final f = d is Map && d['fallback'] is Map ? d['fallback'] as Map : const {};
    final cats = f['categories'];
    return SearchBatch(
      items: _parseList(d, medical: medical),
      page: page,
      hasMore: d is Map && d['has_more'] == true,
      relaxed: d is Map && d['relaxed'] == true,
      categories: cats is List
          ? cats.whereType<Map>().map((e) => Category.fromJson(e.cast<String, dynamic>())).toList()
          : const [],
      popular: _parseList(f['popular'], medical: medical),
    );
  }

  /// Une page de catalogue avec filtres (GROSHOP Médical, 3D & services) + le nombre total.
  Future<({List<Product> items, int total})> catalog(Map<String, dynamic> params, {bool? medical}) async {
    final r = await _dio.get('/products/', queryParameters: params);
    if ((r.statusCode ?? 500) >= 300) throw Exception('products ${r.statusCode}');
    final d = r.data;
    final items = _parseList(d, medical: medical);
    final t = d is Map ? d['total'] ?? d['count'] : null;
    return (items: items, total: t is num ? t.toInt() : items.length);
  }

  /// Bannière associée à un terme (nom de catégorie ou requête), ou null.
  Future<CategoryBanner?> categoryBanner(String term) async {
    final d = (await _dio.get('/products/category-banner/', queryParameters: {'q': term})).data;
    final b = d is Map ? d['banner'] : null;
    if (b is! Map || (b['image_url'] ?? '').toString().isEmpty) return null;
    final link = b['link']?.toString();
    return CategoryBanner(imageUrl: '${b['image_url']}', link: (link == null || link.isEmpty) ? null : link);
  }

  // ⭐ Recherche par image — équivalent web productsApi.visualSearch(file, topK).
  //    Upload multipart vers le proxy Django (CLIP+FAISS) : { results, count }.
  //    _parseList lit data['results'] (Product.fromJson ignore le visual_score).
  Future<List<Product>> visualSearch(String imagePath, {int topK = 20, bool medical = false}) async {
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(imagePath),
    });
    final res = await _dio.post(
      '/products/visual-search/',
      queryParameters: {'top_k': topK},
      data: form,
      options: Options(sendTimeout: const Duration(seconds: 30), receiveTimeout: const Duration(seconds: 30)),
    );
    return _parseList(res.data, medical: medical);
  }

  // ⭐ Recherche par URL d'image publique — équivalent web productsApi.visualSearchByUrl.
  //    Sert au bouton « recherche visuelle » des Favoris / Historique (image produit).
  Future<List<Product>> visualSearchByUrl(String imageUrl, {int topK = 20, bool medical = false}) async {
    final res = await _dio.post(
      '/products/visual-search-url/',
      data: {'image_url': imageUrl, 'top_k': topK},
      options: Options(receiveTimeout: const Duration(seconds: 30)),
    );
    return _parseList(res.data, medical: medical);
  }

  /// Menus de GROSHOP : sans « Santé & Médical », qui a son propre espace (comme le site).
  Future<List<Category>> categories() async =>
      (await allCategories()).where((c) => c.slug != medicalRootSlug).toList();

  static const medicalRootSlug = 'sante-medical';

  Future<List<Category>> allCategories() async {
    final data = (await _dio.get('/products/categories/')).data;
    final list = (data is Map) ? (data['results'] ?? []) : (data ?? []);
    if (list is! List) return const [];
    return list.whereType<Map>().map((e) => Category.fromJson(e.cast<String, dynamic>())).toList();
  }

  Future<ProductDetail> detail(String id, {bool force = false}) =>
      _cached('d:$id', () => _detailRaw(id), force: force);

  Future<ProductDetail> _detailRaw(String id) async {
    final r = await _dio.get('/products/$id/');
    return ProductDetail.fromJson((r.data as Map).cast<String, dynamic>());
  }

  Future<List<Product>> similar(String id, {bool force = false}) => _cached('s:$id',
      () async => _parseList((await _dio.get('/products/$id/similar/')).data, medical: null), force: force);
  Future<List<Product>> recommendations(String id, {bool force = false}) => _cached('c:$id',
      () async => _parseList((await _dio.get('/products/$id/recommendations/')).data, medical: null), force: force);

  Future<List<Review>> reviews(String id, {bool force = false}) =>
      _cached('r:$id', () => _reviewsRaw(id), force: force);

  Future<List<Review>> _reviewsRaw(String id) async {
    final data = (await _dio.get('/products/$id/reviews/')).data;
    final list = (data is Map) ? (data['results'] ?? []) : (data ?? []);
    if (list is! List) return const [];
    return list.whereType<Map>().map(Review.fromJson).toList();
  }

  Future<void> addFavorite(String id) => _dio.post('/products/favorites/', data: {'product_id': id});
  Future<void> removeFavorite(String id) => _dio.delete('/products/favorites/$id/');
}

// ── Providers "cache" ──
final recommendedProvider =
    FutureProvider.autoDispose<List<Product>>((ref) => forAccount(ref, () => ref.read(productsApiProvider).recommended()));
final trendingProvider = FutureProvider<List<Product>>((ref) => ref.read(productsApiProvider).trending());
final categoriesProvider = FutureProvider<List<Category>>((ref) => ref.read(productsApiProvider).categories());
/// Produits des fournisseurs du panier (noms courts séparés par « , »), un de chaque à tour de rôle : une seule page.
final cartSuppliersFeedProvider = Provider.autoDispose.family<ProductFeed, String>((ref, slugs) {
  final api = ref.read(productsApiProvider);
  final feed = ProductFeed((_) async {
    final lists = await Future.wait(slugs.split(',').where((s) => s.isNotEmpty).map((s) => api.ofSupplier(s).catchError((_) => <Product>[])));
    return (items: [for (var i = 0; i < 8; i++) for (final l in lists) if (i < l.length) l[i]], hasMore: false);
  });
  ref.onDispose(feed.dispose);
  return feed;
});
/// Produits sans fin d'une catégorie ; `null` = le fil « Pour vous ». Gardés en mémoire : y revenir est instantané.
final categoryFeedProvider = Provider.autoDispose.family<ProductFeed, String?>((ref, catId) {
  keepForAccount(ref);
  final api = ref.read(productsApiProvider);
  final feed = ProductFeed((page) => catId == null ? api.recommendedPage(page: page) : api.categoryPage(catId, page: page));
  ref.onDispose(feed.dispose);
  return feed;
});