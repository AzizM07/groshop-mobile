import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../auth/ask_login.dart';
import '../../data/models/messaging_models.dart';
import '../../state/auth_provider.dart';
import '../../state/conversation_provider.dart';
import '../../widgets/neutral_refresh.dart';
import 'chat_parts.dart';
import 'chat_screen.dart' show ChatHint;

/// Messagerie de l'acheteur : une discussion par fournisseur.
class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});
  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  String _q = '';
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).valueOrNull?.user;
    if (user == null) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(GsIcons.messageCircle, size: 40, color: chatFaint),
            const SizedBox(height: 12),
            Text('Connectez-vous pour voir vos messages.', style: AppTheme.body(size: 14, color: chatMute)),
            const SizedBox(height: 14),
            ElevatedButton(onPressed: () => askLogin(context, reason: 'messages'), child: const Text('Se connecter')),
          ]),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: chatLine))),
            child: Text('Messagerie', style: AppTheme.body(size: 18, weight: FontWeight.w500, color: chatInk).copyWith(height: 1.2)),
          ),
          ConversationFilters(
            hint: 'Rechercher des messages ou des fournisseurs',
            onSearch: (v) => setState(() => _q = v),
            unreadOnly: _unreadOnly,
            onUnread: (v) => setState(() => _unreadOnly = v),
          ),
          Expanded(
            child: ConversationList(
              filter: (c) => (!_unreadOnly || c.unreadCount > 0) && matches(c, _q),
              searching: _q.isNotEmpty,
              onOpen: (c) => context.push('/messages/${c.id}',
                  extra: ChatHint(name: c.supplierName, logoUrl: c.supplier?.logoUrl, slug: c.supplier?.slug)),
            ),
          ),
        ]),
      ),
    );
  }

  static bool matches(Conversation c, String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return true;
    return '${c.supplierName} ${c.lastMessage ?? ''} ${c.productNames.join(' ')}'.toLowerCase().contains(s);
  }
}

/// La liste elle-même, partagée par l'acheteur et le fournisseur.
class ConversationList extends ConsumerWidget {
  final bool Function(Conversation) filter;
  final bool searching, supplierSide;
  final ValueChanged<Conversation> onOpen;
  final EdgeInsets padding;
  const ConversationList(
      {super.key, required this.filter, required this.onOpen, this.searching = false, this.supplierSide = false,
      this.padding = const EdgeInsets.only(bottom: 16)});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final convs = ref.watch(conversationsProvider);
    final me = ref.watch(authProvider.select((a) => a.valueOrNull?.user?.id));
    final list = convs.valueOrNull;
    if (list == null) {
      if (convs.hasError && !convs.isLoading) return ChatLoadError(onRetry: () => ref.invalidate(conversationsProvider));
      return ListView(padding: padding, physics: const NeverScrollableScrollPhysics(), children: [
        for (var i = 0; i < 6; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              const CircleAvatar(radius: 24, backgroundColor: Color(0xFFF1F2F5)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(height: 13, width: 130, color: const Color(0xFFF1F2F5)),
                  const SizedBox(height: 8),
                  Container(height: 11, width: 210, color: const Color(0xFFF6F7F9)),
                ]),
              ),
            ]),
          ),
      ]);
    }
    final shown = list.where(filter).toList();
    return NeutralRefresh(
      onRefresh: () => ref.read(conversationsProvider.notifier).refresh(),
      child: shown.isEmpty
          ? ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(top: 90), children: [
              const Icon(GsIcons.messageCircle, size: 40, color: chatFaint),
              const SizedBox(height: 10),
              Text(searching ? 'Aucun résultat' : 'Aucune conversation',
                  textAlign: TextAlign.center, style: AppTheme.body(size: 13.5, color: chatFaint)),
            ])
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: padding,
              itemCount: shown.length,
              itemBuilder: (_, i) => ConversationTile(
                  key: ValueKey(shown[i].id), conv: shown[i], me: me, supplierSide: supplierSide, onTap: () => onOpen(shown[i])),
            ),
    );
  }
}
