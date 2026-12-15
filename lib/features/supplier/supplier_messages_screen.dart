import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../data/models/messaging_models.dart';
import '../../state/conversation_provider.dart';
import '../../state/auth_provider.dart';
import 'package:groshop/core/i18n/i18n.dart';

// Palette unifiée (identique au dashboard et au web)
const _orange = Color(0xFFFF8A00);
const _orangeSoft = Color(0xFFFFEEDB);
const _orangeDeep = Color(0xFFFF8A00);
const _bubbleMine = Color(0xFFFFD9A8);
const _seenBlue = Color(0xFF34B7F1);
const _ink = Color(0xFF1E1E2D);
const _mute = Color(0xFF6B6B7B);
const _faint = Color(0xFFB5B5C3);
const _tile = Color(0xFFF4F4F6);
const _bg = Color(0xFFFAFAFB);
const _green = Color(0xFF1FB57A);
const _shadow = <BoxShadow>[
  BoxShadow(color: Color(0x121B1B3A), blurRadius: 24, offset: Offset(0, 8)),
];
const _tints = <List<Color>>[
  [Color(0xFFFFEEDB), Color(0xFFFF8A00)],
  [Color(0xFFE8EEFF), Color(0xFF2F55D4)],
  [Color(0xFFE2F8EE), Color(0xFF0B7A4F)],
  [Color(0xFFF0EAFF), Color(0xFF6D3FD0)],
  [Color(0xFFFFE8EA), Color(0xFFB4233C)],
];
List<Color> _tintFor(String name) {
  var h = 0;
  for (final r in name.runes) { h = (h * 31 + r) % 997; }
  return _tints[h % _tints.length];
}

String _fmtTime(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  final now = DateTime.now();
  bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  if (sameDay(l, now)) {
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }
  if (now.difference(l).inDays < 7) {
    const wd = ['lun', 'mar', 'mer', 'jeu', 'ven', 'sam', 'dim'];
    return wd[(l.weekday - 1) % 7];
  }
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}';
}

String _initials(String? name) {
  final parts = (name ?? '?').trim().split(RegExp(r'\s+'));
  return parts.take(2).map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join();
}

// ══════════════ Liste des conversations (côté fournisseur → affiche l'acheteur) ══════════════
class SupplierMessagesScreen extends ConsumerStatefulWidget {
  const SupplierMessagesScreen({super.key});
  @override
  ConsumerState<SupplierMessagesScreen> createState() => _SupplierMessagesScreenState();
}

