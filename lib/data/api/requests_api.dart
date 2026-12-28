import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'analytics_api.dart';
import 'api_client.dart';

typedef Json = Map<String, dynamic>;

final requestsApiProvider = Provider<RequestsApi>((ref) => RequestsApi(ref.read(dioProvider)));

/// Refus du serveur : [code] sert à choisir le message, [message] est celui du serveur.
class WantedError implements Exception {
  final int status;
  final String code, message;
  const WantedError(this.status, this.code, this.message);
}

/// « Je cherche » : demandes des acheteurs, prix des fournisseurs (back : sourcing/).
class RequestsApi {
  final Dio _dio;
  RequestsApi(this._dio);

  static dynamic _ok(Response r) {
    final s = r.statusCode ?? 500;
    if (s < 300) return r.data;
    final d = r.data;
    throw WantedError(s, d is Map ? '${d['code'] ?? ''}' : '', d is Map ? '${d['error'] ?? d['detail'] ?? ''}' : '');
  }

  static Json _map(dynamic d) => d is Map ? d.cast<String, dynamic>() : <String, dynamic>{};

  Future<({List<Json> rows, int total})> feed({bool mine = false, int offset = 0}) async {
    final d = _map(_ok(await _dio.get('/requests/',
        queryParameters: {'filter': mine ? 'mine' : '', 'offset': offset, 'tokens': await WantedStore.tokensParam()})));
    final l = d['results'];
    return (
      rows: l is List ? l.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : const <Json>[],
      total: d['total'] is num ? (d['total'] as num).toInt() : 0,
    );
  }

  Future<Json> get(String id) async =>
      _map(_ok(await _dio.get('/requests/$id/', queryParameters: {'tokens': await WantedStore.tokensParam()})));

  Future<Json> publish(Json fields, {Uint8List? photo}) async {
    final r = _map(_ok(await _dio.post('/requests/publish/', data: _form(fields, photo), options: _slow)));
    if (r['token'] != null) await WantedStore.rememberRequest('${r['token']}');
    return r;
  }

  Future<void> close(String id) async =>
      _ok(await _dio.delete('/requests/$id/', queryParameters: {'tokens': await WantedStore.tokensParam()}));

  Future<String> byLink(String token) async => '${_map(_ok(await _dio.get('/requests/mine/', queryParameters: {'token': token})))['id']}';

  Future<Json> answer(String id, Json fields, {Uint8List? photo}) async =>
      _map(_ok(await _dio.post('/requests/$id/offers/', data: _form(fields, photo), options: _slow)));

  Future<void> confirm(String token, {String? code}) async => _ok(await _dio
      .post('/requests/offers/confirm/', data: {'token': token, if (code != null) 'code': code else 'resend': true}));

  Future<Json> follow(String token) async => _map(_ok(await _dio.get('/requests/offers/follow/', queryParameters: {'token': token})));

  Future<Json> accept(String offerId, String addressId) async =>
      _map(_ok(await _dio.post('/requests/offers/$offerId/accept/', data: {'address_id': addressId})));

  Future<void> cancelOffer(String offerId) async => _ok(await _dio.post('/requests/offers/$offerId/cancel/'));

  /// Il vient de se connecter : ses demandes et ses prix envoyés sans compte passent sur son compte.
  Future<void> claimAll({required bool supplier}) async {
    for (final t in await WantedStore.tokens()) {
      if (await _claim('/requests/mine/', t)) await WantedStore.forgetRequest(t);
    }
    if (!supplier) return;
    for (final o in await WantedStore.offers()) {
      if (await _claim('/requests/offers/claim/', o.$1)) await WantedStore.forgetOffer(o.$1);
    }
  }

  Future<bool> _claim(String path, String token) async {
    try {
      _ok(await _dio.post(path, data: {'token': token}));
      return true;
    } on WantedError catch (e) {
      return e.status == 404 || e.status == 409;
    } catch (_) {
      return false;
    }
  }

  /// Suivi de l'admin (section « Je cherche ») : jamais bloquant.
  void track(String kind, [String? requestId]) {
    _dio
        .post('/requests/track/', data: {'kind': kind, 'request': requestId, 'session_id': AnalyticsApi.sessionId})
        .then((_) {}, onError: (_) {});
  }

  static final _slow = Options(sendTimeout: const Duration(seconds: 45), receiveTimeout: const Duration(seconds: 45));

  static FormData _form(Json fields, Uint8List? photo) => FormData.fromMap({
        for (final e in fields.entries) e.key: '${e.value}',
        if (photo != null) 'photo': MultipartFile.fromBytes(photo, filename: 'photo.jpg'),
      });
}

/// Liens secrets des demandes et des prix envoyés SANS compte (gardés sur ce téléphone).
class WantedStore {
  WantedStore._();
  static const _mine = 'wanted_mine', _offers = 'wanted_offers';

  static Future<List<String>> _read(String k) async => (await SharedPreferences.getInstance()).getStringList(k) ?? const [];
  static Future<void> _write(String k, Iterable<String> v) async =>
      (await SharedPreferences.getInstance()).setStringList(k, v.take(20).toList());

  static Future<List<String>> tokens() => _read(_mine);
  static Future<String> tokensParam() async => (await tokens()).join(',');
  static Future<void> rememberRequest(String t) async => _write(_mine, {t, ...await tokens()});
  static Future<void> forgetRequest(String t) async => _write(_mine, (await tokens()).where((x) => x != t));

  /// (lien secret, demande)
  static Future<List<(String, String)>> offers() async => [
        for (final s in await _read(_offers))
          if (s.contains('|')) (s.split('|')[0], s.split('|')[1]),
      ];
  static Future<void> rememberOffer(String token, String requestId) async =>
      _write(_offers, {'$token|$requestId', for (final o in await offers()) if (o.$2 != requestId) '${o.$1}|${o.$2}'});
  static Future<void> forgetOffer(String token) async =>
      _write(_offers, [for (final o in await offers()) if (o.$1 != token) '${o.$1}|${o.$2}']);
}
