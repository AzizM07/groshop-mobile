// lib/features/supplier/supplier_plan_screen.dart — GROSHOP mobile
// Choix du plan d'abonnement fournisseur. Remplace l'ancien écran « Stub ».
//  • plan gratuit : activé directement (POST /store/subscriptions/change/)
//  • plan payant : paiement dans l'app (D17, virement, espèces) — comme la page Abonnement du site
import 'dart:async';
import 'package:groshop/core/gs_icons.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/dates.dart';
import '../../widgets/page_kit.dart' show PageAppBar;
import 'perf/perf_parts.dart';
import '../../data/api/subscriptions_api.dart';
import '../../data/models/supplier.dart';
import '../../state/auth_provider.dart';
import '../../widgets/saved_list_kit.dart';
import 'access_notice.dart';
import 'plan_payment_sheet.dart';

class SupplierPlanScreen extends ConsumerStatefulWidget {
  const SupplierPlanScreen({super.key});
  @override
  ConsumerState<SupplierPlanScreen> createState() => _SupplierPlanScreenState();
}

class _SupplierPlanScreenState extends ConsumerState<SupplierPlanScreen> {
  String? _busy;
  bool _change = false; // formule active : la liste s'ouvre à la demande
  Timer? _watch;

  @override
  void initState() {
    super.initState();
    // Espace fermé : il se rouvre tout seul dès que l'équipe valide le paiement ou débloque.
    _watch = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) ref.read(authProvider.notifier).syncSupplier();
    });
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  String _price(double v) {
    final t = v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    return '$t DT';
  }

  Future<void> _choose(SubPlan p, SubSubscription? mine) async {
    final currentPrice = mine?.plan?.priceTnd ?? 0;
    // Formule payante plus chère que l'actuelle → paiement (le serveur refuse le changement direct).
    // Même formule = renouvellement : payé aussi, les jours restants s'ajoutent.
    if (p.priceTnd > 0 && (mine?.plan == null || p.priceTnd > currentPrice || mine?.plan?.id == p.id)) {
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
    final active = mine?.plan != null && mine!.status == 'active';
    final sup = ref.watch(authProvider).valueOrNull?.supplier, access = sup?.access ?? const SupplierAccess();
    ref.listen(authProvider.select((a) => a.valueOrNull?.supplier?.hasActiveSubscription), (_, __) => ref.invalidate(mySubscriptionProvider));

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: PageAppBar(
        active || access.blocked ? 'Mon abonnement' : 'Choisir un plan',
        // Sans formule, l'espace est fermé : la déconnexion reste possible d'ici.
        trailing: active && !access.blocked
            ? null
            : TextButton(
                onPressed: () async {
                  await ref.read(authProvider.notifier).logout();
                  if (context.mounted) context.go('/login');
                },
                child: Text('Déconnexion', style: sText(14, w: FontWeight.w500, c: sOrange)),
              ),
      ),
      body: access.blocked
          ? ListView(
              padding: const EdgeInsets.all(16) + EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
              children: const [AccessBlocked(), DueCard()])
          : plans.when(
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
            const DueCard(),
            Consumer(builder: (context, ref, _) {
              final pay = ref.watch(latestPaymentProvider).valueOrNull;
              if (pay == null || (!const {'declared', 'pending', 'rejected'}.contains(pay.status) || (active && pay.status == 'rejected'))) {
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
            if (active) ...[
              _ActivePlan(mine),
              const SizedBox(height: 14),
              SButton(_change ? 'Masquer les formules' : list.any((p) => p.code.isNotEmpty) ? 'Renouveler ou changer de formule' : 'Changer de formule',
                  icon: _change ? GsIcons.chevronUp : GsIcons.refreshCw, onTap: () => setState(() => _change = !_change)),
              const SizedBox(height: 14),
            ],
            if (active && _change && list.any((p) => p.code.isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text("Les jours qui vous restent ne sont pas perdus : ils s'ajoutent à la formule choisie.", style: sText(13.5, c: sMute)),
              ),
            if (!active || _change) for (final p in list)
              if (p.code.isNotEmpty) _PlanCard(p, current: active && mine.plan?.id == p.id, busy: _busy == p.id, onTap: _busy != null ? null : () => _choose(p, mine)) else
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: mine?.plan?.id == p.id ? sOrange : SavedColors.line),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(p.priceTnd > 0 ? '${_price(p.priceTnd)} / ${p.durationDays} jours' : 'Gratuit',
                      style: const TextStyle(fontSize: 16, color: sOrange, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text('Commission : ${p.commissionPct.toStringAsFixed(p.commissionPct % 1 == 0 ? 0 : 1)} %',
                      style: const TextStyle(color: SavedColors.mute)),
                  Text(p.maxProducts == null ? 'Produits illimités' : 'Jusqu’à ${p.maxProducts} produits',
                      style: const TextStyle(color: SavedColors.mute)),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: (_busy != null || mine?.plan?.id == p.id) ? null : () => _choose(p, mine),
                    style: FilledButton.styleFrom(
                        backgroundColor: sOrange, minimumSize: const Size.fromHeight(46)),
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

String sponsoredText(int n) => n <= 0
    ? tr('Produit « Sponsorisé » offert')
    : n == 1
        ? tr('1 produit « Sponsorisé » offert par mois')
        : '$n ${tr('produits « Sponsorisé » offerts par mois')}';

// Essentiel, Pro, Premium : mêmes lignes que le site
class _PlanCard extends StatelessWidget {
  final SubPlan p;
  final bool current, busy;
  final VoidCallback? onTap;
  const _PlanCard(this.p, {required this.current, required this.busy, this.onTap});

  Widget _line(String t, {bool ok = true, bool strong = false}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(ok ? GsIcons.check : GsIcons.x, size: 16, color: ok ? const Color(0xFF22C55E) : const Color(0xFFC2C6CD)),
          ),
          const SizedBox(width: 9),
          Expanded(child: Text.raw(t, style: sText(14, w: strong ? FontWeight.w500 : FontWeight.w400, c: ok ? sInk : const Color(0xFFC2C6CD)))),
        ]),
      );

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: current || p.highlighted ? sOrange : SavedColors.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text.raw(p.name, style: sText(17, w: FontWeight.w500))),
            if (current || p.highlighted) Text(current ? 'Votre formule' : 'Populaire', style: sText(12.5, w: FontWeight.w500, c: current ? const Color(0xFF16A34A) : sOrange)),
          ]),
          const SizedBox(height: 8),
          Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 5, children: [
            Text.raw('${amount(p.priceTnd)} TND', style: sText(28, w: FontWeight.w500, h: 1.1)),
            Text.raw('/ ${tr(_cycle(p.durationDays))}', style: sText(14, c: sMute)),
          ]),
          if (p.description.isNotEmpty) ...[const SizedBox(height: 5), Text.raw(p.description, style: sText(13.5, c: sMute))],
          const SizedBox(height: 6),
          _line(p.maxProducts == null ? tr('Produits illimités') : tr('Jusqu’à ${p.maxProducts} produits'), strong: true),
          _line(sponsoredText(p.sponsored), ok: p.sponsored > 0, strong: p.sponsored > 0),
          if (p.commissionPct == 0) _line(tr('0 % de commission')),
          for (final f in p.features) _line(f),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
                backgroundColor: sOrange, minimumSize: const Size.fromHeight(46), shape: const StadiumBorder()),
            child: busy
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(current ? 'Renouveler' : 'Choisir cette formule', textAlign: TextAlign.center),
          ),
        ]),
      );
}

