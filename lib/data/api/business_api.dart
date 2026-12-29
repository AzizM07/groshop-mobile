// lib/data/api/business_api.dart — GROSHOP
// BUSINESS_API_V1 : vérification du compte pro d'un acheteur (comme le site,
// lib/api.js → business). GET / PATCH /auth/business/.
// Statut : none | pending | verified | rejected.
import '../../state/account_data.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/auth_provider.dart';
import '../models/product.dart';
import 'account_api.dart';
import 'api_client.dart';


final businessApiProvider = Provider<BusinessApi>((ref) => BusinessApi(ref.read(dioProvider)));

/// Statut pro du compte connecté (null : visiteur, fournisseur ou pas encore chargé).
/// `ref.invalidate(proStatusProvider)` après un envoi pour le relire.
final proStatusProvider = FutureProvider.autoDispose<String?>((ref) async {
  keepForAccount(ref);
  final key = ref.watch(authProvider.select((a) {
    final u = a.valueOrNull?.user;
    return u == null ? null : '${u.id}|${u.role}';
  }));
  if (key == null || key.endsWith('|supplier')) return null;
  try {
    final d = await ref.read(businessApiProvider).get();
    final s = '${d['business_status'] ?? ''}';
    return s.isEmpty ? 'none' : s;
  } catch (_) {
    return null;
  }
});

class BusinessApi {
  final Dio _dio;
  BusinessApi(this._dio);

  static Response<T> _ok<T>(Response<T> r) {
    final code = r.statusCode ?? 0;
    if (code >= 200 && code < 300) return r;
    throw DioException(
      requestOptions: r.requestOptions,
      response: r,
      type: DioExceptionType.badResponse,
      message: AccountApi.messageOf(r.data) ?? 'Erreur $code',
    );
  }

  static Map<String, dynamic> _map(dynamic d) => d is Map ? d.cast<String, dynamic>() : <String, dynamic>{};

  Future<Map<String, dynamic>> get() async => _map(_ok(await _dio.get('/auth/business/')).data);

  /// Envoie le dossier. [bytes]/[filename] : extrait RNE ou patente (facultatif
  /// si un document a déjà été envoyé).
  Future<Map<String, dynamic>> submit({
    required String name,
    required String rne,
    String patente = '',
    List<int>? bytes,
    String? filename,
  }) async {
    final fields = <String, dynamic>{
      'business_name': name,
      'business_rne': rne,
      if (patente.isNotEmpty) 'business_patente': patente,
    };
    final Object data = (bytes != null && filename != null)
        ? FormData.fromMap({...fields, 'business_document': MultipartFile.fromBytes(bytes, filename: filename)})
        : fields;
    final r = await _dio.patch('/auth/business/', data: data,
        options: Options(sendTimeout: const Duration(minutes: 2), receiveTimeout: const Duration(minutes: 2)));
    return _map(_ok(r).data);
  }

  /// Produits d'une boutique (Espace revendeurs) : `/products/?supplier=<slug>`.
  /// Le serveur masque les prix (price_locked) si le compte n'est pas vérifié.
  Future<({List<Product> items, int total})> shopProducts(String slug, {int limit = 12, int offset = 0}) async {
    final d = _ok(await _dio.get('/products/', queryParameters: {'supplier': slug, 'limit': limit, 'offset': offset})).data;
    final list = d is Map ? (d['results'] ?? const []) : (d ?? const []);
    final items = list is List
        ? list.whereType<Map>().map((e) => Product.fromJson(e.cast<String, dynamic>())).toList()
        : <Product>[];
    final total = d is Map ? int.tryParse('${d['total'] ?? d['count'] ?? ''}') ?? items.length : items.length;
    return (items: items, total: total);
  }
}
