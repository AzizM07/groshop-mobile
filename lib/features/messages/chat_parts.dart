import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:go_router/go_router.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../../data/models/messaging_models.dart';

const chatInk = Color(0xFF0F1419);
const chatMute = Color(0xFF6B7785);
const chatFaint = Color(0xFF9AA3AE);
const chatLine = Color(0xFFE8EAED);
const chatBg = Color(0xFFF4F5F7);
const chatOrange = Color(0xFFFF8A00);
const chatSeen = Color(0xFF1E9BF0);

/// Mes bulles : orange très clair, texte foncé (comme le site).
const chatMine = Color(0xFFFFECD6);

String chatTime(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

bool _sameDay(DateTime a, DateTime b) => a.day == b.day && a.month == b.month && a.year == b.year;

/// Liste : l'heure aujourd'hui, « Hier », sinon la date.
String chatListDate(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal(), n = DateTime.now();
  if (_sameDay(l, n)) return chatTime(d);
  if (_sameDay(l, n.subtract(const Duration(days: 1)))) return 'Hier';
  final s = '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}';
  return l.year == n.year ? s : '$s/${l.year}';
}

String chatDayLabel(DateTime d) {
  final l = d.toLocal(), n = DateTime.now();
  if (_sameDay(l, n)) return "Aujourd'hui";
  if (_sameDay(l, n.subtract(const Duration(days: 1)))) return 'Hier';
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
}

/// ✓ Envoyé · ✓✓ Distribué · ✓✓ Vu (bleu)
class StatusMark extends StatelessWidget {
  final SendStatus status;
  final bool label;
  const StatusMark(this.status, {super.key, this.label = true});

  @override
  Widget build(BuildContext context) {
    final (icon, text) = switch (status) {
      SendStatus.sending => (GsIcons.clock, 'Envoi…'),
      SendStatus.failed => (GsIcons.circleAlert, 'Échec'),
      SendStatus.sent => (GsIcons.check, 'Envoyé'),
      SendStatus.delivered => (GsIcons.checkCheck, 'Distribué'),
      SendStatus.seen => (GsIcons.checkCheck, 'Vu'),
    };
    final seen = status == SendStatus.seen;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: seen ? chatSeen : chatFaint, semanticLabel: label ? null : tr(text)),
      if (label) ...[
        const SizedBox(width: 3),
        Text(text, maxLines: 1, style: AppTheme.body(size: 11.5, color: seen ? chatSeen : chatMute).copyWith(height: 1.2)),
      ],
    ]);
  }
}

/// Photo ronde (logo de boutique ou client) avec le point « en ligne ».
class ChatAvatar extends StatelessWidget {
  final String? url;
  final double size;
  final bool? online; // null = pas de point
  /// Initiales affichées sans photo ; vide = icône boutique.
  final String initials;
  const ChatAvatar({super.key, this.url, this.size = 48, this.online, this.initials = ''});

  static const _tints = [Color(0xFFFFF1E0), Color(0xFFE9F0FF), Color(0xFFE6F8EF), Color(0xFFF1EBFF), Color(0xFFFFE9EF)];

  static String initialsOf(String name) {
    final w = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (w.isEmpty) return '?';
    return (w.first.characters.first + (w.length > 1 ? w[1].characters.first : '')).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final blank = Container(
      color: initials.isEmpty ? const Color(0xFFF1F2F5) : _tints[initials.hashCode.abs() % _tints.length],
      alignment: Alignment.center,
      child: initials.isEmpty
          ? Icon(GsIcons.store, size: size * .42, color: chatMute)
          : Text.raw(initials, style: AppTheme.body(size: size * .33, weight: FontWeight.w600, color: const Color(0xFF3D4853))),
    );
    return Stack(clipBehavior: Clip.none, children: [
      ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: (url ?? '').isEmpty
              ? blank
              : CachedNetworkImage(
                  cacheManager: AppImageCache.instance,
                  imageUrl: url!,
                  fit: BoxFit.cover,
                  memCacheWidth: 200,
                  fadeInDuration: Duration.zero,
                  placeholder: (_, __) => const ColoredBox(color: Color(0xFFF1F2F5)),
                  errorWidget: (_, __, ___) => blank,
                ),
        ),
      ),
      if (online == true)
        PositionedDirectional(
          bottom: 0,
          end: 0,
          child: Container(
            width: size * .27,
            height: size * .27,
            decoration: BoxDecoration(
                color: const Color(0xFF0E9F6E), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
          ),
        ),
    ]);
  }
}

