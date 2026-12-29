import '../../state/account_data.dart';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/supplier_models.dart';
import '../models/product_perf.dart';
import '../models/supplier_profile_models.dart';
import '../models/product.dart';
import 'api_client.dart';

final supplierApiProvider = Provider<SupplierApi>((ref) => SupplierApi(ref.read(dioProvider)));

class SupplierApi {
  final Dio _dio;
  SupplierApi(this._dio);

  // dio peut renvoyer une String (JSON non décodé) — on décode défensivement.
  dynamic _decode(dynamic data) {
    if (data is String) {
      try {
        return jsonDecode(data);
      } catch (_) {
        return null;
      }
    }
    return data;
  }

  List _asList(dynamic data) {
    final d = _decode(data);
    if (d is List) return d;
    if (d is Map) {
      final r = d['results'];
      if (r is List) return r;
    }
    return const [];
  }

  List<Product> _parseProducts(dynamic data) => _asList(data)
      .whereType<Map>()
      .map((e) => Product.fromJson(e.cast<String, dynamic>()))
      .toList();

  // GET /orders/supplier/  → liste des sous-commandes du fournisseur
  Future<List<SubOrder>> orders() async {
    final list = _asList((await _dio.get('/orders/supplier/')).data);
    return list.whereType<Map>().map(SubOrder.fromJson).toList();
  }

  // GET /analytics/supplier/stats/
  Future<SupplierStats> stats({int? days}) async {
    final d = _decode((await _dio.get('/analytics/supplier/stats/', queryParameters: {if (days != null) 'days': days})).data);
    return (d is Map) ? SupplierStats.fromJson(d) : const SupplierStats();
  }

  Map<String, dynamic> _ok(Response r) {
    final d = _decode(r.data);
    if ((r.statusCode ?? 500) >= 300 || d is! Map) throw SupplierApiError('Les chiffres ne se chargent pas.');
    return d.cast<String, dynamic>();
  }

  /// Chiffres de chaque produit sur une période ({period: '30d'} ou {from, to}).
  Future<PerfTable> productTable(PerfPeriod p) async =>
      PerfTable.fromJson(_ok(await _dio.get('/analytics/supplier/products/table/', queryParameters: p.query)));

  /// Fiche d'un produit : chiffres, note, conseils, caractéristiques.
  Future<Map<String, dynamic>> productSheet(String id, PerfPeriod p) async =>
      _ok(await _dio.get('/analytics/supplier/products/$id/sheet/', queryParameters: p.query));

  /// Qui a vu la boutique et ses produits (30 jours).
  Future<Map<String, dynamic>> visitors(Map<String, dynamic> query) async =>
      _ok(await _dio.get('/analytics/supplier/visitors/', queryParameters: query));

  Future<Map<String, dynamic>> visitorDetail(String key) async =>
      _ok(await _dio.get('/analytics/supplier/visitors/detail/', queryParameters: {'k': key, 'days': 30}));

  /// Notes de l'équipe pas encore traitées.
  Future<List<ProductNote>> productNotes() async {
    final d = _ok(await _dio.get('/products/mine/notes/'));
    return [for (final m in (d['results'] is List ? d['results'] as List : const []).whereType<Map>()) ProductNote.fromJson(m)];
  }

  /// Répondre à une note de l'équipe.
  Future<void> answerNote(String id, String message) async =>
      _ok(await _dio.post('/products/mine/$id/review/ack/', data: {'message': message}));

  // GET /analytics/supplier/active-users/
  Future<ActiveUsers> activeUsers() async {
    final d = _decode((await _dio.get('/analytics/supplier/active-users/')).data);
    return (d is Map) ? ActiveUsers.fromJson(d) : const ActiveUsers();
  }

  // GET /analytics/supplier/regions/  → { by_region: [...] }
  Future<List<RegionStat>> regions() async {
    final d = _decode((await _dio.get('/analytics/supplier/regions/')).data);
    final list = (d is Map) ? (d['by_region'] ?? const []) : const [];
    return (list is List) ? list.whereType<Map>().map(RegionStat.fromJson).toList() : const [];
  }

