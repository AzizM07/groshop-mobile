// Barre du haut et menu ☰ de l'espace fournisseur (mêmes pages que le site sur téléphone).
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/links.dart';
import '../../core/supplier_mode.dart';
import '../../data/api/supplier_api.dart';
import '../../state/auth_provider.dart';
import '../../state/notif_inbox_provider.dart';
import '../account/account_switcher.dart';
import 'perf/perf_parts.dart';

Future<void> _logout(WidgetRef ref) => ref.read(authProvider.notifier).logout();

void backToSite(BuildContext context) {
  supplierBrowsing.value = true;
  context.go('/');
}

/// Page publique de la boutique, telle que les acheteurs la voient.
void openMyShop(BuildContext context, String slug) => context.push('/fournisseur/$slug');

class ShopAvatar extends ConsumerWidget {
  final double size;
  const ShopAvatar({super.key, this.size = 32});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logo = ref.watch(supplierProfileProvider).valueOrNull?.logoUrl;
    return (logo ?? '').isEmpty
        ? Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(color: Color(0xFFF3F4F6), shape: BoxShape.circle),
            child: Icon(GsIcons.store, size: size * .52, color: const Color(0xFF4B4F56)))
        : SThumb(logo, size: size, radius: size / 2, empty: GsIcons.store);
  }
}

class SupplierTopBar extends ConsumerWidget {
  /// Point orange sur ☰ : des messages attendent.
  final bool dot;
  const SupplierTopBar({super.key, this.dot = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(notifUnreadProvider);
    final p = ref.watch(supplierProfileProvider).valueOrNull;
    final slug = p?.slug ?? '';
    PopupMenuItem<String> item(String v, IconData i, String label, {Color? color}) => PopupMenuItem(
          value: v,
          height: 44,
          child: Row(children: [
            Icon(i, size: 17, color: color ?? sMute),
            const SizedBox(width: 11),
            Flexible(child: Text(label, style: sText(14, c: color ?? sInk))),
          ]),
        );
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Color(0xFFEEF0F2)))),
      child: Stack(alignment: Alignment.center, children: [
        GestureDetector(
          onTap: () => backToSite(context),   // logo : retour à l'accueil de GROSHOP
          child: Image.asset('assets/images/groshop_logo1.png', height: 28, cacheHeight: 112, semanticLabel: 'GROSHOP'),
        ),
        Row(children: [
          Stack(children: [
            IconButton(
                tooltip: tr('Ouvrir le menu'),
                onPressed: () => Scaffold.of(context).openDrawer(),
                icon: const Icon(GsIcons.menu, size: 23, color: Color(0xFF111827))),
            if (dot)
              const PositionedDirectional(
                  top: 11,
                  end: 10,
                  child: IgnorePointer(
                      child: CircleAvatar(radius: 5.5, backgroundColor: Colors.white, child: CircleAvatar(radius: 4, backgroundColor: sOrange)))),
          ]),
          const Spacer(),
          Stack(children: [
            IconButton(
                tooltip: 'Notifications',
                onPressed: () => context.push('/notifications'),
                icon: const Icon(GsIcons.bell, size: 22, color: Color(0xFF111827))),
            if (n > 0)
              PositionedDirectional(
                top: 4,
                end: 3,
                child: IgnorePointer(
                  child: Container(
                    height: 18,
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: sOrange, borderRadius: BorderRadius.circular(9)),
                    child: Text.raw(n > 9 ? '9+' : '$n',
                        textScaler: TextScaler.noScaling, style: sText(10.5, w: FontWeight.w700, c: Colors.white, h: 1)),
                  ),
                ),
              ),
          ]),
          PopupMenuButton<String>(
            tooltip: tr('Profil'),
            color: Colors.white,
            surfaceTintColor: Colors.white,
            position: PopupMenuPosition.under,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            constraints: const BoxConstraints(minWidth: 230, maxWidth: 290),
            onSelected: (v) {
              if (v == 'accounts') {
                showAccountSwitcher(context);
              } else if (v == 'logout') {
                _logout(ref);
              } else if (v == 'shop') {
                openMyShop(context, slug);
              } else {
                context.push(v);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                height: 56,
                child: Row(children: [
                  const ShopAvatar(size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text.raw((p?.companyName ?? '').isEmpty ? tr('Fournisseur') : p!.companyName,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(14, w: FontWeight.w500)),
                      if (slug.isNotEmpty) Text.raw('@$slug', maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(12, c: sMute)),
                    ]),
                  ),
                ]),
              ),
              const PopupMenuDivider(height: 8),
              item('/supplier/products/new', GsIcons.circlePlus, 'Ajouter un produit', color: sOrange),
              if (slug.isNotEmpty) item('shop', GsIcons.externalLink, 'Voir ma boutique'),
              item('/supplier/settings', GsIcons.settings, 'Paramètres'),
              item('accounts', GsIcons.users, 'Changer de compte'),
              const PopupMenuDivider(height: 8),
              item('logout', GsIcons.logOut, 'Déconnexion', color: const Color(0xFFEF4444)),
            ],
            child: const Padding(padding: EdgeInsets.symmetric(horizontal: 8, vertical: 7), child: ShopAvatar()),
          ),
        ]),
      ]),
    );
  }
}

