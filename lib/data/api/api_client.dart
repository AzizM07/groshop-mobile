import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config.dart';
import '../storage/cookie_store.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/app_update.dart';

final cookieStoreProvider = Provider<CookieStore>((ref) => CookieStore());

final dioProvider = Provider<Dio>((ref) {
  throw StateError('dioProvider doit être surchargé au démarrage (voir main.dart).');
});

Future<Dio> buildDio(CookieStore store) async {
  await store.init();
  final options = BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 20),
    headers: {'Accept': 'application/json'},
    contentType: 'application/json',
    // Les 4xx NE lèvent PAS d'exception : les API (AccountApi._ok,
    // AuthApi._throwFrom…) lisent le statut elles-mêmes.
    // ⚠️ Conséquence : un 401 arrive dans onResponse, JAMAIS dans onError.
    validateStatus: (s) => s != null && s < 500,
  );

  // Client « brut » : mêmes cookies, SANS l'intercepteur de refresh.
  // Il sert au refresh et au rejeu de la requête. Passer par `dio` lui-même
  // depuis l'intercepteur ferait repasser la réponse dans la file du
  // QueuedInterceptor déjà occupée → blocage.
  final raw = Dio(options)..interceptors.add(SlotCookies(store));
  final renew = _Renew(raw, store);
  store.refresh = renew.call;

  final dio = Dio(options);
  dio.interceptors.add(SlotCookies(store)); // en premier : enregistre les cookies reçus
  dio.interceptors.add(_CsrfRefreshInterceptor(raw, store, renew.call));
  return dio;
}

/// Renouvellement d'une session, compte par compte. Deux demandes en même temps pour le même compte n'en font
/// qu'une : le jeton ne sert qu'une fois, la seconde serait refusée.
class _Renew {
  final Dio _raw;
  final CookieStore _store;
  _Renew(this._raw, this._store);
  final _busy = <String, Future<bool?>>{};
  final _last = <String, DateTime>{};

  /// true = renouvelée, false = refusée par le serveur, null = serveur injoignable.
  Future<bool?> call(String slot) {
    final at = _last[slot];
    // Plusieurs requêtes refusées en même temps : la première a déjà renouvelé.
    if (at != null && DateTime.now().difference(at) < const Duration(seconds: 10)) return Future.value(true);
    return _busy[slot] ??= _run(slot).whenComplete(() {
      _busy.remove(slot); // sans renvoyer la valeur : ce serait s'attendre soi-même
    });
  }

  Future<bool?> _run(String slot) async {
    try {
      final csrf = await _store.read('csrftoken', Uri.parse(AppConfig.apiBaseUrl), slot: slot);
      final r = await _raw.post('/auth/refresh/',
          options: Options(extra: {'slot': slot}, headers: csrf != null ? {'X-CSRFToken': csrf} : null));
      if (r.statusCode == 200) {
        _last[slot] = DateTime.now();
        return true;
      }
      // Trop de demandes : la session est toujours bonne.
      return r.statusCode == 429 ? null : false;
    } catch (_) {
      return null;
    }
  }
}

class _CsrfRefreshInterceptor extends QueuedInterceptor {
  final Dio _raw;
  final CookieStore _store;
  final Future<bool?> Function(String slot) _refresh;
  _CsrfRefreshInterceptor(this._raw, this._store, this._refresh);

  Uri get _base => Uri.parse(AppConfig.apiBaseUrl);
  static const _authFree = ['/auth/login/', '/auth/refresh/', '/auth/register/'];
  bool _isAuthFree(String path) => _authFree.any(path.contains);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final csrf = await _store.read('csrftoken', _base, slot: SlotCookies.of(options));
    if (csrf != null) options.headers['X-CSRFToken'] = csrf;
    options.headers['X-Lang'] = I18n.lang.value;
    if (AppUpdate.build > 0) options.headers['X-App-Version'] = '${AppUpdate.build}';
    options.headers['X-App-Platform'] = Platform.isIOS ? 'ios' : 'android'; // les numéros de build diffèrent
    handler.next(options);
  }

  /// Access token expiré → refresh une seule fois, puis rejeu de la requête.
  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) async {
    // Version de l'app refusée par le serveur → écran « Mettez à jour ».
    if (response.statusCode == 426) AppUpdate.forceFromServer();

    final req = response.requestOptions;
    final eligible = response.statusCode == 401 &&
        !_isAuthFree(req.path) &&
        req.extra['retried'] != true;

    if (!eligible) return handler.next(response);

    final slot = SlotCookies.of(req);
    final ok = await _refresh(slot);
    // Réseau coupé pendant le renouvellement : la session est toujours bonne, on ne déconnecte pas.
    if (ok == null) {
      // Lire le compte sans réseau : c'est une coupure, pas une déconnexion.
      if (req.path.contains('/me/')) {
        return handler.reject(DioException(requestOptions: req, type: DioExceptionType.connectionError), true);
      }
      return handler.next(response);
    }
    if (!ok) {
      // Refresh refusé (refresh token expiré ou révoqué, ex. après un
      // changement de mot de passe sur un autre appareil) → session morte.
      await _store.clear(slot: slot);
      return handler.next(response);
    }

    try {
      final retry = await _raw.fetch(await _retryOptions(req));
      return handler.next(retry);
    } catch (_) {
      return handler.next(response); // on renvoie la 401 d'origine
    }
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // Réseau / timeout / 5xx : rien à rafraîchir.
    handler.next(err);
  }

  /// Copie de la requête pour le rejeu : on retire l'ancien en-tête Cookie
  /// (qui contient l'access token expiré) pour que le CookieManager y mette
  /// les cookies frais du jar, et on relit le CSRF.
  Future<RequestOptions> _retryOptions(RequestOptions req) async {
    final headers = Map<String, dynamic>.of(req.headers)
      ..remove('cookie')
      ..remove('Cookie');
    final csrf = await _store.read('csrftoken', _base, slot: SlotCookies.of(req));
    if (csrf != null) headers['X-CSRFToken'] = csrf;
    return req.copyWith(
      headers: headers,
      extra: {...req.extra, 'retried': true},
    );
  }
}