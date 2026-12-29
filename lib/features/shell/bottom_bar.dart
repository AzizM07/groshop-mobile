import 'package:groshop/core/gs_icons.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../account/account_switcher.dart';
import '../../core/theme.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';
import '../../state/unread_provider.dart';

const _active = Color(0xFFFF7A2B);
const _idle = Color(0xFF6B7785);

/// Routes des 5 onglets, dans l'ordre de la barre.
const kBuyerTabs = ['/', '/categories', '/dashboard/messages', '/panier', '/dashboard'];

/// Barre du bas acheteur, la même que le site mobile.
/// [index] = onglet affiché (-1 = aucun : recherche, espaces…).
class GsBottomBar extends ConsumerWidget {
  final int index;
  final ValueChanged<int> onTap;

  /// GROSHOP Médical : « Accueil » reste dans l'espace, pas d'onglet Catégories.
  final bool medical;
  const GsBottomBar({super.key, required this.index, required this.onTap, this.medical = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider.select((c) => c.count));
    final unread = ref.watch(unreadMessagesProvider);
    final logged = ref.watch(authProvider.select((a) => a.valueOrNull?.isAuthenticated ?? false));
    final tabs = <(IconData, String, int)>[
      (GsIcons.house, medical ? 'GROSHOP Médical' : 'Accueil', 0),
      (GsIcons.layoutGrid, 'Catégories', 0),
      (GsIcons.messageCircle, 'Messages', unread),
      (GsIcons.shoppingCart, 'Panier', cart),
      (GsIcons.user, logged ? 'Compte' : 'Connexion', 0),
    ];
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE8EAED), width: .5)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Row(children: [
            for (var i = 0; i < tabs.length; i++)
              if (!medical || i != 1) Expanded(
                child: InkResponse(
                  onTap: () => onTap(i),
                  // Appui long sur « Compte » : changer de compte.
                  onLongPress: i == 4 && logged ? () => showAccountSwitcher(context) : null,
                  radius: 34,
                  child: _tab(tabs[i], i == index),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _tab((IconData, String, int) t, bool on) {
    final color = on ? _active : _idle;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Stack(clipBehavior: Clip.none, children: [
        Icon(t.$1, size: 22, color: color),
        if (t.$3 > 0) PositionedDirectional(top: -6, end: -10, child: CountDot(t.$3, color: const Color(0xFFE5322D))),
      ]),
      const SizedBox(height: 3),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(t.$2,
            maxLines: 1,
            style: AppTheme.body(size: 10.5, weight: on ? FontWeight.w700 : FontWeight.w500, color: color).copyWith(height: 1.2)),
        ),
      ),
    ]);
  }
}

/// Pastille avec un nombre (« 99+ » au maximum).
class CountDot extends StatelessWidget {
  final int count;
  final Color color;
  const CountDot(this.count, {super.key, this.color = const Color(0xFFFF7A00)});

  @override
  Widget build(BuildContext context) => Container(
        height: 17,
        constraints: const BoxConstraints(minWidth: 17),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(9)),
        child: Text.raw(count > 99 ? '99+' : '$count',
            textScaler: TextScaler.noScaling,
            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, height: 1.1)),
      );
}