class SupplierDrawer extends ConsumerWidget {
  final int index, orders, messages, notes;
  const SupplierDrawer({super.key, required this.index, this.orders = 0, this.messages = 0, this.notes = 0});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(supplierProfileProvider).valueOrNull;
    final slug = p?.slug ?? '', here = GoRouterState.of(context).uri.path;
    void go(VoidCallback f) {
      Scaffold.of(context).closeDrawer();
      f();
    }

    Widget row(IconData i, String label, VoidCallback onTap, {bool on = false, int count = 0, bool note = false, bool out = false, Color? color}) {
      final c = color ?? (on ? sOrange : const Color(0xFF374151));
      return Material(
        color: on ? sOrangeSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => go(onTap),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(children: [
              Icon(i, size: 20, color: color ?? (on ? sOrange : const Color(0xFF9CA3AF))),
              const SizedBox(width: 13),
              Expanded(child: Text(label, style: sText(14.5, w: on ? FontWeight.w500 : FontWeight.w400, c: c))),
              if (note) const NoteMark(),
              if (count > 0)
                Container(
                  height: 20,
                  constraints: const BoxConstraints(minWidth: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: sOrange, borderRadius: BorderRadius.circular(10)),
                  child: Text.raw(count > 99 ? '99+' : '$count', style: sText(11, w: FontWeight.w500, c: Colors.white, h: 1)),
                ),
              if (out) const Icon(GsIcons.arrowUpRight, size: 16, color: Color(0xFF9CA3AF)),
            ]),
          ),
        ),
      );
    }

    Widget tab(int i, IconData icon, String label, String route, {int count = 0, bool note = false}) =>
        row(icon, label, () => context.go(route), on: index == i, count: count, note: note);
    Widget page(IconData icon, String label, String route) => row(icon, label, () {
          if (here != route) context.push(route);
        }, on: here == route);
    Widget title(String t) =>
        Padding(padding: const EdgeInsetsDirectional.fromSTEB(10, 16, 10, 4), child: Text(t, style: sText(12, c: const Color(0xFF8B8A84))));

    return Drawer(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      width: (MediaQuery.sizeOf(context).width * .84).clamp(240, 320).toDouble(),
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(children: [
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 6, 12),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEEF0F2)))),
            child: Row(children: [
              const ShopAvatar(size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.raw((p?.companyName ?? '').isEmpty ? tr('Fournisseur') : p!.companyName,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(15.5, w: FontWeight.w500)),
                  if (slug.isNotEmpty)
                    InkWell(
                      onTap: () => go(() => openMyShop(context, slug)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: Text('Voir ma boutique', maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(12.5, c: sOrange))),
                        const SizedBox(width: 3),
                        const Icon(GsIcons.arrowUpRight, size: 13, color: sOrange),
                      ]),
                    ),
                ]),
              ),
              IconButton(
                  tooltip: tr('Fermer le menu'),
                  onPressed: () => Scaffold.of(context).closeDrawer(),
                  icon: const Icon(GsIcons.x, size: 20, color: sMute)),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(10, 12, 10, 12), children: [
              SButton('Ajouter un produit', icon: GsIcons.plus, main: true, onTap: () => go(() => context.push('/supplier/products/new'))),
              const SizedBox(height: 8),
              tab(0, GsIcons.layoutDashboard, 'Tableau de bord', '/supplier'),
              tab(2, GsIcons.package, 'Mes produits', '/supplier/products', note: notes > 0),
              tab(1, GsIcons.shoppingCart, 'Commandes', '/supplier/orders', count: orders),
              tab(3, GsIcons.messageSquare, 'Messages', '/supplier/messages', count: messages),
              title('Ventes'),
              tab(4, GsIcons.chartNoAxesColumn, 'Statistiques', '/supplier/stats'),
              page(GsIcons.star, 'Avis', '/supplier/reviews'),
              page(GsIcons.lockOpen, 'Accès accordés', '/supplier/access'),
              title('Ma boutique'),
              row(GsIcons.store, 'Modifier ma boutique', () => openExternal(context, '/supplier/shop'), out: true),
              page(GsIcons.megaphone, 'Publicités', '/supplier/ads'),
              page(GsIcons.creditCard, 'Abonnement', '/supplier/plan'),
              page(GsIcons.settings, 'Paramètres', '/supplier/settings'),
              const Divider(height: 21, color: Color(0xFFEEF0F2)),
              row(GsIcons.globe, 'Aller sur GROSHOP', () => backToSite(context)),
              row(GsIcons.users, 'Changer de compte', () => showAccountSwitcher(context)),
              row(GsIcons.logOut, 'Déconnexion', () => _logout(ref), color: const Color(0xFFEF4444)),
            ]),
          ),
          if (p != null && !p.badgeActive && p.verificationStatus != 'verified')
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Material(
                color: sOrange,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => go(() => context.push('/supplier/badge')),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 11, 11),
                    child: Row(children: [
                      const Icon(GsIcons.badgeCheck, size: 24, color: Colors.white),
                      const SizedBox(width: 11),
                      Expanded(child: Text('Obtenez le badge Vérifié', style: sText(13, w: FontWeight.w500, c: Colors.white, h: 1.3))),
                      const SizedBox(width: 8),
                      Container(
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                          child: Text('Obtenir', style: sText(12.5, w: FontWeight.w500, c: sOrange))),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