  // GET /products/mine/  → produits du fournisseur (statut uniquement ici)
  Future<List<MyProduct>> myProducts() async {
    final list = _asList((await _dio.get('/products/mine/')).data);
    return list.whereType<Map>().map(MyProduct.fromJson).toList();
  }

  // GET /auth/supplier/me/  → profil fournisseur (Réglages)
  Future<SupplierProfileInfo?> profile() async {
    final d = _decode((await _dio.get('/auth/supplier/me/')).data);
    return (d is Map) ? SupplierProfileInfo.fromJson(d) : null;
  }

  // PATCH /orders/supplier/{id}/  { status } — changement de statut
  Future<void> updateOrderStatus(String id, String status) =>
      _dio.patch('/orders/supplier/$id/', data: {'status': status});

  // ══════════════════ Actions fournisseur (mêmes appels que le site) ══════════════════

  /// Le client Dio laisse passer les 4xx : on les transforme ici en erreur
  /// lisible ([SupplierApiError]) pour que l'écran affiche le message du serveur.
  Response _check(Response r, String fallback) {
    final code = r.statusCode ?? 0;
    if (code >= 200 && code < 300) return r;
    throw SupplierApiError(_messageOf(_decode(r.data)) ?? fallback, code);
  }

  static String? _messageOf(dynamic d) {
    if (d is! Map) return null;
    for (final k in ['error', 'detail', 'message', 'non_field_errors']) {
      final v = d[k];
      if (v is String && v.isNotEmpty) return v;
      if (v is List && v.isNotEmpty) return '${v.first}';
    }
    for (final v in d.values) {
      if (v is List && v.isNotEmpty) return '${v.first}';
      if (v is String && v.isNotEmpty) return v;
    }
    return null;
  }

  // PATCH /products/{id}/ { in_stock } — bascule En stock ↔ Épuisé
  Future<void> setInStock(String productId, bool inStock) async {
    _check(await _dio.patch('/products/$productId/', data: {'in_stock': inStock}),
        'Pas enregistré, réessayez.');
  }

  // DELETE /products/{id}/ — refusé (409) si le produit figure dans une commande
  Future<void> deleteProduct(String productId) async {
    _check(await _dio.delete('/products/$productId/'), 'Suppression impossible.');
  }

  // PATCH /orders/supplier/{id}/ { status, ...extra } avec contrôle d'erreur
  Future<void> setOrderStatus(String id, String status, {Map<String, dynamic> extra = const {}}) async {
    _check(await _dio.patch('/orders/supplier/$id/', data: {'status': status, ...extra}),
        'Statut non modifié.');
  }

  // GET /products/mine/export/link/ → chemin signé (10 min) du fichier Excel du catalogue
  Future<String> exportLink() async {
    final r = _check(await _dio.get('/products/mine/export/link/'), 'Export impossible. Réessayez.');
    final d = _decode(r.data);
    final path = (d is Map) ? _s(d['path']) : '';
    if (path.isEmpty) throw const SupplierApiError('Export impossible. Réessayez.');
    return path;
  }

  // ══════════════════ Formulaire produit ══════════════════

  // Forfait livraison de la boutique (store.shipping_policy == 'flat_order'), sinon null.
  Future<({double flat, double? freeOver})?> storeForfait() async {
    final d = _decode((await _dio.get('/auth/supplier/me/')).data);
    final st = (d is Map && d['store'] is Map) ? d['store'] as Map : null;
    if (st == null || st['shipping_policy'] != 'flat_order') return null;
    double? n(dynamic v) => v == null ? null : double.tryParse('$v');
    return (flat: n(st['shipping_flat_tnd']) ?? 0, freeOver: n(st['shipping_free_over_tnd']));
  }

