import 'package:groshop/core/gs_icons.dart';
import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/push_service.dart';
import '../../core/theme.dart';
import '../../data/api/supplier_api.dart';
import '../../data/models/messaging_models.dart';
import '../../state/auth_provider.dart';
import '../../state/conversation_provider.dart';
import '../../state/notif_inbox_provider.dart';
import 'perf/perf_parts.dart' show NoteMark;
import 'access_notice.dart';
import 'supplier_plan_screen.dart' show SupplierPlanScreen;
import 'supplier_menu.dart';

const _orange = Color(0xFFFF8A00); // même orange que le dashboard
const _idleIcon = Color(0xFF9AA1AB);
const _idleText = Color(0xFF5F5E5A);
const _line = Color(0xFFECEAE4);

/// Couleur + icône par type de notification (comme supplierNotifyKinds.js du site).
const _kinds = <String, (Color, IconData)>{
  'ok': (Color(0xFF16A34A), GsIcons.check),
  'cmd': (Color(0xFFFF8A00), GsIcons.shoppingBag),
  'msg': (Color(0xFF2563EB), GsIcons.messageCircle),
  'ko': (Color(0xFFDC2626), GsIcons.x),
  'info': (Color(0xFF6B7785), GsIcons.bell),
};

/// Coque fournisseur, comme le site sur téléphone : barre du haut (menu, logo, cloche, profil),
/// contenu, barre du bas (Accueil / Commandes / Produits / Messages / Stats).
/// Chaque page passe `index` ; -1 = page du menu, aucun onglet allumé.
///
/// ⭐ Déc. 2026 — « en direct », comme l'espace fournisseur du site :
///   • notification reçue app ouverte → bandeau en haut (au lieu d'une notification système)
///     et rafraîchissement des commandes / messages / produits ;
///   • secours sans notification : vérification toutes les 60 s, bandeau quand le nombre
///     de commandes en attente ou de messages non lus AUGMENTE ;
///   • pastilles sur « Commandes » (en attente) et « Messages » (non lus).
class SupplierShell extends ConsumerStatefulWidget {
  final int index;
  final Widget child;
  const SupplierShell({super.key, required this.index, required this.child});

  static const _tabs = <({IconData icon, String label, String route})>[
    (icon: GsIcons.navHome, label: 'Accueil', route: '/supplier'),
    (icon: GsIcons.navOrders, label: 'Commandes', route: '/supplier/orders'),
    (icon: GsIcons.navProducts, label: 'Produits', route: '/supplier/products'),
    (icon: GsIcons.navMessages, label: 'Messages', route: '/supplier/messages'),
    (icon: GsIcons.navStats, label: 'Stats', route: '/supplier/stats'),
  ];

  @override
  ConsumerState<SupplierShell> createState() => _SupplierShellState();
}

class _SupplierShellState extends ConsumerState<SupplierShell> with WidgetsBindingObserver {
  // Gardés entre les pages (chaque onglet recrée la coque).
  static int? _lastPending;
  static int? _lastUnread;
  static DateTime? _lastPushAt;
  static DateTime? _lastSync;
  static String? _countsOf; // compte auquel ces nombres appartiennent

