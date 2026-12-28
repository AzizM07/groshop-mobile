import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../../data/api/messaging_api.dart';
import '../../data/api/safety_api.dart';
import '../../data/models/messaging_models.dart';
import '../../state/auth_provider.dart';
import '../../state/conversation_provider.dart';
import '../safety/safety_ui.dart';
import 'access_banner.dart';
import 'chat_parts.dart';
import 'quote_card.dart';

/// Infos de l'autre personne transmises à l'ouverture (affichées tout de suite,
/// sans attendre la réponse du serveur).
class ChatHint {
  final String name;
  final String? logoUrl;
  final String? slug;
  const ChatHint({required this.name, this.logoUrl, this.slug});
}

/// Ouverte depuis une fiche produit : le produit attend au-dessus de la saisie.
class ChatDraft {
  final String supplierSlug;
  final String? supplierName;
  final ChatProduct product;
  const ChatDraft({required this.supplierSlug, required this.product, this.supplierName});
}

const _quick = [
  'Bonjour, vos produits sont-ils disponibles ?',
  'Quel est le prix de gros ?',
  'Quels sont vos délais de livraison ?',
];

/// Une discussion, côté acheteur ou fournisseur. Une seule par boutique :
/// un nouveau produit s'ajoute à la même discussion, avec sa photo.
class ChatScreen extends ConsumerStatefulWidget {
  final String? conversationId;
  final ChatHint? hint;
  final ChatDraft? draft;
  final bool supplierSide;
  const ChatScreen({super.key, this.conversationId, this.hint, this.draft, this.supplierSide = false});
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _canSend = ValueNotifier(false);