  // Remplissage IA : POST /ai-fill/ puis GET /ai-fill/<job_id>/ (toutes les 2 s).
  Future<Map<String, dynamic>> aiFillStart(Map<String, dynamic> body) async {
    final r = _check(await _dio.post('/ai-fill/', data: body), "Le remplissage n'a pas abouti.");
    final d = _decode(r.data);
    return (d is Map) ? d.cast<String, dynamic>() : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> aiFillJob(String jobId) async {
    final r = _check(await _dio.get('/ai-fill/$jobId/'), "Le remplissage n'a pas abouti.");
    final d = _decode(r.data);
    return (d is Map) ? d.cast<String, dynamic>() : <String, dynamic>{};
  }

  // ══════════════════ Expédition (transporteurs) ══════════════════

  // GET /delivery/carrier-configs/ → transporteurs configurés par le fournisseur
  Future<List<Map<String, dynamic>>> carrierConfigs() async {
    final r = await _dio.get('/delivery/carrier-configs/');
    return _asList(r.data).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  // GET /delivery/carriers/ → catalogue { code, label }
  Future<List<Map<String, dynamic>>> carriers() async {
    final r = await _dio.get('/delivery/carriers/');
    return _asList(r.data).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  // POST /delivery/shipments/ — crée l'envoi chez le transporteur
  Future<void> createShipment({
    required String orderId,
    required String carrierCode,
    required String service,
    required double codAmountTnd,
    required double weightKg,
  }) async {
    _check(
      await _dio.post('/delivery/shipments/', data: {
        'order': orderId,
        'carrier_code': carrierCode,
        'service': service,
        'cod_amount_tnd': codAmountTnd,
        'parcels': [
          {'weight': weightKg}
        ],
        'destination': <String, dynamic>{},
        'origin': <String, dynamic>{},
      }),
      "Création de l'expédition échouée.",
    );
  }

  // ══════════════════ Dossier de vérification ══════════════════

  // GET /auth/supplier/verification/ → champs + statut (status, submitted, rejection_reason…)
  Future<Map<String, dynamic>> verification() async {
    final r = _check(await _dio.get('/auth/supplier/verification/'), 'Impossible de charger votre dossier.');
    final d = _decode(r.data);
    return (d is Map) ? d.cast<String, dynamic>() : <String, dynamic>{};
  }

  // POST /auth/supplier/verification/ — submit: true → envoie le dossier à l'équipe.
  // Erreurs de champ (400) : SupplierFieldErrors { champ: message }.
  Future<Map<String, dynamic>> saveVerification(Map<String, dynamic> data) async {
    final r = await _dio.post('/auth/supplier/verification/', data: data);
    final code = r.statusCode ?? 0;
    final d = _decode(r.data);
    if (code >= 200 && code < 300) return (d is Map) ? d.cast<String, dynamic>() : <String, dynamic>{};
    if (code == 400 && d is Map) {
      final fields = <String, String>{};
      d.forEach((k, v) {
        if (v is List && v.isNotEmpty) fields['$k'] = '${v.first}';
        if (v is String && v.isNotEmpty) fields['$k'] = v;
      });
      throw SupplierFieldErrors(fields, _messageOf(d) ?? 'Vérifiez les champs.');
    }
    throw SupplierApiError(_messageOf(d) ?? 'Une erreur est survenue. Réessayez.', code);
  }

  // POST /auth/upload-document/ (multipart 'file') → URL privée du document
  Future<String> uploadDocument(List<int> bytes, String filename) async {
    final form = FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)});
    final r = _check(
      await _dio.post('/auth/upload-document/', data: form,
          options: Options(sendTimeout: const Duration(minutes: 2), receiveTimeout: const Duration(minutes: 2))),
      "Échec de l'envoi du fichier.",
    );
    final d = _decode(r.data);
    final url = (d is Map) ? _s(d['url']) : '';
    if (url.isEmpty) throw const SupplierApiError("Échec de l'envoi du fichier.");
    return url;
  }

  // ══════════════════ Vitrine PUBLIQUE (par slug) ══════════════════

