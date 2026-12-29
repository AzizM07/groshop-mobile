import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/api/api_client.dart';
import 'account_data.dart';
import 'auth_provider.dart';

/// Une notification de la boîte de réception (GET /notifications/inbox/).
class InboxNotif {
  final String id;
  final String kind;
  final String title;
  final String body;
  final String link;
  final bool read;
  final DateTime? createdAt;
  const InboxNotif({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.link,
    required this.read,
    required this.createdAt,
  });

  factory InboxNotif.fromJson(Map<String, dynamic> j) => InboxNotif(
        id: '${j['id'] ?? ''}',
        kind: '${j['kind'] ?? ''}',
        title: '${j['title'] ?? ''}',
        body: '${j['body'] ?? ''}',
        link: '${j['link'] ?? ''}',
        read: j['read'] == true,
        createdAt: DateTime.tryParse('${j['created_at'] ?? ''}')?.toLocal(),
      );
}

class NotifInbox {
  final List<InboxNotif> items;
  final int unread;
  const NotifInbox(this.items, this.unread);
  static const empty = NotifInbox([], 0);
}

/// Boîte de réception de l'acheteur. Invité = vide, sans appel serveur.
/// Une erreur réseau ne casse rien : on affiche simplement « aucune ».
final notifInboxProvider = FutureProvider.autoDispose<NotifInbox>((ref) async {
  keepForAccount(ref);
  final user = ref.watch(authProvider).valueOrNull?.user;
  if (user == null) return NotifInbox.empty;
  try {
    final res = await ref.read(dioProvider).get('/notifications/inbox/');
    final data = res.data;
    if (data is! Map) return NotifInbox.empty;
    final list = data['results'];
    final items = list is List
        ? list.whereType<Map>().map((e) => InboxNotif.fromJson(e.cast<String, dynamic>())).toList()
        : <InboxNotif>[];
    final unread = data['unread'];
    return NotifInbox(items, unread is int ? unread : items.where((n) => !n.read).length);
  } catch (_) {
    return NotifInbox.empty;
  }
});

/// Nombre de notifications non lues (badge de la cloche).
final notifUnreadProvider = Provider.autoDispose<int>((ref) => ref.watch(notifInboxProvider).valueOrNull?.unread ?? 0);
