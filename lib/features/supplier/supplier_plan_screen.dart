// lib/features/supplier/supplier_plan_screen.dart — GROSHOP mobile
// Choix du plan d'abonnement fournisseur. Remplace l'ancien écran « Stub ».
//  • plan gratuit : activé directement (POST /store/subscriptions/change/)
//  • plan payant : paiement dans l'app (D17, virement, espèces) — comme la page Abonnement du site
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/api/subscriptions_api.dart';
import '../../state/auth_provider.dart';
import '../../widgets/saved_list_kit.dart';
import 'plan_payment_sheet.dart';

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

  Future<void> _choose(SubPlan p, SubSubscription? mine) async {
    final currentPrice = mine?.plan?.priceTnd ?? 0;
    // Formule payante plus chère que l'actuelle → paiement (le serveur refuse le changement direct).
    if (p.priceTnd > 0 && (mine?.plan == null || p.priceTnd > currentPrice)) {
      final paid = await showPlanPaymentSheet(context, p);
      if (!paid || !mounted) return;
      ref.invalidate(latestPaymentProvider);
      ref.invalidate(mySubscriptionProvider);
      ref.invalidate(authProvider); // espèces : formule active tout de suite → accès à l'espace
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Paiement envoyé. Votre formule est activée dès sa vérification.')));
      return;
    }
    setState(() => _busy = p.id);
    try {
      await ref.read(subscriptionsApiProvider).changePlan(p.id);
      ref.invalidate(mySubscriptionProvider);
      ref.invalidate(authProvider); // le routeur laisse alors entrer dans l'espace fournisseur
      if (mounted) context.go('/supplier');
    } on PlanNeedsPayment {
      if (mounted) setState(() => _busy = null);
      final paid = await showPlanPaymentSheet(context, p);
      if (paid && mounted) {
        ref.invalidate(latestPaymentProvider);
        ref.invalidate(authProvider);
      }
      return;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is SubscriptionError ? e.message : 'Impossible de changer de plan. Réessayez.')));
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
          padding: const EdgeInsets.all(16) + EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
          children: [
            Consumer(builder: (context, ref, _) {
              final pay = ref.watch(latestPaymentProvider).valueOrNull;
              if (pay == null || (pay.status != 'pending' && pay.status != 'rejected')) {
                return const SizedBox.shrink();
              }
              final rejected = pay.status == 'rejected';
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: rejected ? const Color(0xFFFEF2F2) : const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text.raw(
                  rejected
                      ? '${tr('Paiement refusé')} (${pay.planName})${pay.note.isNotEmpty ? ' : ${pay.note}' : ''}'
                      : '${tr('Paiement en cours de vérification')} : ${pay.planName}',
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: rejected ? const Color(0xFFDC2626) : const Color(0xFF2563EB)),
                ),
              );
            }),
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
                    onPressed: (_busy != null || mine?.plan?.id == p.id) ? null : () => _choose(p, mine),
                    style: FilledButton.styleFrom(
                        backgroundColor: SavedColors.orange, minimumSize: const Size.fromHeight(46)),
                    child: _busy == p.id
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(mine?.plan?.id == p.id
                            ? 'Plan actuel'
                            : (p.priceTnd > (mine?.plan?.priceTnd ?? 0) ? 'Choisir et payer' : 'Choisir ce plan')),
                  ),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}
