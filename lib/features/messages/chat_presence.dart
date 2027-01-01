// CHAT_PRESENCE_V1 — commun au client et au fournisseur :
//   « En ligne il y a 12 min », « Répond en général en 20 min », « En train d'écrire… »,
//   le mot rassurant quand l'autre n'est pas connecté, et les réactions.
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../../data/models/messaging_models.dart';
import 'chat_parts.dart';

const _green = Color(0xFF0E9F6E);

String _fill(String key, Object n) => tr(key).replaceAll('{n}', '$n');

/// « En ligne », « En ligne il y a 12 min », « En ligne hier »…
String seenText(ChatPresence p) {
  if (p.isOnline) return tr('En ligne');
  if (p.lastSeen == null) return tr('Hors ligne');
  final d = p.lastSeen!.toLocal(), now = DateTime.now();
  final min = now.difference(d).inMinutes;
  if (min < 60) return _fill('En ligne il y a {n} min', min < 2 ? 2 : min);
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inHours / 24;
  if (days < .5 || min < 360) return _fill('En ligne il y a {n} h', min ~/ 60);
  if (days < 1.5) return tr('En ligne hier');
  if (days < 6.5) return _fill('En ligne il y a {n} jours', days.round());
  return _fill('En ligne le {n}', '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}');
}

String _delay(int m) {
  if (m < 5) return tr('quelques minutes');
  if (m < 55) return _fill('{n} min', (m / 5).ceil() * 5);
  final h = (m / 60).round();
  if (h < 24) return _fill('{n} h', h < 1 ? 1 : h);
  return h < 36 ? tr('1 jour') : _fill('{n} jours', (h / 24).round());
}

/// Sous le nom, en haut de la discussion. [extra] : ville du client.
class PresenceLines extends StatelessWidget {
  final ChatPresence? p;
  final String extra;
  const PresenceLines(this.p, {super.key, this.extra = ''});

  @override
  Widget build(BuildContext context) {
    final p = this.p;
    if (p == null) return const SizedBox(height: 16);
    final live = p.typing || p.isOnline;
    Widget line(String s, Color c, [FontWeight w = FontWeight.w400]) =>
        Text.raw(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, weight: w, color: c));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      p.typing
          ? line(tr("En train d'écrire…"), _green, FontWeight.w500)
          : line('${seenText(p)}${extra.isEmpty ? '' : ' · $extra'}', live ? _green : chatMute),
      if (p.replyMinutes != null) line(_fill('Répond en général en {n}', _delay(p.replyMinutes!)), chatMute),
    ]);
  }
}

/// Le mot à afficher en bas du fil, ou null : l'autre est absent et c'est à lui de répondre (ou rien n'est encore écrit).
String? awayText(ChatPresence? p, {required String name, required ChatMessage? last, required String? me, bool supplierSide = false}) {
  if (p == null || p.isOnline || p.typing) return null;
  if (last != null && (last.local != null || last.senderId != me)) return null;
  if (const ['quote_accepted', 'quote_rejected', 'order_cancelled'].contains(last?.messageType)) return null;
  if (supplierSide) return last == null ? null : _fill('{n} n’est pas connecté. Il verra votre message dès son retour.', name);
  if (p.lastSeen == null || DateTime.now().difference(p.lastSeen!).inDays > 14) {
    return _fill('{n} ne s’est pas connecté depuis un moment : la réponse peut prendre du temps. Vous serez prévenu dès qu’elle arrive.', name);
  }
  return [
    last == null
        ? _fill('{n} n’est pas connecté pour le moment. Écrivez-lui, il verra votre message dès son retour.', name)
        : last.isRead
            ? _fill('{n} a bien vu votre message.', name)
            : _fill('{n} n’est pas connecté pour le moment, mais votre message est bien envoyé.', name),
    if (p.replyMinutes != null) _fill('Réponse en général en {n}.', _delay(p.replyMinutes!)),
    if (last != null) tr('Vous serez prévenu dès sa réponse.'),
  ].join(' ');
}

class AwayNote extends StatelessWidget {
  final String text;
  const AwayNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          margin: const EdgeInsets.only(top: 4, bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(14)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 2), child: Icon(GsIcons.clock, size: 16, color: chatOrange)),
            const SizedBox(width: 9),
            Expanded(child: Text.raw(text, style: AppTheme.body(size: 13, color: const Color(0xFF4B5563)).copyWith(height: 1.45))),
          ]),
        ),
      );
}

/// Les réactions, posées sous la bulle.
class ReactionChips extends StatelessWidget {
  final List<ChatReaction> list;
  final VoidCallback onTap;
  const ReactionChips(this.list, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('Réagir'),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: chatLine),
              boxShadow: const [BoxShadow(color: Color(0x1A0F1419), blurRadius: 3, offset: Offset(0, 1))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final e in ChatReaction.emojis)
                if (list.any((r) => r.emoji == e))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Text.raw('$e${list.where((r) => r.emoji == e).length > 1 ? ' 2' : ''}',
                        textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 12.5, height: 1.2, color: chatInk)),
                  ),
            ]),
          ),
        ),
      );
}

/// Appui long sur un message : réagir, copier, signaler. Renvoie l'emoji choisi ('' = retirer), ou null.
Future<String?> showMessageMenu(BuildContext context, {required ChatMessage message, required String mine, VoidCallback? onReport}) {
  HapticFeedback.selectionClick();
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) {
      Widget row(IconData icon, String text, VoidCallback onTap) => InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(children: [
                Icon(icon, size: 20, color: chatInk),
                const SizedBox(width: 14),
                Expanded(child: Text(text, style: AppTheme.body(size: 15, color: chatInk))),
              ]),
            ),
          );
      return SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
            child: Row(children: [
              for (final e in ChatReaction.emojis)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: e == mine,
                    child: InkResponse(
                      radius: 28,
                      onTap: () => Navigator.pop(c, e == mine ? '' : e),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: e == mine ? chatMine : null, shape: BoxShape.circle),
                        child: Text.raw(e, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 27, height: 1.2)),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          const Divider(height: 1, color: chatLine),
          row(GsIcons.copy, 'Copier', () {
            Clipboard.setData(ClipboardData(text: message.content));
            Navigator.pop(c);
          }),
          if (onReport != null)
            row(GsIcons.flag, 'Signaler', () {
              Navigator.pop(c);
              onReport();
            }),
          const SizedBox(height: 6),
        ]),
      );
    },
  );
}
