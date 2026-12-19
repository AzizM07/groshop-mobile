import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../data/api/safety_api.dart';
import '../../data/models/messaging_models.dart';
import '../../state/auth_provider.dart';
import '../../state/conversation_provider.dart';
import '../safety/safety_ui.dart';
import 'package:groshop/core/i18n/i18n.dart';

const _orange = Color(0xFFFF7F02);
const _ink = Color(0xFF0F1419);
const _mute = Color(0xFF5C6773);
const _faint = Color(0xFF9AA3AE);
const _line = Color(0xFFE8EAED);
const _seen = Color(0xFF34B7F1);
const _theirsBg = Color(0xFFF2F3F5);
const _mineBg = Color(0xFFFFE9D9);
const _ringC = Color(0xFFE8EAED);

/// Infos du fournisseur transmises à l'ouverture (affichées tout de suite,
/// sans attendre la réponse du serveur).
class ChatHint {
  final String name;
  final String? logoUrl;
  final String? slug;
  const ChatHint({required this.name, this.logoUrl, this.slug});
}

const _quick = [
  'Bonjour, vos produits sont-ils disponibles ?',
  'Quel est le prix de gros ?',
  'Quels sont vos délais de livraison ?',
];

class ChatScreen extends ConsumerStatefulWidget {
  final String conversationId;
  final ChatHint? hint;
  const ChatScreen({super.key, required this.conversationId, this.hint});
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() { _input.dispose(); _scroll.dispose(); super.dispose(); }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send([String? override]) async {
    final text = (override ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _input.clear();
    final ok = await ref.read(conversationProvider(widget.conversationId).notifier).send(text);
    if (!ok && mounted) {
      _input.text = text;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Échec de l'envoi.")));
    }
    if (mounted) setState(() => _sending = false);
    _toBottom();
  }

  /// ⭐ Déc. 2026 (App Store 1.2) : bloquer / débloquer l'autre personne de la conversation.
  Future<void> _toggleBlock(bool currentlyBlocked) async {
    final api = ref.read(safetyApiProvider);
    final messenger = ScaffoldMessenger.of(context);
    if (currentlyBlocked) {
      try {
        await api.unblockConversation(widget.conversationId);
        ref.invalidate(conversationsProvider);
        ref.invalidate(conversationProvider(widget.conversationId));
        messenger.showSnackBar(const SnackBar(content: Text('Utilisateur débloqué.')));
      } catch (_) {
        messenger.showSnackBar(const SnackBar(content: Text('Impossible de débloquer. Réessayez.')));
      }
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Bloquer ce fournisseur ?'),
        content: const Text(
            'Vous ne recevrez plus ses messages et il ne pourra plus vous écrire. '
            'Vous pourrez le débloquer dans Paramètres › Utilisateurs bloqués.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Bloquer', style: TextStyle(color: Color(0xFFDC2626))),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await api.blockConversation(widget.conversationId);
      ref.invalidate(conversationsProvider);
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Utilisateur bloqué.')));
      context.canPop() ? context.pop() : context.go('/dashboard/messages');
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Impossible de bloquer. Réessayez.')));
    }
  }

  String _time(DateTime? d) {
    if (d == null) return '';
    final l = d.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  String _dayLabel(DateTime d) {
    final l = d.toLocal();
    final n = DateTime.now();
    bool same(DateTime a, DateTime b) => a.day == b.day && a.month == b.month && a.year == b.year;
    if (same(l, n)) return "Aujourd'hui";
    if (same(l, n.subtract(const Duration(days: 1)))) return 'Hier';
    return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
  }

  @override
  Widget build(BuildContext context) {
    final myId = ref.watch(authProvider).valueOrNull?.user?.id;
    final st = ref.watch(conversationProvider(widget.conversationId));
    ref.listen(conversationProvider(widget.conversationId), (_, __) => _toBottom());

    final detail = st.detail;
    final name = (detail != null && detail.supplierName != '…') ? detail.supplierName : (widget.hint?.name ?? '…');
    final logo = detail?.supplier?.logoUrl ?? widget.hint?.logoUrl;
    final slug = (detail?.supplierSlug.isNotEmpty ?? false) ? detail!.supplierSlug : (widget.hint?.slug ?? '');
    final online = detail?.supplier?.isOnline ?? false;
    final blockedByMe = detail?.blockedByMe ?? false;
    final blockedMe = detail?.blockedMe ?? false;
    final msgs = st.messages;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(children: [
          _appBar(name, logo, slug, online, st.loading && detail == null, blockedByMe),
          if (detail?.productName != null && detail!.productName!.isNotEmpty) _productBar(detail.productName!),
          Expanded(
            child: Container(
              color: const Color(0xFFFAFAFB),
              child: st.loading
                  ? _skeleton()
                  : msgs.isEmpty
                      ? _empty(name, logo)
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                          itemCount: msgs.length,
                          itemBuilder: (_, i) {
                            final m = msgs[i];
                            final prev = i > 0 ? msgs[i - 1] : null;
                            final newDay = m.createdAt != null &&
                                (prev?.createdAt == null ||
                                    _dayLabel(prev!.createdAt!) != _dayLabel(m.createdAt!));
                            return Column(children: [
                              if (newDay) _daySep(_dayLabel(m.createdAt!)),
                              _bubble(m, m.senderId == '$myId'),
                            ]);
                          },
                        ),
            ),
          ),
          if (blockedByMe)
            _blockedBar('Vous avez bloqué ce fournisseur.', action: 'Débloquer', onAction: () => _toggleBlock(true))
          else if (blockedMe)
            _blockedBar('Vous ne pouvez plus répondre à cette conversation.')
          else
            _composer(),
        ]),
      ),
    );
  }

  Widget _avatar(String? logo, double size) {
    final has = logo != null && logo.isNotEmpty;
    return Container(
      width: size, height: size,
      padding: EdgeInsets.all(has ? size * 0.12 : 0),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: has ? Border.all(color: _ringC, width: 1) : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: has
          ? CachedNetworkImage(cacheManager: AppImageCache.instance, 
              imageUrl: logo,
              fit: BoxFit.contain,
              fadeInDuration: const Duration(milliseconds: 120),
              placeholder: (_, __) => const SizedBox.shrink(),
              errorWidget: (_, __, ___) => Icon(Icons.storefront_outlined, size: size * 0.55, color: _ink),
            )
          : Icon(Icons.storefront_outlined, size: size * 0.55, color: _ink),
    );
  }

  Widget _appBar(String name, String? logo, String slug, bool online, bool loading, bool blocked) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: _line)),
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(6, 8, 14, 10),
        child: Row(children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded, size: 28, color: _ink),
            onPressed: () => context.canPop() ? context.pop() : context.go('/dashboard/messages'),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: slug.isEmpty ? null : () => context.push('/fournisseur/$slug'),
              child: Row(children: [
                Stack(clipBehavior: Clip.none, children: [
                  _avatar(logo, 44),
                  Positioned(
                    right: -1, bottom: -1,
                    child: Container(
                      width: 12, height: 12,
                      decoration: BoxDecoration(
                        color: online ? const Color(0xFF22C55E) : const Color(0xFFBDC3CB),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 16.5, weight: FontWeight.w700, color: _ink)),
                    const SizedBox(height: 2),
                    Text(loading ? 'Connexion…' : (online ? 'En ligne' : 'Hors ligne'),
                        style: AppTheme.body(size: 12.5, color: online ? const Color(0xFF0E9F6E) : _mute)),
                  ]),
                ),
                if (slug.isNotEmpty) const Icon(Icons.chevron_right_rounded, size: 22, color: _faint),
              ]),
            ),
          ),
          // ⭐ Déc. 2026 : signaler la conversation / bloquer (App Store 1.2)
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: _ink),
            onSelected: (v) {
              if (v == 'report') {
                showReportSheet(context,
                    targetType: 'conversation',
                    targetId: widget.conversationId,
                    title: 'Signaler cette conversation');
              } else {
                _toggleBlock(blocked);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'report', child: Text('Signaler')),
              PopupMenuItem(value: 'block', child: Text(blocked ? 'Débloquer' : 'Bloquer')),
            ],
          ),
        ]),
      );

  Widget _productBar(String product) => Container(
        width: double.infinity,
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(children: [
          const Icon(Icons.inventory_2_outlined, size: 16, color: _mute),
          const SizedBox(width: 8),
          Expanded(
            child: Text('À propos : $product', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 12.5, color: _mute)),
          ),
        ]),
      );

  Widget _skeleton() => ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        children: [
          for (final (w, mine) in const [(0.55, false), (0.4, true), (0.65, false)])
            Align(
              alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Container(
                width: MediaQuery.sizeOf(context).width * w,
                height: 44,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: mine ? const Color(0xFFFFF1E6) : const Color(0xFFF0F1F3),
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
            ),
        ],
      );

  Widget _empty(String name, String? logo) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 16),
        child: Column(children: [
          Container(
            decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: [
              BoxShadow(color: Color(0x14000000), blurRadius: 18, offset: Offset(0, 6)),
            ]),
            child: _avatar(logo, 84),
          ),
          const SizedBox(height: 22),
          Text(name, textAlign: TextAlign.center,
              style: AppTheme.body(size: 20, weight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 6),
          Text('Démarrez la conversation avec ce fournisseur.',
              textAlign: TextAlign.center, style: AppTheme.body(size: 14, color: _mute)),
          const SizedBox(height: 22),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            for (final q in _quick)
              GestureDetector(
                onTap: () {
                  _input.text = q;
                  _input.selection = TextSelection.collapsed(offset: q.length);
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: _line),
                  ),
                  child: Text(q, textAlign: TextAlign.center,
                      style: AppTheme.body(size: 13.5, color: _ink)),
                ),
              ),
          ]),
        ]),
      );

  Widget _daySep(String label) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Center(child: Text(label, style: AppTheme.body(size: 12.5, weight: FontWeight.w600, color: _mute))),
      );

  Widget _bubble(ChatMessage m, bool mine) {
    if (!m.isText) {
      return Align(
        alignment: Alignment.center,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: const Color(0xFFEDE7FF), borderRadius: BorderRadius.circular(10)),
          child: Text(m.content.isNotEmpty ? m.content : 'Devis', style: AppTheme.body(size: 12.5, color: const Color(0xFF5B21B6))),
        ),
      );
    }
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        margin: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: mine ? _mineBg : _theirsBg,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(22), topRight: const Radius.circular(22),
                bottomLeft: Radius.circular(mine ? 22 : 6), bottomRight: Radius.circular(mine ? 6 : 22)),
            ),
            child: Text.raw(m.content, style: AppTheme.body(size: 15, color: _ink).copyWith(height: 1.45)),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 3, start: 4, end: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_time(m.createdAt), style: AppTheme.body(size: 12, color: _mute)),
              if (!mine)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showReportSheet(context,
                      targetType: 'message', targetId: m.id, title: 'Signaler ce message'),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 10, top: 4, bottom: 4),
                    child: Text('Signaler', style: AppTheme.body(size: 12, color: _faint)),
                  ),
                ),
              if (mine) Padding(padding: const EdgeInsetsDirectional.only(start: 4),
                  child: Icon(m.isRead ? Icons.done_all : Icons.done, size: 15, color: m.isRead ? _seen : _faint)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _blockedBar(String text, {String? action, VoidCallback? onAction}) => Container(
        width: double.infinity,
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(children: [
              Expanded(child: Text(text, style: AppTheme.body(size: 14, color: _mute))),
              if (action != null) TextButton(onPressed: onAction, child: Text(action)),
            ]),
          ),
        ),
      );

  Widget _composer() {
    final can = _input.text.trim().isNotEmpty && !_sending;
    return Container(
      color: Colors.white,
      child: SafeArea(top: false, child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Container(
            constraints: const BoxConstraints(minHeight: 48, maxHeight: 120),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F5F7),
              border: Border.all(color: Colors.transparent),
              borderRadius: BorderRadius.circular(25),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: TextField(
              controller: _input, minLines: 1, maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: tr('Écrivez votre message…'),
                hintStyle: AppTheme.body(size: 15, color: _faint),
              ),
              style: AppTheme.body(size: 15, color: _ink),
            ),
          )),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: can ? _send : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 48, height: 48,
              decoration: BoxDecoration(color: can ? _orange : const Color(0xFFD5D9DF), shape: BoxShape.circle),
              child: const Icon(Icons.send_rounded, size: 21, color: Colors.white),
            ),
          ),
        ]),
      )),
    );
  }
}