class _SupplierMessagesScreenState extends ConsumerState<SupplierMessagesScreen> {
  String _search = '';
  String _filter = 'all';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final convs = ref.watch(conversationsProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        Text('Messages', style: AppTheme.body(size: 26, weight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 4),
        convs.maybeWhen(
          data: (list) {
            final unread = list.fold(0, (s, c) => s + c.unreadCount);
            return Text(unread > 0 ? '$unread message${unread > 1 ? 's' : ''} non lu${unread > 1 ? 's' : ''}.' : 'Tout est lu.',
                style: AppTheme.body(size: 12.5, color: _mute));
          },
          orElse: () => Text('Vos conversations clients.', style: AppTheme.body(size: 12.5, color: _mute)),
        ),
        const SizedBox(height: 14),

        // Recherche (pilule)
        Container(
          height: 44,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), boxShadow: _shadow),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            const Icon(Icons.search, size: 18, color: _mute),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _search = v),
                style: AppTheme.body(size: 14, color: _ink),
                decoration: InputDecoration(
                  isDense: true, border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  hintText: tr('Client, ville, produit…'),
                  hintStyle: AppTheme.body(size: 14, color: _faint),
                ),
              ),
            ),
            if (_search.isNotEmpty)
              GestureDetector(
                onTap: () { _searchCtrl.clear(); setState(() => _search = ''); },
                child: const Icon(Icons.close, size: 18, color: _faint),
              ),
          ]),
        ),
        const SizedBox(height: 14),

        // Onglets soulignés (Tous / Non lus) avec compteurs
        convs.maybeWhen(
          data: (list) => _tabs(list.length, list.where((c) => c.unreadCount > 0).length),
          orElse: () => _tabs(0, 0),
        ),
        const SizedBox(height: 8),

        convs.when(
          loading: () => const Padding(padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator(color: _orange))),
          error: (_, __) => Padding(padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(child: Text('Impossible de charger.', style: AppTheme.body(size: 13, color: _faint)))),
          data: (list) {
            final q = _search.toLowerCase();
            final filtered = list.where((c) {
              if (_filter == 'unread' && !(c.unreadCount > 0)) return false;
              if (q.isNotEmpty) {
                final hay = '${c.buyer?.fullName ?? c.buyerName} ${c.buyer?.city ?? ''} ${c.productName ?? ''}'.toLowerCase();
                if (!hay.contains(q)) return false;
              }
              return true;
            }).toList();

            if (filtered.isEmpty) {
              return Padding(padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: Text('Aucune conversation', style: AppTheme.body(size: 13, color: _faint))));
            }
            return Column(children: [for (final c in filtered) _row(c)]);
          },
        ),
      ],
    );
  }

  Widget _tabs(int all, int unread) {
    Widget tab(String key, String label, int n) {
      final on = _filter == key;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _filter = key),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 10),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: AppTheme.body(size: 13.5, weight: on ? FontWeight.w800 : FontWeight.w500, color: on ? _orangeDeep : _mute)),
              const SizedBox(width: 4),
              Text.raw('$n', style: AppTheme.body(size: 11, weight: FontWeight.w800, color: on ? _orangeDeep : _mute)),
            ]),
            const SizedBox(height: 8),
            Container(width: label.length * 8.0 + 14, height: 3,
                decoration: BoxDecoration(color: on ? _orange : Colors.transparent, borderRadius: BorderRadius.circular(3))),
          ]),
        ),
      );
    }
    return Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE9E9EF)))),
      child: Row(children: [
        tab('all', 'Tous', all),
        const SizedBox(width: 22),
        tab('unread', 'Non lus', unread),
      ]),
    );
  }

  Widget _row(Conversation c) {
    final name = c.buyer?.fullName ?? c.buyerName;
    final unread = c.unreadCount > 0;
    final preview = c.lastMessage ?? 'Démarrer la conversation';
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => _ChatView(conversationId: c.id)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(children: [
          _Avatar(name: name, avatarUrl: c.buyer?.avatarUrl, size: 48, online: c.buyer?.isOnline ?? false),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 14.5, weight: unread ? FontWeight.w800 : FontWeight.w700, color: _ink))),
                  const SizedBox(width: 8),
                  Text(_fmtTime(c.lastMsgAt),
                      style: AppTheme.body(size: 11.5, color: unread ? _orangeDeep : _mute)),
                ]),
                const SizedBox(height: 3),
                Row(children: [
                  Expanded(
                    child: Row(children: [
                      if (c.productName != null)
                        Flexible(
                          flex: 2,
                          child: Text.raw('${c.productName} · ', maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: AppTheme.body(size: 12.5, weight: FontWeight.w600, color: _orangeDeep)),
                        ),
                      Expanded(
                        flex: 3,
                        child: Text.raw(preview, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: AppTheme.body(size: 12.5, color: _mute)),
                      ),
                    ]),
                  ),
                  if (unread)
                    Container(
                      margin: const EdgeInsetsDirectional.only(start: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      constraints: const BoxConstraints(minWidth: 20),
                      height: 20,
                      decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(10)),
                      alignment: Alignment.center,
                      child: Text('${c.unreadCount}',
                          style: AppTheme.body(size: 11, weight: FontWeight.w800, color: _ink)),
                    ),
                ]),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

// ══════════════ Fil (côté fournisseur → affiche l'acheteur) ══════════════
class _ChatView extends ConsumerStatefulWidget {
  final String conversationId;
  const _ChatView({required this.conversationId});
  @override
  ConsumerState<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<_ChatView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;

