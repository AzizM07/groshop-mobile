import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/cart.dart';
import 'api_client.dart';
import 'analytics_api.dart';

final cartApiProvider = Provider<CartApi>((ref) => CartApi(ref.read(dioProvider)));

class CartApi {
  final Dio _dio;
  CartApi(this._dio);

  List<CartItem> _parse(dynamic data) {
    final list = (data is Map) ? (data['items'] ?? data['results'] ?? []) : (data ?? []);
    if (list is! List) return const [];
    return list.whereType<Map>().map((e) => CartItem.fromJson(e.cast<String, dynamic>())).toList();
  }

  Future<List<CartItem>> list() async {
    final r = await _dio.get('/cart/');
    // Dio ne lève pas d'erreur sous 500 : sans ce test, un 4xx viderait le panier à l'écran.
    if ((r.statusCode ?? 500) >= 300) throw Exception('cart ${r.statusCode}');
    return _parse(r.data);
  }

  /// [variantIds] = TOUTES les variantes choisies (couleur + taille…) ;
  /// [variantId] = ancien paramètre (une seule), gardé pour compatibilité.
  Future<bool> add(String productId, int quantity, {String? variantId, List<String>? variantIds}) async {
    final r = await _dio.post('/cart/', data: {
      'product_id': productId,
      'session_id': AnalyticsApi.sessionId, // suivi : relie l'ajout à la visite
      'quantity': quantity,
      'variant_id': variantId,
      if (variantIds != null && variantIds.isNotEmpty) 'variant_ids': variantIds,
    });
    return r.statusCode == 200 || r.statusCode == 201;
  }

  Future<void> updateQty(String itemId, int quantity) async {
    final r = await _dio.patch('/cart/$itemId/', data: {'quantity': quantity});
    if ((r.statusCode ?? 500) >= 300) throw Exception('cart ${r.statusCode}');
  }
  Future<void> remove(String itemId) => _dio.delete('/cart/$itemId/');
  Future<void> clear() => _dio.delete('/cart/clear/');

  /// Au login : le panier invité (cookie) est fusionné dans celui du compte.
  Future<void> merge() => _dio.post('/cart/merge/');
}