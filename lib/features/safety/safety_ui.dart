import 'package:groshop/core/gs_icons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/i18n/i18n.dart';
import '../../core/theme.dart';
import '../../data/api/account_api.dart';
import '../../data/api/safety_api.dart';
import '../../state/conversation_provider.dart';
import '../../widgets/saved_list_kit.dart';

const _reasons = <(String, String)>[
  ('spam', 'Spam ou publicité'),
  ('harassment', 'Harcèlement ou insultes'),
  ('inappropriate', 'Contenu inapproprié'),
  ('scam', 'Arnaque ou fraude'),
  ('other', 'Autre'),
];

/// Ouvre la feuille « Signaler ». targetType : message | conversation | user | review | question | answer.
/// Affiche un message de remerciement une fois le signalement envoyé.
Future<void> showReportSheet(
  BuildContext context, {
  required String targetType,
  required String targetId,
  String title = 'Signaler ce contenu',
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _ReportSheet(targetType: targetType, targetId: targetId, title: title),
  );
  if (sent == true) {
    messenger.showSnackBar(const SnackBar(
      content: Text('Merci, votre signalement a été envoyé. Notre équipe va l\'examiner.'),
    ));
  }
}

class _ReportSheet extends ConsumerStatefulWidget {
  final String targetType, targetId, title;
  const _ReportSheet({required this.targetType, required this.targetId, required this.title});
  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _comment = TextEditingController();
  String _reason = '';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _reason.isEmpty) return;
    setState(() { _busy = true; _error = null; });
    final navigator = Navigator.of(context);
    try {
      await ref.read(safetyApiProvider).report(
            targetType: widget.targetType,
            targetId: widget.targetId,
            reason: _reason,
            comment: _comment.text.trim(),
          );
      if (mounted) navigator.pop(true);
    } catch (e) {
      var msg = 'Impossible d\'envoyer le signalement. Réessayez.';
      if (e is DioException) {
        if (e.response?.statusCode == 401) {
          msg = 'Connectez-vous pour signaler un contenu.';
        } else {
          msg = AccountApi.messageOf(e.response?.data) ?? msg;
        }
      }
      if (mounted) setState(() { _error = msg; _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(
              child: Container(width: 36, height: 4,
                  decoration: BoxDecoration(color: SavedColors.line, borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: 14),
            Text(widget.title, style: AppTheme.body(size: 18, weight: FontWeight.w700, color: SavedColors.ink)),
            const SizedBox(height: 4),
            Text('Pourquoi signalez-vous ce contenu ?',
                style: AppTheme.body(size: 13.5, color: SavedColors.mute)),
            const SizedBox(height: 8),
            for (final r in _reasons)
              InkWell(
                onTap: _busy ? null : () => setState(() => _reason = r.$1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(children: [
                    Icon(_reason == r.$1 ? Icons.radio_button_checked : GsIcons.circle,
                        size: 22, color: _reason == r.$1 ? SavedColors.orange : SavedColors.faint),
                    const SizedBox(width: 12),
                    Expanded(child: Text(r.$2, style: AppTheme.body(size: 15, color: SavedColors.ink))),
                  ]),
                ),
              ),
            const SizedBox(height: 6),
            TextField(
              controller: _comment,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                hintText: tr('Détails (facultatif)'),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text.raw(_error!, style: AppTheme.body(size: 13, color: SavedColors.danger)),
              ),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                  child: const Text('Annuler'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: (_busy || _reason.isEmpty) ? null : _submit,
                  style: FilledButton.styleFrom(backgroundColor: SavedColors.orange),
                  child: Text(_busy ? 'Envoi…' : 'Signaler'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Paramètres › Utilisateurs bloqués : liste + bouton « Débloquer ».
class BlockedUsersScreen extends ConsumerStatefulWidget {
  const BlockedUsersScreen({super.key});
  @override
  ConsumerState<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends ConsumerState<BlockedUsersScreen> {
  List<BlockedUser>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _failed = false; _items = null; });
    try {
      final list = await ref.read(safetyApiProvider).blocked();
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _unblock(BlockedUser u) async {
    try {
      await ref.read(safetyApiProvider).unblockUser(u.userId);
      ref.invalidate(conversationsProvider);
      if (mounted) setState(() => _items = _items?.where((x) => x.userId != u.userId).toList());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible de débloquer. Réessayez.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: SavedColors.bg,
      body: SafeArea(
        child: Column(children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 14, 8),
            child: Row(children: [
              IconButton(
                icon: const Icon(GsIcons.arrowLeft, color: SavedColors.ink),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Text('Utilisateurs bloqués',
                  style: AppTheme.body(size: 21, weight: FontWeight.w700, color: SavedColors.ink)),
            ]),
          ),
          Expanded(
            child: _failed
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Chargement impossible.', style: AppTheme.body(size: 14, color: SavedColors.mute)),
                      TextButton(onPressed: _load, child: const Text('Réessayer')),
                    ]),
                  )
                : items == null
                    ? const Center(child: CircularProgressIndicator())
                    : items.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Text('Aucun utilisateur bloqué.',
                                  textAlign: TextAlign.center,
                                  style: AppTheme.body(size: 14.5, color: SavedColors.mute)),
                            ),
                          )
                        : ListView(children: [
                            Container(
                              margin: const EdgeInsets.only(top: 8),
                              color: Colors.white,
                              child: Column(children: [
                                for (final u in items)
                                  Container(
                                    padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 8, 6),
                                    decoration: const BoxDecoration(
                                      border: Border(bottom: BorderSide(color: SavedColors.line)),
                                    ),
                                    child: Row(children: [
                                      const Icon(GsIcons.ban, size: 21, color: SavedColors.ink),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Text.raw(u.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTheme.body(size: 15, color: SavedColors.ink)),
                                      ),
                                      TextButton(onPressed: () => _unblock(u), child: const Text('Débloquer')),
                                    ]),
                                  ),
                              ]),
                            ),
                          ]),
          ),
        ]),
      ),
    );
  }
}