/// Une discussion dans la liste, façon Messenger : photo, nom, dernier message et son statut.
class ConversationTile extends StatelessWidget {
  final Conversation conv;
  final String? me;
  final bool supplierSide;
  final VoidCallback onTap;
  const ConversationTile({super.key, required this.conv, required this.me, required this.onTap, this.supplierSide = false});

  @override
  Widget build(BuildContext context) {
    final c = conv;
    final name = supplierSide ? (c.buyer?.fullName ?? c.buyerName) : c.supplierName;
    final unread = c.unreadCount > 0;
    final mine = c.lastSenderId != null && c.lastSenderId == me;
    final text = (c.lastMessage ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          ChatAvatar(
            url: supplierSide ? c.buyer?.avatarUrl : c.supplier?.logoUrl,
            initials: supplierSide ? ChatAvatar.initialsOf(name) : '',
            online: supplierSide ? c.buyer?.isOnline : c.supplier?.isOnline,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text.raw(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 15, weight: unread ? FontWeight.w700 : FontWeight.w500, color: chatInk)),
                ),
                const SizedBox(width: 8),
                Text(chatListDate(c.lastMsgAt), style: AppTheme.body(size: 11.5, color: chatFaint)),
              ]),
              const SizedBox(height: 2),
              Row(children: [
                Expanded(
                  child: Text.raw(
                    c.lastMessage == null
                        ? tr('Démarrer la conversation')
                        : '${mine ? '${tr('Vous :')} ' : ''}${text.isEmpty ? tr('Pièce jointe') : text}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(
                        size: 13.5, weight: unread ? FontWeight.w600 : FontWeight.w400, color: unread ? chatInk : chatMute),
                  ),
                ),
                if (mine && c.lastStatus != null) ...[const SizedBox(width: 8), StatusMark(c.lastStatus!)],
                if (unread) ...[
                  const SizedBox(width: 8),
                  Container(
                    height: 19,
                    constraints: const BoxConstraints(minWidth: 19),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: chatOrange, borderRadius: BorderRadius.circular(10)),
                    child: Text.raw(c.unreadCount > 99 ? '99+' : '${c.unreadCount}',
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(fontSize: 11, height: 1.1, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Liste des discussions : recherche, Toutes / Non lus, états vides et réseau coupé.
class ConversationFilters extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onSearch;
  final bool unreadOnly;
  final ValueChanged<bool> onUnread;
  final int? all, unread;
  const ConversationFilters(
      {super.key, required this.hint, required this.onSearch, required this.unreadOnly, required this.onUnread, this.all, this.unread});

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool on, int? n, VoidCallback tap) => GestureDetector(
          onTap: tap,
          child: Container(
            height: 36,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration:
                BoxDecoration(color: on ? const Color(0xFFE9EBF0) : Colors.transparent, borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label,
                  style: AppTheme.body(size: 13.5, weight: on ? FontWeight.w600 : FontWeight.w500, color: on ? chatInk : chatMute)
                      .copyWith(height: 1.2)),
              if (n != null)
                Text.raw('  $n', style: AppTheme.body(size: 12.5, color: chatMute).copyWith(height: 1.2)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: chatBg, borderRadius: BorderRadius.circular(999)),
          child: Row(children: [
            const Icon(GsIcons.search, size: 17, color: chatFaint),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                onChanged: onSearch,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: tr(hint),
                    hintStyle: AppTheme.body(size: 14, color: chatFaint)),
                style: AppTheme.body(size: 14, color: chatInk),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          tab('Toutes', !unreadOnly, all, () => onUnread(false)),
          const SizedBox(width: 6),
          tab('Non lus', unreadOnly, unread, () => onUnread(true)),
        ]),
      ]),
    );
  }
}

