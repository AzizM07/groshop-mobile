import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_provider.dart';
import 'conversation_provider.dart';

/// Nombre total de messages non lus de l'acheteur (badge de l'onglet Messages).
/// Se met à jour tout seul : la liste des conversations est rafraîchie par
/// LiveMessagesRefresh (toutes les 6 s + à chaque notification reçue).
final unreadMessagesProvider = Provider.autoDispose<int>((ref) {
  final user = ref.watch(authProvider).valueOrNull?.user;
  if (user == null) return 0; // invité : pas d'appel serveur
  final list = ref.watch(conversationsProvider).valueOrNull ?? const [];
  var n = 0;
  for (final c in list) {
    n += c.unreadCount;
  }
  return n;
});
