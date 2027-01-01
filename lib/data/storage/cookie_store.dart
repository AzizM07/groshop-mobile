import 'dart:io';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cookies de connexion (access_token / refresh_token / csrftoken), gardés après la fermeture de l'app.
///
/// Un « casier » par compte : changer de compte = changer de casier, sans mot de passe.
/// Chaque requête garde le casier avec lequel elle est partie (`extra['slot']`) : une réponse en retard
/// ne peut jamais mélanger deux comptes.
class CookieStore {
  static const _kSlot = 'account_slot';

  late final SharedPreferences _prefs;
  late final String _root;
  final _jars = <String, PersistCookieJar>{};
  final _managers = <String, CookieManager>{};
  bool _ready = false;

  /// Casier du compte ouvert ('' = le premier, celui d'avant le multi-comptes).
  String slot = '';

  /// Casier d'un compte en cours d'ajout ; le compte ouvert n'est pas touché tant que ça n'a pas réussi.
  String? adding;

  /// Où ranger une nouvelle connexion.
  String get loginSlot => adding ?? slot;

  /// Renouvelle la session d'un casier (branché par buildDio). true = ok, false = refusée, null = réseau.
  late Future<bool?> Function(String slot) refresh;

  Future<void> init() async {
    if (_ready) return;
    final dir = await getApplicationSupportDirectory();
    _prefs = await SharedPreferences.getInstance();
    _root = dir.path;
    slot = _prefs.getString(_kSlot) ?? '';
    _ready = true;
  }

  String _dir(String s) => s.isEmpty ? '$_root/.cookies/' : '$_root/.cookies_$s/';

  PersistCookieJar jarOf(String s) =>
      _jars[s] ??= PersistCookieJar(ignoreExpires: false, storage: FileStorage(_dir(s)));

  CookieManager managerOf(String s) => _managers[s] ??= CookieManager(jarOf(s));

  Future<String?> read(String name, Uri uri, {String? slot}) async {
    for (final c in await jarOf(slot ?? this.slot).loadForRequest(uri)) {
      if (c.name == name) return c.value;
    }
    return null;
  }

  Future<bool> hasSession(Uri uri, {String? slot}) async =>
      (await jarOf(slot ?? this.slot).loadForRequest(uri)).any((c) => c.name == 'access_token' || c.name == 'refresh_token');

  Future<void> clear({String? slot}) => jarOf(slot ?? this.slot).deleteAll();

  Future<void> open(String s) async {
    slot = s;
    await _prefs.setString(_kSlot, s);
  }

  /// Le panier d'un visiteur (cookie gs_guest_id) suit la personne quand elle ouvre un de ses comptes.
  Future<void> copyGuest(Uri uri, String from, String to) async {
    try {
      final c = (await jarOf(from).loadForRequest(uri)).where((c) => c.name == 'gs_guest_id').toList();
      if (c.isNotEmpty) await jarOf(to).saveFromResponse(uri, c);
    } catch (_) {}
  }

  int _n = 0;
  String newSlot() => '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_n++}';

  /// Prépare un casier vide pour ajouter un compte.
  String beginAdd() => adding = newSlot();

  /// Ajout abandonné (seulement si c'est bien celui-là qui est en cours).
  void cancelAdd(String s) {
    if (adding != s) return;
    adding = null;
    drop(s);
  }

  /// Oublie un casier et ses cookies.
  Future<void> drop(String s) async {
    try {
      await jarOf(s).deleteAll();
      if (s.isNotEmpty) {
        final d = Directory(_dir(s));
        if (await d.exists()) await d.delete(recursive: true);
      }
    } catch (_) {}
    _jars.remove(s);
    _managers.remove(s);
  }
}

/// Met les cookies du bon compte sur chaque requête, et range ceux de la réponse au même endroit.
class SlotCookies extends Interceptor {
  final CookieStore _store;
  SlotCookies(this._store);

  static String of(RequestOptions o) => (o.extra['slot'] as String?) ?? '';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra['slot'] ??= _store.slot;
    _store.managerOf(of(options)).onRequest(options, handler);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) =>
      _store.managerOf(of(response.requestOptions)).onResponse(response, handler);

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) =>
      _store.managerOf(of(err.requestOptions)).onError(err, handler);
}
