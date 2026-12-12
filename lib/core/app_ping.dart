import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api/api_client.dart';
import '../data/storage/shared_preferences_provider.dart';

/// Compte les installations et les utilisateurs actifs de l'app (dashboard admin).
/// Un identifiant aléatoire est créé une fois sur l'appareil (aucune donnée personnelle) ;
/// à chaque ouverture de l'app (au plus une fois toutes les 10 min) il est envoyé au serveur.
class AppPing {
  static const _kId = 'gs_install_id';
  static const _kAt = 'gs_ping_at';
  static const _minGapMs = 10 * 60 * 1000;

  static String _newId() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  static Future<void> ping(Dio dio, SharedPreferences prefs) async {
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final last = prefs.getInt(_kAt) ?? 0;
      if (now - last < _minGapMs) return;
      var id = prefs.getString(_kId);
      if (id == null || id.length < 16) {
        id = _newId();
        await prefs.setString(_kId, id);
      }
      await dio.post('/analytics/app-ping/', data: {
        'install_id': id,
        'platform': Platform.isIOS ? 'ios' : 'android',
      });
      await prefs.setInt(_kAt, now); // seulement si l'envoi a réussi
    } catch (_) {
      // sans gravité : on réessaiera à la prochaine ouverture
    }
  }
}

/// À placer au-dessus de l'app : ping au démarrage et quand l'app revient au premier plan.
class AppPingGate extends ConsumerStatefulWidget {
  final Widget child;
  const AppPingGate({super.key, required this.child});

  @override
  ConsumerState<AppPingGate> createState() => _AppPingGateState();
}

class _AppPingGateState extends ConsumerState<AppPingGate> with WidgetsBindingObserver {
  void _ping() => AppPing.ping(ref.read(dioProvider), ref.read(sharedPreferencesProvider));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ping());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _ping();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
