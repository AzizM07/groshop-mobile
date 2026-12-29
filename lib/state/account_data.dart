import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Vrai pendant l'instant où l'on passe d'un compte à l'autre : toutes les pages sont fermées, puis rouvertes
/// à neuf avec le nouveau compte (voir app.dart).
final accountChanging = ValueNotifier<bool>(false);

final _kept = <KeepAliveLink>{};

/// Données d'un compte (commandes, chiffres, messages…) : gardées en mémoire tant que ce compte est ouvert.
void keepForAccount(AutoDisposeRef ref) {
  final link = ref.keepAlive();
  _kept.add(link);
  ref.onDispose(() => _kept.remove(link));
}

Future<T> forAccount<T>(AutoDisposeRef ref, Future<T> Function() load) {
  keepForAccount(ref);
  return load();
}

/// Ferme toutes les pages et jette les données du compte quitté : une boutique ne doit jamais montrer,
/// même un instant, les commandes ou les chiffres d'une autre. (Relire ne suffit pas : l'ancienne valeur
/// resterait affichée en attendant la réponse.)
Future<void> closeAccountPages() async {
  accountChanging.value = true;
  await _frame();
  for (final l in [..._kept]) {
    l.close();
  }
  _kept.clear();
  await _frame();
}

Future<void> _frame() async {
  WidgetsBinding.instance.scheduleFrame();
  await Future.any([WidgetsBinding.instance.endOfFrame, Future.delayed(const Duration(milliseconds: 300))]);
  await Future.delayed(Duration.zero);
}