  // GET /auth/suppliers/{slug}/  → profil public + store + reviews
  Future<SupplierProfile?> publicProfile(String slug) async {
    final d = _decode((await _dio.get('/auth/suppliers/$slug/')).data);
    return (d is Map) ? SupplierProfile.fromJson(d.cast<String, dynamic>()) : null;
  }

  // GET /auth/suppliers/{slug}/products/?page_size=..  → produits publics
  Future<List<Product>> publicProducts(String slug, {int pageSize = 12}) async {
    final r = await _dio.get('/auth/suppliers/$slug/products/',
        queryParameters: {'page_size': pageSize});
    return _parseProducts(r.data);
  }

  // POST /messaging/start/{slug}/  → démarre/rejoint la conversation, renvoie son id
  Future<String?> startConversation(String slug, {String? productId}) async {
    final d = _decode((await _dio.post('/messaging/start/$slug/',
            data: {'product_id': productId}))
        .data);
    if (d is Map) return _s(d['id'] ?? d['conversation_id']);
    return null;
  }

  String _s(dynamic v) => (v == null) ? '' : v.toString();
}

// ── Providers (cache) — dashboard ──
final supplierOrdersProvider =
    FutureProvider.autoDispose<List<SubOrder>>((ref) => forAccount(ref, () => ref.read(supplierApiProvider).orders()));
final supplierStatsProvider =
    FutureProvider.autoDispose<SupplierStats>((ref) => forAccount(ref, () => ref.read(supplierApiProvider).stats()));
/// 180 jours : assez pour comparer 90 jours avec les 90 d'avant (accueil).
final supplierLongStatsProvider =
    FutureProvider.autoDispose<SupplierStats>((ref) => forAccount(ref, () => ref.read(supplierApiProvider).stats(days: 180)));
final productNotesProvider =
    FutureProvider.autoDispose<List<ProductNote>>((ref) => forAccount(ref, () => ref.read(supplierApiProvider).productNotes()));
final productTableProvider = FutureProvider.autoDispose.family<PerfTable, PerfPeriod>(
    (ref, p) => forAccount(ref, () => ref.read(supplierApiProvider).productTable(p)));
final productSheetProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, (String, PerfPeriod)>(
    (ref, k) => ref.read(supplierApiProvider).productSheet(k.$1, k.$2));
final supplierMyProductsProvider =
    FutureProvider.autoDispose<List<MyProduct>>((ref) => forAccount(ref, () => ref.read(supplierApiProvider).myProducts()));
final supplierProfileProvider =
    FutureProvider.autoDispose<SupplierProfileInfo?>((ref) => forAccount(ref, () => ref.read(supplierApiProvider).profile()));
final supplierActiveUsersProvider =
    FutureProvider.autoDispose<ActiveUsers>((ref) => forAccount(ref, () => ref.read(supplierApiProvider).activeUsers()));
final supplierRegionsProvider =
    FutureProvider.autoDispose<List<RegionStat>>((ref) => forAccount(ref, () => ref.read(supplierApiProvider).regions()));

// ── Providers (cache) — vitrine publique ──
final supplierPublicProfileProvider =
    FutureProvider.family<SupplierProfile?, String>((ref, slug) =>
        ref.read(supplierApiProvider).publicProfile(slug));
final supplierPublicProductsProvider =
    FutureProvider.family<List<Product>, String>((ref, slug) =>
        ref.read(supplierApiProvider).publicProducts(slug, pageSize: 12));

/// Erreur renvoyée par le serveur (message prêt à afficher).
class SupplierApiError implements Exception {
  final String message;
  final int status;
  const SupplierApiError(this.message, [this.status = 0]);
  @override
  String toString() => message;
}

/// Erreurs par champ (formulaire) renvoyées par le serveur.
class SupplierFieldErrors implements Exception {
  final Map<String, String> fields;
  final String message;
  const SupplierFieldErrors(this.fields, this.message);
  @override
  String toString() => message;
}
