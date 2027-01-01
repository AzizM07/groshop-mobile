// Changer de compte sans se déconnecter : la liste des comptes de ce téléphone.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../../state/accounts_provider.dart';
import '../../state/auth_provider.dart';
import '../../widgets/page_kit.dart';

const _orange = Color(0xFFFF8A00);

void openAddAccount(BuildContext context, {String email = ''}) =>
    context.push('/login?ajout=1${email.isEmpty ? '' : '&email=${Uri.encodeQueryComponent(email)}'}');

/// Feuille « Vos comptes » (menu fournisseur, page Compte, Paramètres, appui long sur l'onglet Compte).
Future<void> showAccountSwitcher(BuildContext context) {
  HapticFeedback.selectionClick();
  // Le menu d'où vient l'appui se referme : la feuille s'appuie sur l'app elle-même.
  final root = Navigator.of(context, rootNavigator: true).context;
  return showModalBottomSheet<void>(
    context: root,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _Sheet(host: root),
  );
}

class _Sheet extends ConsumerStatefulWidget {
  final BuildContext host;
  const _Sheet({required this.host});
  @override
  ConsumerState<_Sheet> createState() => _SheetState();
}

class _SheetState extends ConsumerState<_Sheet> {
  bool _edit = false;

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(accountsProvider);
    final me = ref.watch(authProvider).valueOrNull?.user?.id;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 6, 2),
            child: Row(children: [
              Expanded(child: Text('Vos comptes', style: AppTheme.body(size: 17, weight: FontWeight.w600, color: kInk))),
              if (list.length > 1)
                TextButton(
                    onPressed: () => setState(() => _edit = !_edit),
                    child: Text(_edit ? 'Terminé' : 'Modifier', style: AppTheme.body(size: 14, weight: FontWeight.w500, color: _orange))),
              IconButton(tooltip: tr('Fermer'), onPressed: () => Navigator.pop(context), icon: const Icon(GsIcons.x, size: 21, color: kMute)),
            ]),
          ),
          Flexible(child: SingleChildScrollView(child: AccountList(current: me, edit: _edit, host: widget.host, sheet: true))),
          const Divider(height: 1, color: kLine),
          InkWell(
            onTap: () {
              Navigator.pop(context);
              openAddAccount(widget.host);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(children: [
                Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(color: Color(0xFFFFF1E3), shape: BoxShape.circle),
                    child: const Icon(GsIcons.plus, size: 22, color: _orange)),
                const SizedBox(width: 13),
                Expanded(child: Text('Ajouter un compte', style: AppTheme.body(size: 15.5, weight: FontWeight.w500, color: kInk))),
              ]),
            ),
          ),
          if (list.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: Text('Les notifications de tous ces comptes arrivent sur ce téléphone.', style: AppTheme.body(size: 12.5, color: kMute)),
            ),
        ]),
      ),
    );
  }
}

/// Les comptes, un appui pour ouvrir. Sert aussi sur la page de connexion.
class AccountList extends ConsumerStatefulWidget {
  final String? current;
  final bool edit, sheet;
  final BuildContext? host;
  const AccountList({super.key, this.current, this.edit = false, this.sheet = false, this.host});
  @override
  ConsumerState<AccountList> createState() => _AccountListState();
}

class _AccountListState extends ConsumerState<AccountList> {
  String? _opening;

  Future<void> _open(SavedAccount a) async {
    if (_opening != null) return;
    if (a.userId == widget.current) {
      if (widget.sheet) Navigator.pop(context);
      return;
    }
    final host = widget.host ?? context;
    final router = GoRouter.of(host);
    setState(() => _opening = a.userId);
    final r = await ref.read(accountsProvider.notifier).open(a);
    if (mounted) {
      setState(() => _opening = null);
      if (widget.sheet && r != SwitchResult.offline) Navigator.pop(context);
    }
    switch (r) {
      case SwitchResult.done:
        // Depuis la page de connexion, le routeur ouvre tout seul la bonne page.
        if (widget.sheet) router.go(a.isSupplier ? '/supplier' : '/');
      case SwitchResult.expired:
        router.push('/login?ajout=1&email=${Uri.encodeQueryComponent(shownEmail(a.email))}');
      case SwitchResult.offline:
        if (mounted) setState(() => _error = 'Connexion impossible. Vérifiez votre internet et réessayez.');
    }
  }

  String? _error;

  Future<void> _remove(SavedAccount a) async {
    final ok = await askSheet(context,
        title: 'Retirer ${a.name} de ce téléphone ?', text: 'Le compte n’est pas supprimé : vous pourrez vous reconnecter.', confirm: 'Retirer');
    if (ok) await ref.read(accountsProvider.notifier).remove(a);
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(accountsProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final a in list) _row(a),
      if (_error != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
            child: Text(_error!, style: AppTheme.body(size: 13.5, color: const Color(0xFFDC2626)))),
    ]);
  }

  Widget _row(SavedAccount a) {
    final on = a.userId == widget.current;
    return Semantics(
      selected: on,
      button: true,
      child: InkWell(
        onTap: widget.edit ? null : () => _open(a),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(18, 9, 12, 9),
          child: Row(children: [
            AccountPhoto(a),
            const SizedBox(width: 13),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.raw(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 15.5, weight: FontWeight.w500, color: kInk)),
                Text.raw(shownEmail(a.email), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 13, color: kMute)),
                Text(a.expired && !on ? 'À reconnecter' : a.isSupplier ? 'Boutique' : 'Compte client',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 12.5, color: a.expired && !on ? _orange : kFaint)),
              ]),
            ),
            const SizedBox(width: 10),
            if (_opening == a.userId)
              const Padding(
                  padding: EdgeInsets.all(8), child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: _orange)))
            else if (on)
              const Padding(padding: EdgeInsets.all(8), child: Icon(GsIcons.circleCheck, size: 22, color: _orange))
            else if (widget.edit)
              IconButton(tooltip: tr('Retirer'), onPressed: () => _remove(a), icon: const Icon(GsIcons.trash2, size: 19, color: Color(0xFFDC2626)))
            else
              const Padding(padding: EdgeInsets.all(8), child: Icon(GsIcons.chevronRight, size: 18, color: kFaint)),
          ]),
        ),
      ),
    );
  }
}

class AccountPhoto extends StatelessWidget {
  final SavedAccount a;
  final double size;
  const AccountPhoto(this.a, {super.key, this.size = 46});
  @override
  Widget build(BuildContext context) {
    final letter = Text.raw(a.name.isEmpty ? '?' : a.name.characters.first.toUpperCase(),
        style: AppTheme.body(size: size * .38, weight: FontWeight.w600, color: _orange));
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(color: Color(0xFFFFF1E3), shape: BoxShape.circle),
      child: (a.photo ?? '').isEmpty
          ? letter
          : CachedNetworkImage(
              cacheManager: AppImageCache.instance,
              imageUrl: a.photo!,
              width: size,
              height: size,
              memCacheWidth: 180,
              fit: BoxFit.cover,
              placeholder: (_, __) => const SizedBox.shrink(),
              errorWidget: (_, __, ___) => Center(child: letter)),
    );
  }
}