  Timer? _poll;
  Timer? _hide;
  InAppNotice? _notice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PushService.instance.ticks.addListener(_onPush);
    PushService.instance.inApp.addListener(_onNotice);
    _startPoll();
    // SUPPLIER_ACCESS_V1 : changer d'onglet suffit pour voir un blocage ou un nouveau montant.
    final now = DateTime.now();
    if (_lastSync == null || now.difference(_lastSync!) > const Duration(seconds: 15)) {
      _lastSync = now;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(authProvider.notifier).syncSupplier();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PushService.instance.ticks.removeListener(_onPush);
    PushService.instance.inApp.removeListener(_onNotice);
    _poll?.cancel();
    _hide?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshAll();
      _startPoll();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
      _poll = null;
    }
  }

  void _startPoll() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => _refreshAll());
  }

  bool get _loggedIn => ref.read(authProvider).valueOrNull?.user != null;

  void _refreshAll() {
    if (!mounted || !_loggedIn) return;
    ref.read(authProvider.notifier).syncSupplier();
    ref.invalidate(supplierOrdersProvider);
    ref.invalidate(productNotesProvider);
    ref.invalidate(notifInboxProvider);
    ref.read(conversationsProvider.notifier).refresh();
  }

  void _onPush() {
    if (!mounted || !_loggedIn) return;
    _lastPushAt = DateTime.now();
    ref.read(authProvider.notifier).syncSupplier();
    ref.invalidate(supplierOrdersProvider);
    ref.read(conversationsProvider.notifier).refresh();
    ref.invalidate(supplierMyProductsProvider);
    ref.invalidate(supplierProfileProvider);
    ref.invalidate(productNotesProvider);
    ref.invalidate(notifInboxProvider);
  }

  void _onNotice() {
    final n = PushService.instance.inApp.value;
    if (n == null || !mounted) return;
    _show(n);
  }

  void _show(InAppNotice n) {
    _hide?.cancel();
    setState(() => _notice = n);
    _hide = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  /// Secours sans notification push : un bandeau quand un compteur augmente.
  void _watchCounts(int pending, int unread) {
    final recentPush = _lastPushAt != null && DateTime.now().difference(_lastPushAt!) < const Duration(seconds: 90);
    final prevP = _lastPending, prevU = _lastUnread;
    _lastPending = pending;
    _lastUnread = unread;
    if (recentPush) return;
    if (prevP != null && pending > prevP) {
      final d = pending - prevP;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _show(InAppNotice(
            title: d > 1 ? '$d nouvelles commandes' : 'Nouvelle commande',
            body: 'À confirmer dans Commandes.',
            link: '/supplier/orders',
            kind: 'cmd',
          ));
        }
      });
    } else if (prevU != null && unread > prevU) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _show(InAppNotice(
            title: 'Nouveau message',
            body: 'Un acheteur vous a écrit.',
            link: '/supplier/messages',
            kind: 'msg',
          ));
        }
      });
    }
  }

  void _openNotice(InAppNotice n) {
    _hide?.cancel();
    setState(() => _notice = null);
    final link = (n.link ?? '').trim();
    if (PushService.instance.isOther(n.account)) {
      PushService.instance.openLink(link, account: n.account); // une autre de ses boutiques
      return;
    }
    if (link.isEmpty) return;
    // Lien d'un onglet de l'espace fournisseur : on y va directement.
    final path = Uri.tryParse(link)?.path ?? link;
    if (SupplierShell._tabs.any((t) => t.route == path)) {
      context.go(path);
    } else {
      PushService.instance.openLink(link);
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(supplierOrdersProvider).valueOrNull;
    final convs = ref.watch(conversationsProvider).valueOrNull;
    final pending = orders?.where((o) => o.status == 'pending').length ?? 0;
    var unread = 0;
    for (final Conversation c in convs ?? const <Conversation>[]) {
      if (c.unreadCount > 0) unread++; // discussions à lire, comme le site
    }
    final uid = ref.watch(authProvider.select((a) => a.valueOrNull?.user?.id));
    if (uid != _countsOf) {
      // Autre boutique : ses commandes en attente ne sont pas « nouvelles ».
      _countsOf = uid;
      _lastPending = _lastUnread = null;
    }
    if (orders != null && convs != null) _watchCounts(pending, unread);

    // Dossier validé (ou refusé) pendant que l'app est ouverte : l'accès suit tout de suite.
    ref.listen(supplierProfileProvider, (_, next) {
      final s = next.valueOrNull?.verificationStatus, mine = ref.read(authProvider).valueOrNull?.supplier?.verificationStatus;
      if (s != null && mine != null && s != mine) ref.read(authProvider.notifier).refreshMe();
    });
    final badges = <int, int>{1: pending, 3: unread};
    final notes = ref.watch(productNotesProvider).valueOrNull?.length ?? 0;
    final notice = _notice;

    return Scaffold(
      backgroundColor: Colors.white,
      drawer: SupplierDrawer(index: widget.index, orders: pending, messages: unread, notes: notes),
      body: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              bottom: false,
              child: Column(children: [
                SupplierTopBar(dot: unread > 0),
                AccessBar(button: widget.child is! SupplierPlanScreen),
                PayWindow(enabled: widget.child is! SupplierPlanScreen), // PAY_LOCK_V1
                Expanded(child: widget.child),
              ]),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: MediaQuery.viewPaddingOf(context).top + 8,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, a) => SlideTransition(
                position: Tween(begin: const Offset(0, -0.4), end: Offset.zero).animate(a),
                child: FadeTransition(opacity: a, child: child),
              ),
              child: notice == null
                  ? const SizedBox.shrink(key: ValueKey('none'))
                  : _NoticeCard(
                      key: ValueKey(notice.at.microsecondsSinceEpoch),
                      notice: notice,
                      onTap: () => _openNotice(notice),
                      onClose: () {
                        _hide?.cancel();
                        setState(() => _notice = null);
                      },
                    ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: _line)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 58,
            child: Row(
              children: [
                for (var i = 0; i < SupplierShell._tabs.length; i++)
                  _Tab(
                    icon: SupplierShell._tabs[i].icon,
                    label: SupplierShell._tabs[i].label,
                    active: i == widget.index,
                    badge: badges[i] ?? 0,
                    note: i == 2 && notes > 0,
                    onTap: () {
                      if (i == widget.index) return;
                      context.go(SupplierShell._tabs[i].route);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final InAppNotice notice;
  final VoidCallback onTap;
  final VoidCallback onClose;
  const _NoticeCard({super.key, required this.notice, required this.onTap, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final k = _kinds[notice.kind] ?? _kinds['info']!;
    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: const Color(0x33000000),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: k.$1.withOpacity(0.12), shape: BoxShape.circle),
                child: Icon(k.$2, size: 19, color: k.$1),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (notice.title.isNotEmpty)
                      Text(notice.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: const Color(0xFF16161D))),
                    if (notice.body.isNotEmpty)
                      Text(notice.body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 12.5, color: const Color(0xFF6B7280))),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(GsIcons.x, size: 18, color: Color(0xFF9CA3AF)),
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final int badge;
  final bool note;
  final VoidCallback onTap;
  const _Tab({required this.icon, required this.label, required this.active, required this.onTap, this.badge = 0, this.note = false});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 23, color: active ? _orange : _idleIcon),
                if (note)
                  const PositionedDirectional(
                    top: -6,
                    start: 14,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: Padding(padding: EdgeInsets.all(2), child: NoteMark(size: 16)),
                    ),
                  ),
                if (badge > 0)
                  PositionedDirectional(
                    top: -5,
                    end: -10,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 17),
                      height: 17,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _orange,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Text.raw(badge > 99 ? '99+' : '$badge',
                          style: AppTheme.body(size: 9.5, weight: FontWeight.w800, color: Colors.white)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 10.5, weight: active ? FontWeight.w500 : FontWeight.w400, color: active ? _orange : _idleText)),
          ],
        ),
      ),
    );
  }
}