String _cycle(int d) => switch (d) { 30 => 'mois', 90 => 'trimestre', 365 => 'an', _ => '$d jours' };

class _ActivePlan extends StatelessWidget {
  final SubSubscription sub;
  const _ActivePlan(this.sub);
  @override
  Widget build(BuildContext context) {
    final p = sub.plan!, end = DateTime.tryParse(sub.expiresAt ?? '')?.toLocal();
    final left = end == null ? null : (end.difference(DateTime.now()).inHours / 24).ceil().clamp(0, 9999).toInt();
    // Durée réellement accordée (6 mois, 1 an…), pas celle du plan
    final begin = DateTime.tryParse(sub.startedAt ?? '');
    final total = end != null && begin != null ? end.difference(begin).inDays : p.durationDays;
    final soon = left != null && left <= 7, col = soon ? sOrange : const Color(0xFF22C55E);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: sBox(r: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFECFDF3), borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const CircleAvatar(radius: 3.5, backgroundColor: Color(0xFF22C55E)),
                  const SizedBox(width: 6),
                  Text('Active', style: sText(12.5, w: FontWeight.w500, c: const Color(0xFF16A34A))),
                ]),
              ),
              const SizedBox(height: 10),
              Text(p.name, style: sText(22, w: FontWeight.w500)),
              Text.raw(sub.free ? tr('Accès offert par GROSHOP') : p.priceTnd > 0 ? '${amount(p.priceTnd)} TND / ${tr(_cycle(p.durationDays))}' : tr('Gratuit'),
                  style: sText(14, c: sMute)),
            ]),
          ),
          if (left != null)
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text.raw('$left', style: sText(30, w: FontWeight.w500, c: soon ? sOrange : sInk, h: 1)),
              const SizedBox(height: 4),
              Text('jours restants', style: sText(13, c: sMute)),
            ]),
        ]),
        if (left != null && total > 0) ...[
          const SizedBox(height: 20),
          ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                  minHeight: 6, value: (left / total).clamp(0, 1).toDouble(), color: col, backgroundColor: const Color(0xFFEEF0F2))),
        ],
        const SizedBox(height: 10),
        end == null
            ? Text("Pas de date d'expiration", style: sText(13.5, c: sMute))
            : Text.raw('${tr('Expire le')} ${longDate(end).split(' ').skip(1).join(' ')} ${end.year}', style: sText(13.5, c: sMute)),
        if (soon)
          Container(
            margin: const EdgeInsets.only(top: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: sOrangeSoft, borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(GsIcons.clock, size: 16, color: sOrange),
              const SizedBox(width: 10),
              Expanded(
                  child: Text("Votre formule expire bientôt. À l'expiration, vos produits ne seront plus visibles jusqu'au renouvellement.",
                      style: sText(13.5, h: 1.45))),
            ]),
          ),
        if (p.features.isNotEmpty) ...[
          const Divider(height: 32, color: sLine),
          Text('Inclus dans votre formule', style: sText(13, c: sMute)),
          for (final f in [
            if (p.code.isNotEmpty) p.maxProducts == null ? tr('Produits illimités') : tr('Jusqu’à ${p.maxProducts} produits'),
            if (p.sponsored > 0) sponsoredText(p.sponsored),
            if (p.code.isNotEmpty && p.commissionPct == 0) tr('0 % de commission'),
            ...p.features,
          ])
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(GsIcons.check, size: 16, color: Color(0xFF22C55E)),
                const SizedBox(width: 10),
                Expanded(child: Text.raw(f, style: sText(14, h: 1.35))),
              ]),
            ),
        ],
      ]),
    );
  }
}