  String? _id;
  ChatProduct? _pending; // produit dont le prochain message va parler
  bool _dismissed = false; // carte fermée : le prochain message ne parle d'aucun produit
  ChatSupplierInfo? _supplier;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _id = widget.conversationId;
    _pending = widget.draft?.product;
    _input.addListener(() => _canSend.value = _input.text.trim().isNotEmpty);
    if (widget.draft != null && _id == null) _resolve();
    if (widget.draft == null && _id == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/dashboard/messages');
      });
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _canSend.dispose();
    super.dispose();
  }

  /// Déjà une discussion avec cette boutique → on l'ouvre, le produit reste en attente.
  Future<void> _resolve() async {
    try {
      final r = await ref
          .read(messagingApiProvider)
          .resolve(widget.draft!.supplierSlug, productId: widget.draft!.product.id);
      if (!mounted || _id != null) return;
      setState(() {
        _supplier = r.supplier;
        _id = r.id;
      });
    } catch (_) {
      // réseau : on garde l'en-tête venue du produit, la discussion se crée à l'envoi
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _send([String? override]) async {
    final text = (override ?? _input.text).trim();
    if (text.isEmpty || _starting) return;
    final product = _pending;
    if (override == null) _input.clear();
    try {
      if (_id == null) {
        setState(() => _starting = true);
        final id = await ref
            .read(messagingApiProvider)
            .start(widget.draft!.supplierSlug, productId: widget.draft!.product.id);
        if (!mounted) return;
        setState(() {
          _id = id;
          _starting = false;
        });
      }
      setState(() {
        _pending = null;
        _dismissed = true;
      });
      final err = await ref.read(conversationProvider(_id!).notifier).send(text, product: product, supplier: widget.supplierSide);
      if (err != null && mounted) {
        if (override == null && _input.text.isEmpty) _input.text = text;
        setState(() => _pending = product);
        _snack(err.isEmpty ? "Échec de l'envoi." : err);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _starting = false);
      if (override == null && _input.text.isEmpty) _input.text = text;
      _snack(e is MessageRefused && e.reason != null ? e.reason! : "Échec de l'envoi.");
    }
  }

  /// ⭐ Déc. 2026 (App Store 1.2) : bloquer / débloquer l'autre personne de la conversation.
  Future<void> _toggleBlock(bool blocked) async {
    final id = _id;
    if (id == null) return;
    final api = ref.read(safetyApiProvider);
    if (blocked) {
      try {
        await api.unblockConversation(id);
        ref.read(conversationsProvider.notifier).refresh();
        ref.read(conversationProvider(id).notifier).retry();
        if (mounted) _snack('Utilisateur débloqué.');
      } catch (_) {
        if (mounted) _snack('Impossible de débloquer. Réessayez.');
      }
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(widget.supplierSide ? 'Bloquer ce client ?' : 'Bloquer ce fournisseur ?'),
        content: const Text('Vous ne recevrez plus ses messages et il ne pourra plus vous écrire. '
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
      await api.blockConversation(id);
      ref.read(conversationsProvider.notifier).refresh();
      if (!mounted) return;
      _snack('Utilisateur bloqué.');
      _back();
    } catch (_) {
      if (mounted) _snack('Impossible de bloquer. Réessayez.');
    }
  }

  void _back() => context.canPop()
      ? context.pop()
      : context.go(widget.supplierSide ? '/supplier/messages' : '/dashboard/messages');

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider.select((a) => a.valueOrNull?.user?.id));
    final id = _id;
    final st = id == null ? const ConvState(loading: false) : ref.watch(conversationProvider(id));
    final d = st.detail;
    final sup = widget.supplierSide;

    final name = sup
        ? (d?.buyer?.fullName ?? d?.buyerName ?? widget.hint?.name ?? 'Client')
        : (d?.supplier?.name ?? _supplier?.name ?? widget.hint?.name ?? widget.draft?.supplierName ?? '…');
    final logo = sup
        ? (d?.buyer?.avatarUrl ?? widget.hint?.logoUrl)
        : (d?.supplier?.logoUrl ?? _supplier?.logoUrl ?? widget.hint?.logoUrl);
    final online = (sup ? d?.buyer?.isOnline : d?.supplier?.isOnline ?? _supplier?.isOnline) ?? false;
    final slug = d?.supplierSlug.isNotEmpty == true ? d!.supplierSlug : (widget.hint?.slug ?? widget.draft?.supplierSlug ?? '');
    final city = sup ? (d?.buyer?.city ?? '') : '';
    final pending = sup ? null : _pending ?? (_dismissed ? null : d?.contextProduct);
    // Le produit en attente vient du serveur : l'envoi doit le porter aussi.
    if (_pending == null && pending != null) _pending = pending;

    return Scaffold(
      backgroundColor: chatBg,
      body: SafeArea(
        child: Column(children: [
          _header(name, logo, slug, online, city, d?.blockedByMe ?? false),
          if (sup && d?.buyer?.id != null)
            AccessBanner(userId: d!.buyer!.id!, buyerName: name, productId: d.productId),
          Expanded(
            child: st.loading
                ? const _Bones()
                : st.failed
                    ? ChatLoadError(onRetry: () => ref.read(conversationProvider(id!).notifier).retry())
                    : st.messages.isEmpty
                        ? _empty(name, logo)
                        : _list(st, me),
          ),
          if (d?.blockedByMe == true)
            _blocked(sup ? 'Vous avez bloqué ce client.' : 'Vous avez bloqué ce fournisseur.',
                action: () => _toggleBlock(true))
          else if (d?.blockedMe == true)
            _blocked('Vous ne pouvez plus répondre à cette conversation.')
          else ...[
            if (pending != null && !sup)
              PendingProduct(
                product: pending,
                busy: _starting,
                onSend: _send,
                onClose: () => setState(() {
                  _pending = null;
                  _dismissed = true;
                }),
              ),
            _composer(),
          ],
        ]),
      ),
    );
  }

  Widget _header(String name, String? logo, String slug, bool online, String city, bool blocked) {
    final sup = widget.supplierSide;
    return Container(
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: chatLine))),
      padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 2, 8),
      child: Row(children: [
        IconButton(
            tooltip: tr('Retour'), icon: const Icon(GsIcons.arrowLeft, size: 22, color: chatInk), onPressed: _back),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: sup || slug.isEmpty ? null : () => context.push('/fournisseur/$slug'),
            child: Row(children: [
              ChatAvatar(url: logo, size: 44, online: online, initials: sup ? ChatAvatar.initialsOf(name) : ''),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.raw(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 15.5, weight: FontWeight.w600, color: chatInk)),
                  Text.raw('${tr(online ? 'En ligne' : 'Hors ligne')}${city.isEmpty ? '' : ' · $city'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 12, color: online ? const Color(0xFF0E9F6E) : chatFaint)),
                ]),
              ),
            ]),
          ),
        ),
        // ⭐ Déc. 2026 : signaler la conversation / bloquer (App Store 1.2)
        if (_id != null)
          PopupMenuButton<String>(
            icon: const Icon(GsIcons.ellipsisVertical, size: 20, color: chatInk),
            color: Colors.white,
            onSelected: (v) {
              switch (v) {
                case 'shop':
                  context.push('/fournisseur/$slug');
                case 'orders':
                  context.go('/supplier/orders');
                case 'report':
                  showReportSheet(context,
                      targetType: 'conversation', targetId: _id!, title: 'Signaler cette conversation');
                default:
                  _toggleBlock(blocked);
              }
            },
            itemBuilder: (_) => [
              if (sup)
                const PopupMenuItem(value: 'orders', child: Text('Commandes'))
              else if (slug.isNotEmpty)
                const PopupMenuItem(value: 'shop', child: Text('Voir la boutique')),
              const PopupMenuItem(value: 'report', child: Text('Signaler')),
              PopupMenuItem(value: 'block', child: Text(blocked ? 'Débloquer' : 'Bloquer')),
            ],
          ),
      ]),
    );
  }

  /// Liste inversée : elle reste collée en bas (nouveau message, clavier) sans calcul de défilement.
  Widget _list(ConvState st, String? me) {
    final msgs = st.messages;
    // La carte du produit n'apparaît que lorsqu'on change de produit.
    final cards = <String>{};
    String? current;
    for (final m in msgs) {
      final p = m.product?.id;
      if (p == null || p == current) continue;
      current = p;
      if (m.isText) cards.add(m.id);
    }
    String? lastMine;
    for (var i = msgs.length - 1; i >= 0 && lastMine == null; i--) {
      if (msgs[i].senderId == me) lastMine = msgs[i].id;
    }
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      itemCount: msgs.length,
      itemBuilder: (_, r) {
        final i = msgs.length - 1 - r;
        final m = msgs[i];
        final prev = i > 0 ? msgs[i - 1] : null;
        final newDay = m.createdAt != null &&
            (prev?.createdAt == null || chatDayLabel(prev!.createdAt!) != chatDayLabel(m.createdAt!));
        return Column(key: ValueKey(m.id), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (newDay)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(
                  child: Text(chatDayLabel(m.createdAt!),
                      style: AppTheme.body(size: 12, weight: FontWeight.w500, color: chatFaint))),
            ),
          if (!m.isText)
            QuoteCard(
              message: m,
              mine: m.senderId == me,
              supplierSide: widget.supplierSide,
              onChanged: () => ref.read(conversationProvider(_id!).notifier).retry(),
            )
          else
            _bubble(m, mine: m.senderId == me, card: cards.contains(m.id), last: m.id == lastMine, deliveredAt: st.deliveredAt),
        ]);
      },
    );
  }

  Widget _bubble(ChatMessage m, {required bool mine, required bool card, required bool last, DateTime? deliveredAt}) => Align(
        alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .74),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
              if (card && m.product != null) ChatProductCard(product: m.product!),
              GestureDetector(
                onLongPress: mine || m.local != null
                    ? null
                    : () => showReportSheet(context,
                        targetType: 'message', targetId: m.id, title: 'Signaler ce message'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                  decoration: BoxDecoration(
                    color: mine ? chatMine : Colors.white,
                    border: mine ? null : Border.all(color: chatLine),
                    borderRadius: BorderRadiusDirectional.only(
                      topStart: const Radius.circular(16),
                      topEnd: const Radius.circular(16),
                      bottomStart: Radius.circular(mine ? 16 : 4),
                      bottomEnd: Radius.circular(mine ? 4 : 16),
                    ),
                  ),
                  child: Text.raw(m.content, style: AppTheme.body(size: 14.5, color: chatInk).copyWith(height: 1.45)),
                ),
              ),
              const SizedBox(height: 3),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text.raw(chatTime(m.createdAt), style: AppTheme.body(size: 11.5, color: chatFaint)),
                if (mine) ...[const SizedBox(width: 5), StatusMark(m.status(deliveredAt), label: last)],
              ]),
            ]),
          ),
        ),
      );

  Widget _empty(String name, String? logo) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            ChatAvatar(url: logo, size: 76, initials: widget.supplierSide ? ChatAvatar.initialsOf(name) : ''),
            const SizedBox(height: 14),
            Text.raw(name, textAlign: TextAlign.center, style: AppTheme.body(size: 18, weight: FontWeight.w600, color: chatInk)),
            const SizedBox(height: 4),
            Text(widget.supplierSide ? 'Aucun message. Envoyez le premier !' : 'Démarrez la conversation avec ce fournisseur.',
                textAlign: TextAlign.center, style: AppTheme.body(size: 13.5, color: chatMute)),
            if (!widget.supplierSide) ...[
              const SizedBox(height: 18),
              for (final q in _quick)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton(
                    onPressed: () {
                      final t = tr(q);
                      _input.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
                    },
                    style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        side: const BorderSide(color: chatLine),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11)),
                    child: Text(q, textAlign: TextAlign.center, style: AppTheme.body(size: 13.5, color: chatInk)),
                  ),
                ),
            ],
          ]),
        ),
      );

  Widget _blocked(String text, {VoidCallback? action}) => Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(children: [
          Expanded(child: Text(text, style: AppTheme.body(size: 14, color: chatMute))),
          if (action != null) TextButton(onPressed: action, child: const Text('Débloquer')),
        ]),
      );

  Widget _composer() => Container(
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: chatLine))),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFDDE1E6))),
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    hintText: tr('Écrivez votre message…'),
                    hintStyle: AppTheme.body(size: 14.5, color: chatFaint)),
                style: AppTheme.body(size: 14.5, color: chatInk),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder<bool>(
            valueListenable: _canSend,
            builder: (_, can, __) {
              final on = can && !_starting;
              return Semantics(
                button: true,
                label: tr('Envoyer'),
                child: Material(
                  color: on ? chatOrange : const Color(0xFFD9DCE1),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: on ? _send : null,
                    child: const SizedBox(width: 44, height: 44, child: Icon(GsIcons.send, size: 19, color: Colors.white)),
                  ),
                ),
              );
            },
          ),
        ]),
      );
}

class _Bones extends StatelessWidget {
  const _Bones();
  @override
  Widget build(BuildContext context) => ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        children: [
          for (final (w, mine) in const [(.55, false), (.4, true), (.6, false), (.5, true)])
            Align(
              alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Container(
                width: MediaQuery.sizeOf(context).width * w,
                height: 42,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                    color: mine ? const Color(0xFFFFF4E8) : const Color(0xFFE9EBEF), borderRadius: BorderRadius.circular(16)),
              ),
            ),
        ],
      );
}
