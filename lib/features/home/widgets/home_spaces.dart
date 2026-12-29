import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../../core/links.dart';
import '../../../core/supplier_mode.dart';
import '../../../core/theme.dart';
import '../../../state/auth_provider.dart';

/// Les espaces de GROSHOP (mêmes icônes et même ordre que le site mobile).
const _spaces = <String, (String, String)>{
  'resellers': ('/revendeurs', 'Revendeurs'),
  'medical': ('/medical', 'Médical'),
  'services': ('/services', '3D & services'),
  'sell': ('/devenir-fournisseur', 'Vendre'),
};

/// Une ligne d'icônes sous la bannière de l'accueil.
class HomeSpaces extends ConsumerWidget {
  const HomeSpaces({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supplier = ref.watch(authProvider.select((a) => a.valueOrNull?.isSupplier ?? false));
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final id in ['resellers', 'medical', 'services', 'sell'])
          Expanded(
            child: _Space(
              id: id,
              size: 44,
              // Un fournisseur vend déjà : « Vendre » ouvre son espace.
              onTap: id == 'sell' && supplier
                  ? () {
                      supplierBrowsing.value = false;
                      context.go('/supplier');
                    }
                  : null,
            ),
          ),
      ]),
    );
  }
}

/// Bloc « Nos espaces » en haut de l'onglet Catégories.
class SpacesGrid extends StatelessWidget {
  const SpacesGrid({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.only(bottom: 14),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF0F0F0)))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Nos espaces', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: const Color(0xFF0F1419))),
          const SizedBox(height: 10),
          const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _Space(id: 'resellers', size: 46)),
            Expanded(child: _Space(id: 'medical', size: 46)),
            Expanded(child: _Space(id: 'services', size: 46)),
          ]),
        ]),
      );
}

class _Space extends StatelessWidget {
  final String id;
  final double size;
  final VoidCallback? onTap;
  const _Space({required this.id, required this.size, this.onTap});

  @override
  Widget build(BuildContext context) {
    final (route, label) = _spaces[id]!;
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap ?? () => id == 'sell' ? openExternal(context, route) : context.push(route),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/images/space_$id.png', width: size, height: size, filterQuality: FilterQuality.medium),
          const SizedBox(height: 5),
          // Petits écrans : le libellé rétrécit au lieu d'être coupé
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label,
                maxLines: 1,
                style: AppTheme.body(size: 12, weight: FontWeight.w500, color: const Color(0xFF2B2F36)).copyWith(height: 1.25)),
          ),
        ]),
      ),
    );
  }
}
