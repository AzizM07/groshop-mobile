// lib/features/supplier/supplier_plan_screen.dart — GROSHOP mobile
// Choix du plan d'abonnement fournisseur. Remplace l'ancien écran « Stub ».
//  • plan gratuit : activé directement (POST /store/subscriptions/change/)
//  • plan payant : le paiement (ClicToPay) se fait sur le site → ouverture de /supplier/plan
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/links.dart';
import '../../data/api/subscriptions_api.dart';
import '../../state/auth_provider.dart';
import '../../widgets/saved_list_kit.dart';

class SupplierPlanScreen extends ConsumerStatefulWidget {
  const SupplierPlanScreen({super.key});
  @override
  ConsumerState<SupplierPlanScreen> createState() => _SupplierPlanScreenState();
}

class _SupplierPlanScreenState extends ConsumerState<SupplierPlanScreen> {
  String? _busy;

  String _price(double v) {
    final t = v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    return '$t DT';
  }

  Future<void> _choose(SubPlan p) async {
    if (p.priceTnd > 0) {
      await openExternal(context, '/supplier/plan');
      return;
    }
    setState(() => _busy = p.id);
    try {
      await ref.read(subscriptionsApiProvider).changePlan(p.id);
      ref.invalidate(mySubscriptionProvider);
      ref.invalidate(authProvider); // le routeur laisse alors entrer dans l'espace fournisseur
      if (mounted) context.go('/supplier');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de changer de plan. Réessayez.')));
      }
    }
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(plansProvider);
    final mine = ref.watch(mySubscriptionProvider).valueOrNull;

    return Scaffold(
      backgroundColor: SavedColors.bg,
      appBar: AppBar(
        title: const Text('Choisir un plan'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: () async {
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) context.go('/login');
            },
            child: const Text('Déconnexion'),
          ),
        ],
      ),
      body: plans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Impossible de charger les plans.'),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () => ref.invalidate(plansProvider), child: const Text('Réessayer')),
          ]),
        ),
        data: (list) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (mine?.plan != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('Plan actuel : ${mine!.plan!.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            for (final p in list)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: mine?.plan?.id == p.id ? SavedColors.orange : SavedColors.line),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(p.priceTnd > 0 ? '${_price(p.priceTnd)} / ${p.durationDays} jours' : 'Gratuit',
                      style: const TextStyle(fontSize: 16, color: SavedColors.orange, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text('Commission : ${p.commissionPct.toStringAsFixed(p.commissionPct % 1 == 0 ? 0 : 1)} %',
                      style: const TextStyle(color: SavedColors.mute)),
                  Text(p.maxProducts == null ? 'Produits illimités' : 'Jusqu’à ${p.maxProducts} produits',
                      style: const TextStyle(color: SavedColors.mute)),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: (_busy != null || mine?.plan?.id == p.id) ? null : () => _choose(p),
                    style: FilledButton.styleFrom(
                        backgroundColor: SavedColors.orange, minimumSize: const Size.fromHeight(46)),
                    child: _busy == p.id
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(mine?.plan?.id == p.id
                            ? 'Plan actuel'
                            : (p.priceTnd > 0 ? 'Choisir (paiement sur le site)' : 'Choisir ce plan')),
                  ),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}
