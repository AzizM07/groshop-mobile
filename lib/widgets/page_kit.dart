import 'package:flutter/material.dart' hide Text;

import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/supplier_mode.dart';
import '../core/theme.dart';
import '../state/auth_provider.dart';
import '../features/shell/bottom_bar.dart';

const kInk = Color(0xFF0F1419);
const kMute = Color(0xFF6B7785);
const kFaint = Color(0xFF9AA3AE);
const kLine = Color(0xFFECEEF1);
const kPage = Color(0xFFF4F5F7);
const kOrange = Color(0xFFFF7A2B);

/// Page ouverte au-dessus des onglets : garde la barre du bas, comme le site.
class TabFrame extends StatelessWidget {
  final int index;
  final Widget child;
  final bool medical;
  const TabFrame({super.key, required this.child, this.index = 4, this.medical = false});

  /// Un fournisseur dans son espace n'a pas la barre des acheteurs.
  static bool _supplier(BuildContext context) =>
      !supplierBrowsing.value &&
      (ProviderScope.containerOf(context, listen: false).read(authProvider).valueOrNull?.isSupplier ?? false);

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: _supplier(context) ? child : MediaQuery.removePadding(context: context, removeBottom: true, child: child),
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 || _supplier(context)
            ? null
            : GsBottomBar(
                index: index,
                medical: medical,
                onTap: (i) => context.go(medical && i == 0 ? '/medical' : kBuyerTabs[i])),
      );
}

/// Barre de titre : retour, titre (et petit nombre), action à droite.
class PageBar extends StatelessWidget {
  final String title;
  final int? count;
  final Widget? trailing;
  final bool border;
  final String fallback;
  const PageBar(this.title, {super.key, this.count, this.trailing, this.border = true, this.fallback = '/dashboard'});

  @override
  Widget build(BuildContext context) => Container(
        height: 50,
        decoration: BoxDecoration(
            color: Colors.white, border: border ? const Border(bottom: BorderSide(color: kLine)) : null),
        padding: const EdgeInsetsDirectional.only(start: 2, end: 6),
        child: Row(children: [
          IconButton(
            tooltip: tr('Retour'),
            icon: const Icon(GsIcons.chevronLeft, size: 25, color: kInk),
            onPressed: () => context.canPop() ? context.pop() : context.go(fallback),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(text: title, children: [
                if (count != null && count! > 0)
                  TextSpan(text: '  $count', style: AppTheme.body(size: 13.5, color: kFaint)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.body(size: 18, weight: FontWeight.w600, color: kInk),
            ),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Le même en barre de Scaffold (laisse la place de l'heure en haut).
class PageAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final Widget? trailing;
  final String fallback;
  const PageAppBar(this.title, {super.key, this.trailing, this.fallback = '/supplier'});
  @override
  Size get preferredSize => const Size.fromHeight(50);
  @override
  Widget build(BuildContext context) => ColoredBox(
      color: Colors.white, child: SafeArea(bottom: false, child: PageBar(title, trailing: trailing, fallback: fallback)));
}

/// Petit bouton arrondi des listes (contour gris, rouge, ou plein orange).
enum PillTone { outline, danger, primary }

class PillButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final PillTone tone;
  final bool active;
  const PillButton(this.label, {super.key, this.onTap, this.tone = PillTone.outline, this.active = false});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, bd) = switch (tone) {
      PillTone.primary => (kOrange, Colors.white, kOrange),
      PillTone.danger => (Colors.white, const Color(0xFFDC2626), const Color(0xFFF3C4C4)),
      _ => active ? (const Color(0xFFFFF6EF), kOrange, kOrange) : (Colors.white, kInk, const Color(0xFFD5D9DE)),
    };
    return Opacity(
      opacity: onTap == null ? .6 : 1,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: BorderSide(color: bd)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 12.5, weight: tone == PillTone.primary ? FontWeight.w600 : FontWeight.w500, color: fg)
                    .copyWith(height: 1.2)),
          ),
        ),
      ),
    );
  }
}

/// Question en bas de l'écran (annuler, confirmer, supprimer). true = confirmé.
Future<bool> askSheet(BuildContext context,
    {required String title, required String confirm, String back = 'Annuler', bool danger = true, String? text}) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, textAlign: TextAlign.center, style: AppTheme.body(size: 16, weight: FontWeight.w600, color: kInk)),
          if (text != null) ...[
            const SizedBox(height: 6),
            Text(text, textAlign: TextAlign.center, style: AppTheme.body(size: 13.5, color: kMute)),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            style: FilledButton.styleFrom(
                backgroundColor: danger ? const Color(0xFFDC2626) : kOrange,
                minimumSize: const Size.fromHeight(47),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: Text(confirm, style: AppTheme.body(size: 15, weight: FontWeight.w600, color: Colors.white)),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.pop(c, false),
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(47),
                side: const BorderSide(color: Color(0xFFD5D9DE)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: Text(back, style: AppTheme.body(size: 15, weight: FontWeight.w500, color: kInk)),
          ),
        ]),
      ),
    ),
  );
  return r ?? false;
}

/// Liste de choix en bas de l'écran (tri, délai, quantité). null = fermée sans choisir.
Future<String?> pickOption(BuildContext context,
        {required String title, required List<(String, String)> options, required String value}) =>
    showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .75),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 6, 10),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: Text(title, style: AppTheme.body(size: 17, weight: FontWeight.w600, color: kInk))),
                IconButton(tooltip: tr('Fermer'), onPressed: () => Navigator.pop(c), icon: const Icon(GsIcons.x, size: 21, color: kMute)),
              ]),
              Flexible(
                child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                  for (final (k, label) in options)
                    InkWell(
                      onTap: () => Navigator.pop(c, k),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsetsDirectional.only(end: 14),
                        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F2F4)))),
                        child: Row(children: [
                          Expanded(
                              child: Text(label,
                                  style: AppTheme.body(size: 15, weight: k == value ? FontWeight.w600 : FontWeight.w400, color: kInk))),
                          if (k == value) const Icon(GsIcons.check, size: 20, color: kOrange),
                        ]),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