  @override
  void dispose() { _input.dispose(); _scroll.dispose(); super.dispose(); }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _input.clear();
    final ok = await ref.read(conversationProvider(widget.conversationId).notifier).send(text);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Échec de l'envoi.")));
    }
    if (mounted) setState(() => _sending = false);
    _toBottom();
  }

  @override
  Widget build(BuildContext context) {
    final myId = ref.watch(authProvider).valueOrNull?.user?.id;
    final st = ref.watch(conversationProvider(widget.conversationId));
    ref.listen(conversationProvider(widget.conversationId), (_, __) => _toBottom());

    final name = st.detail?.buyer?.fullName ?? st.detail?.buyerName ?? 'Client';
    final online = st.detail?.buyer?.isOnline ?? false;
    final city = st.detail?.buyer?.city;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(children: [
          // En-tête
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  width: 44, height: 44,
                  decoration: const BoxDecoration(color: _tile, shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_back, size: 20, color: _ink),
                ),
              ),
              const SizedBox(width: 12),
              _Avatar(name: name, avatarUrl: st.detail?.buyer?.avatarUrl, size: 44, online: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.raw(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 15.5, weight: FontWeight.w800, color: _ink)),
                    const SizedBox(height: 2),
                    Row(children: [
                      Container(width: 8, height: 8,
                          decoration: BoxDecoration(color: online ? _green : _faint, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text.raw('${online ? 'En ligne' : 'Hors ligne'}${city != null ? ' · $city' : ''}',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: AppTheme.body(size: 12, color: _mute)),
                      ),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => context.go('/supplier/orders'),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: _orangeSoft, borderRadius: BorderRadius.circular(999)),
                  alignment: Alignment.center,
                  child: Text('Commandes',
                      style: AppTheme.body(size: 12.5, weight: FontWeight.w800, color: const Color(0xFF8A4300))),
                ),
              ),
            ]),
          ),
          Container(height: 1, color: const Color(0xFFECECF2)),

          if (st.detail?.productName != null)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: _shadow),
              child: Row(children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.inventory_2_outlined, size: 20, color: _mute),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text.raw(st.detail!.productName!, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 13, weight: FontWeight.w700, color: _ink))),
                const SizedBox(width: 8),
                Text('Produit concerné',
                    style: AppTheme.body(size: 11.5, weight: FontWeight.w700, color: _orangeDeep)),
              ]),
            ),

          Expanded(
            child: st.loading
                ? const Center(child: CircularProgressIndicator(color: _orange))
                : st.messages.isEmpty
                    ? Center(child: Text('Aucun message. Envoyez le premier !',
                        style: AppTheme.body(size: 13, color: _faint)))
                    : ListView.separated(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                        itemCount: st.messages.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _bubble(st.messages[i], st.messages[i].senderId == '$myId', name, st.detail?.buyer?.avatarUrl),
                      ),
          ),

          // Saisie
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFECECF2)))),
            child: Row(children: [
              Expanded(
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(999)),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: TextField(
                    controller: _input,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    style: AppTheme.body(size: 14, color: _ink),
                    decoration: InputDecoration(
                      isDense: true, border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                      hintText: tr('Écrivez votre message…'),
                      hintStyle: AppTheme.body(size: 14, color: _faint),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: _sending ? null : _send,
                child: Container(
                  width: 46, height: 46,
                  decoration: BoxDecoration(
                    color: _sending ? const Color(0xFFEAE7DF) : _orange,
                    shape: BoxShape.circle,
                    boxShadow: _sending ? null : const [BoxShadow(color: Color(0x59FF8A00), blurRadius: 20, offset: Offset(0, 8))],
                  ),
                  child: const Icon(Icons.send, size: 20, color: _ink),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _bubble(ChatMessage m, bool mine, String buyerName, String? avatar) {
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.72),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: mine ? _bubbleMine : Colors.white,
        boxShadow: mine ? null : const [BoxShadow(color: Color(0x0F1B1B3A), blurRadius: 24, offset: Offset(0, 8))],
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18), topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(mine ? 18 : 6), bottomRight: Radius.circular(mine ? 6 : 18),
        ),
      ),
      child: Text.raw(m.isText ? m.content : (m.content.isNotEmpty ? m.content : tr('📋 Devis')),
          style: AppTheme.body(size: 14, color: _ink).copyWith(height: 1.4)),
    );

    final meta = Padding(
      padding: EdgeInsetsDirectional.only(top: 3, start: mine ? 0 : 4, end: mine ? 2 : 0),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(_fmtTime(m.createdAt), style: AppTheme.body(size: 11, color: _mute)),
        if (mine) ...[
          const SizedBox(width: 3),
          Icon(m.isRead ? Icons.done_all : Icons.done, size: 14, color: m.isRead ? _seenBlue : _faint),
        ],
      ]),
    );

    if (mine) {
      return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [bubble, meta]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _Avatar(name: buyerName, avatarUrl: avatar, size: 28, online: false),
        const SizedBox(width: 8),
        Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [bubble, meta])),
      ],
    );
  }
}

// ══════════════ Avatar ══════════════
class _Avatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final double size;
  final bool online;
  const _Avatar({required this.name, this.avatarUrl, this.size = 40, this.online = false});

  @override
  Widget build(BuildContext context) {
    final base = (avatarUrl != null && avatarUrl!.isNotEmpty)
        ? ClipOval(child: Image.network(avatarUrl!, width: size, height: size, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _fallback()))
        : _fallback();
    if (!online) return base;
    return Stack(clipBehavior: Clip.none, children: [
      base,
      Positioned(
        right: 0, bottom: 0,
        child: Container(width: size * 0.26, height: size * 0.26,
            decoration: BoxDecoration(color: _green, shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2))),
      ),
    ]);
  }

  Widget _fallback() {
    final t = _tintFor(name);
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(color: t[0], shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text.raw(_initials(name),
          style: AppTheme.body(size: size * 0.32, weight: FontWeight.w800, color: t[1])),
    );
  }
}
