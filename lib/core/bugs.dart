import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_ping.dart';
import 'app_update.dart';

/// Envoie à l'admin (Publicités → Bugs) les erreurs que rencontrent les vrais utilisateurs (BUGS_V1).
/// Rien ne s'affiche dans l'app, rien de personnel n'est envoyé, et un envoi raté repart à la prochaine ouverture.
/// Une app qui se ferme d'un coup (plantage du téléphone) n'est pas vue ici : Play Console et App Store Connect.
class Bugs {
  Bugs._();

  static const _kWaiting = 'gs_bugs';
  static const _max = 10; // par ouverture de l'app
  static final _seen = <String>{};
  static final _early = <Map<String, Object>>[]; // arrivés avant start()
  static Dio? _dio;
  static SharedPreferences? _prefs;
  static String Function()? _page;
  static bool _busy = false;

  /// Au tout début de main(). Les réactions habituelles de Flutter sont gardées.
  static void watch() {
    if (!kReleaseMode) return;
    final before = FlutterError.onError;
    FlutterError.onError = (d) {
      before?.call(d);
      if (!d.silent && d.library != 'image resource service') add(d.exception, d.stack, page: d.library == 'widgets library');
    };
    final platform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (e, st) {
      add(e, st);
      return platform?.call(e, st) ?? false;
    };
  }

  /// Dès que l'app sait parler au serveur.
  static void start(Dio dio, SharedPreferences prefs, String Function() page) {
    if (!kReleaseMode) return;
    _dio = dio;
    _prefs = prefs;
    _page = page;
    final early = [..._early];
    _early.clear();
    for (final b in early) {
      _keep({...b, 'version': AppUpdate.version, 'build': AppUpdate.build}); // pas encore connus à ce moment-là
    }
    Timer(const Duration(seconds: 6), _send); // après le premier écran
  }

  /// [page] : un écran n'a pas pu s'afficher.
  static void add(Object error, StackTrace? stack, {bool page = false}) {
    try {
      if (_seen.length >= _max || _network(error)) return;
      final type = error.runtimeType.toString();
      final text = '$error'.trim();
      final message = _cut(text.isEmpty ? type : text, 300);
      if (!_seen.add(message)) return;
      final bug = <String, Object>{
        'kind': page ? 'page' : 'code',
        'message': message,
        'stack': _cut('${stack ?? ''}', 3000),
        'page': _where(),
        'version': AppUpdate.version,
        'build': AppUpdate.build,
      };
      if (_prefs == null) {
        _early.add(bug);
        return;
      }
      _keep(bug);
      _send();
    } catch (_) {
      // signaler un bug ne doit jamais en créer un
    }
  }

  static String _cut(String s, int n) => s.length > n ? s.substring(0, n) : s;

  /// Coupure de réseau ou serveur occupé : pas un bug de l'app.
  static bool _network(Object e) =>
      e is DioException || e is SocketException || e is HttpException || e is TimeoutException || e is HandshakeException || e is WebSocketException;

  static String _where() {
    try {
      return _page?.call() ?? '';
    } catch (_) {
      return '';
    }
  }

  static void _keep(Map<String, Object> bug) {
    final all = [...?_prefs!.getStringList(_kWaiting), jsonEncode(bug)];
    _prefs!.setStringList(_kWaiting, all.length > _max ? all.sublist(all.length - _max) : all);
  }

  static Future<void> _send() async {
    final dio = _dio, prefs = _prefs;
    if (_busy || dio == null || prefs == null) return;
    _busy = true;
    try {
      final device = await AppPing.deviceId(prefs);
      while (true) {
        final all = prefs.getStringList(_kWaiting) ?? const <String>[];
        if (all.isEmpty) break;
        final bug = jsonDecode(all.first) as Map<String, dynamic>;
        // gardé par une ancienne version de l'app : il serait compté sur la nouvelle
        if (bug['build'] == AppUpdate.build) {
          await dio.post('/analytics/bug/', data: {...bug, 'platform': Platform.isIOS ? 'ios' : 'android', 'device': device});
        }
        final rest = prefs.getStringList(_kWaiting) ?? const <String>[];
        await prefs.setStringList(_kWaiting, rest.isEmpty ? const <String>[] : rest.sublist(1));
      }
    } catch (_) {
      // hors ligne : ils partiront à la prochaine ouverture
    } finally {
      _busy = false;
    }
  }
}