/// Discussion ou liste impossible à charger (jamais de page blanche).
class ChatLoadError extends StatelessWidget {
  final VoidCallback onRetry;
  const ChatLoadError({super.key, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(GsIcons.wifiOff, size: 30, color: chatFaint),
            const SizedBox(height: 12),
            Text('Connexion impossible. On réessaie…',
                textAlign: TextAlign.center, style: AppTheme.body(size: 14, color: chatMute)),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onRetry,
              style: OutlinedButton.styleFrom(
                  shape: const StadiumBorder(), foregroundColor: chatInk, side: const BorderSide(color: chatLine)),
              child: const Text('Réessayer'),
            ),
          ]),
        ),
      );
}

class _Photo extends StatelessWidget {
  final ChatProduct p;
  const _Photo(this.p);
  @override
  Widget build(BuildContext context) {
    const empty = ColoredBox(color: Color(0xFFF3F4F6), child: Center(child: Icon(GsIcons.package, size: 22, color: chatMute)));
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 54,
        height: 54,
        child: p.image == null
            ? empty
            : CachedNetworkImage(
                cacheManager: AppImageCache.instance,
                imageUrl: p.image!,
                fit: BoxFit.cover,
                memCacheWidth: 200,
                fadeInDuration: Duration.zero,
                placeholder: (_, __) => const ColoredBox(color: Color(0xFFF3F4F6)),
                errorWidget: (_, __, ___) => empty,
              ),
      ),
    );
  }
}

/// Produit dont parle un message : photo + nom, ouvre la fiche.
class ChatProductCard extends StatelessWidget {
  final ChatProduct product;
  const ChatProductCard({super.key, required this.product});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: chatLine)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push(product.route),
            child: SizedBox(
              width: 250,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(children: [
                  _Photo(product),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.raw(product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 13, weight: FontWeight.w500, color: chatInk).copyWith(height: 1.3)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

String _money(num n) => n.toStringAsFixed(2).replaceAll('.', ',');

/// Au-dessus de la saisie : le produit dont le prochain message va parler.
class PendingProduct extends StatelessWidget {
  final ChatProduct product;
  final bool busy;
  final ValueChanged<String> onSend;
  final VoidCallback onClose;
  const PendingProduct({super.key, required this.product, required this.onSend, required this.onClose, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final p = product;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 12),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: chatLine))),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: Text('Prendre des renseignements sur ce produit :',
                maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12.5, color: chatMute)),
          ),
          IconButton(
              tooltip: tr('Fermer'),
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: const Icon(GsIcons.x, size: 18, color: chatFaint)),
        ]),
        Row(children: [
          _Photo(p),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (p.price > 0)
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: _money(p.price)),
                    const TextSpan(text: ' TND', style: TextStyle(fontSize: 11)),
                    if (p.oldPrice > p.price)
                      TextSpan(
                          text: '  ${_money(p.oldPrice)}',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: chatFaint,
                              decoration: TextDecoration.lineThrough)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 16, weight: FontWeight.w600, color: chatInk),
                ),
              Text.raw(p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 13, color: p.price > 0 ? chatMute : chatInk)),
            ]),
          ),
          const SizedBox(width: 10),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton(
              onPressed: busy
                  ? null
                  : () => onSend(tr('Bonjour, je suis intéressé par « {} ». Est-il disponible ?').replaceFirst('{}', p.name)),
              style: FilledButton.styleFrom(
                  backgroundColor: chatOrange,
                  shape: const StadiumBorder(),
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 18)),
              child: Text('Envoyer', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: Colors.white)),
            ),
          ),
        ]),
      ]),
    );
  }
}
