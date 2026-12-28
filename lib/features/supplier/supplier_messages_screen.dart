import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../../state/conversation_provider.dart';
import '../messages/chat_parts.dart';
import '../messages/chat_screen.dart' show ChatHint;
import '../messages/messages_screen.dart' show ConversationList;

/// Messages du fournisseur : une discussion par client (comme le site).
class SupplierMessagesScreen extends ConsumerStatefulWidget {
  const SupplierMessagesScreen({super.key});
  @override
  ConsumerState<SupplierMessagesScreen> createState() => _SupplierMessagesScreenState();
}

class _SupplierMessagesScreenState extends ConsumerState<SupplierMessagesScreen> {
  String _q = '';
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(conversationsProvider).valueOrNull ?? const [];
    final unread = list.fold<int>(0, (s, c) => s + c.unreadCount);
    final q = _q.trim().toLowerCase();
    return ColoredBox(
      color: Colors.white,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Messages', style: AppTheme.body(size: 24, weight: FontWeight.w600, color: chatInk).copyWith(height: 1.2)),
            const SizedBox(height: 3),
            Text(unread > 0 ? '$unread message${unread > 1 ? 's' : ''} non lu${unread > 1 ? 's' : ''}.' : 'Tout est lu.',
                style: AppTheme.body(size: 13, color: chatMute)),
          ]),
        ),
        ConversationFilters(
          hint: 'Client, ville, produit…',
          onSearch: (v) => setState(() => _q = v),
          unreadOnly: _unreadOnly,
          onUnread: (v) => setState(() => _unreadOnly = v),
          all: list.length,
          unread: list.where((c) => c.unreadCount > 0).length,
        ),
        Expanded(
          child: ConversationList(
            supplierSide: true,
            searching: q.isNotEmpty,
            filter: (c) =>
                (!_unreadOnly || c.unreadCount > 0) &&
                (q.isEmpty ||
                    '${c.buyer?.fullName ?? c.buyerName} ${c.buyer?.city ?? ''} ${c.lastMessage ?? ''} ${c.productNames.join(' ')}'
                        .toLowerCase()
                        .contains(q)),
            onOpen: (c) => context.push('/messages/${c.id}',
                extra: ChatHint(name: c.buyer?.fullName ?? c.buyerName, logoUrl: c.buyer?.avatarUrl)),
          ),
        ),
      ]),
    );
  }
}
