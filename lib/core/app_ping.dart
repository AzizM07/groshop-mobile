import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api/analytics_api.dart';
import '../data/api/api_client.dart';
import '../data/storage/shared_preferences_provider.dart';
import 'app_update.dart';
import 'i18n/i18n.dart';

/// Compte les installations, les utilisateurs actifs et le temps passé dans l'app (admin, page « Application »).
/// Un identifiant aléatoire est créé une fois sur l'appareil (aucune donnée personnelle).
/// Il est envoyé à l'ouverture, puis toutes les 2 min tant que l'app est à l'écran, et quand on la quitte,
/// avec le temps passé depuis le dernier envoi réussi.
class AppPing {
  static const _kId = 'gs_install_id';
  static const _kSec = 'gs_ping_seconds'; // temps pas encore reçu par le serveur
  static bool _busy = false;

  static String _newId() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// Numéro au hasard de ce téléphone, créé une seule fois.
  static Future<String> deviceId(SharedPreferences prefs) async {
    var id = prefs.getString(_kId);
    if (id == null || id.length < 16) {
      id = _newId();
      await prefs.setString(_kId, id);
    }
    return id;
  }

  static Future<void> ping(Dio dio, SharedPreferences prefs, {int seconds = 0}) async {
    if (seconds > 0) prefs.setInt(_kSec, (prefs.getInt(_kSec) ?? 0) + seconds);
    if (_busy) return; // un envoi est déjà en cours : ce temps partira avec le suivant
    _busy = true;
    try {
      final id = await deviceId(prefs);
      final sent = min(prefs.getInt(_kSec) ?? 0, 3600);
      await dio.post('/analytics/app-ping/', data: {
        'install_id': id,
        'platform': Platform.isIOS ? 'ios' : 'android',
        'app_version': AppUpdate.version,
        'seconds': sent,
        'session_id': AnalyticsApi.sessionId,
        // iPhone : « Version 17.1 (Build …) ». Android ne donne qu'un code interne, inutile.
        'os': Platform.isIOS ? Platform.operatingSystemVersion.split('(').first.trim() : '',
        'lang': I18n.lang.value,
      });
      await prefs.setInt(_kSec, max(0, (prefs.getInt(_kSec) ?? 0) - sent)); // seulement si l'envoi a réussi
    } catch (_) {
      // sans gravité : on réessaiera au prochain envoi
    } finally {
      _busy = false;
    }
  }
}

/// À placer au-dessus de l'app : compte tant que l'app est au premier plan.
class AppPingGate extends ConsumerStatefulWidget {
  final Widget child;
  const AppPingGate({super.key, required this.child});

  @override
  ConsumerState<AppPingGate> createState() => _AppPingGateState();
}

class _AppPingGateState extends ConsumerState<AppPingGate> with WidgetsBindingObserver {
  static const _every = Duration(minutes: 2);
  final _watch = Stopwatch();
  Timer? _timer;

  void _send() {
    // au plus un peu plus que l'intervalle : un téléphone endormi ne gonfle pas le temps
    final s = min(_watch.elapsed.inSeconds, _every.inSeconds + 30);
    _watch.reset();
    AppPing.ping(ref.read(dioProvider), ref.read(sharedPreferencesProvider), seconds: s);
  }

  void _start() {
    if (_timer != null) return;
    _watch
      ..reset()
      ..start();
    _timer = Timer.periodic(_every, (_) => _send());
    _send();
  }

  void _stop() {
    if (_timer == null) return;
    _timer!.cancel();
    _timer = null;
    _watch.stop();
    _send();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _start();
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) _stop();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
