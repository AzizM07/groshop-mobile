import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// État de mise à jour de l'app, décidé par le serveur (GET /app/config/).
enum UpdateLevel { none, soft, force }

/// Mise à jour forcée / conseillée.
/// • Le serveur donne `min_build` (en dessous : écran bloquant) et
///   `latest_build` (en dessous : proposition avec « Plus tard »).
/// • Chaque requête envoie le build (header X-App-Version) ; une réponse
///   HTTP 426 du serveur bloque aussi l'app tout de suite.
/// Le « build » est le nombre après le « + » de `version:` dans pubspec.yaml.
class AppUpdate {
  AppUpdate._();

  static const _kDismissed = 'gs_update_dismissed_build';
  static const _recheckEvery = Duration(minutes: 30);

  /// Build de l'app installée (0 si inconnu : jamais bloqué).
  static int build = 0;

  /// Numéro affiché dans les stores (ex. 1.1.7), vide si inconnu.
  static String version = '';
  static String storeUrl = Platform.isIOS
      ? 'https://apps.apple.com/tn/app/groshop/id6846834301'
      : 'https://play.google.com/store/apps/details?id=tn.groshop.groshop';
  static final ValueNotifier<UpdateLevel> level = ValueNotifier(UpdateLevel.none);

  static DateTime? _lastCheck;
  static int _latest = 0;

  /// À appeler dans main() avant runApp (rapide, lecture locale).
  static Future<void> init() async {
    try {
      final info = await PackageInfo.fromPlatform();
      build = int.tryParse(info.buildNumber) ?? 0;
      version = info.version;
    } catch (e) {
      debugPrint('AppUpdate: version inconnue ($e)');
    }
  }

  /// Interroge le serveur. Sans réseau ou en erreur : on ne bloque jamais.
  static Future<void> check(Dio dio, SharedPreferences prefs, {bool force = false}) async {
    if (build <= 0) return;
    final now = DateTime.now();
    if (!force && _lastCheck != null && now.difference(_lastCheck!) < _recheckEvery) return;
    _lastCheck = now;
    try {
      final r = await dio.get('/app/config/',
          options: Options(receiveTimeout: const Duration(seconds: 8)));
      final d = r.data;
      if (r.statusCode != 200 || d is! Map) return;
      final minB = _int(d['min_build']);
      _latest = _int(d['latest_build']);
      final urls = d['store_url'];
      if (urls is Map) {
        final u = '${urls[Platform.isIOS ? 'ios' : 'android'] ?? ''}'.trim();
        if (u.startsWith('https://')) storeUrl = u;
      }
      if (minB > 0 && build < minB) {
        level.value = UpdateLevel.force;
      } else if (_latest > build && (prefs.getInt(_kDismissed) ?? 0) < _latest) {
        level.value = UpdateLevel.soft;
      } else {
        level.value = UpdateLevel.none;
      }
    } catch (_) {
      // hors ligne / serveur indisponible : l'app continue normalement
    }
  }

  /// Le serveur a répondu 426 : cette version n'est plus acceptée.
  static void forceFromServer() {
    if (level.value != UpdateLevel.force) level.value = UpdateLevel.force;
  }

  /// « Plus tard » : on ne repropose pas cette version-là.
  static Future<void> dismissSoft(SharedPreferences prefs) async {
    if (_latest > 0) await prefs.setInt(_kDismissed, _latest);
    level.value = UpdateLevel.none;
  }

  static int _int(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
}
