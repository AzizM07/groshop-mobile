// lib/features/supplier/access_notice.dart — GROSHOP mobile (SUPPLIER_ACCESS_V1), comme le site
//   • AccessBar     : bandeau permanent « Abonnement pas encore payé » en haut de l'espace fournisseur ;
//   • DueCard       : ce qu'il reste à payer et comment payer (page Abonnement) ;
//   • AccessBlocked : écran affiché quand GROSHOP a bloqué l'accès.
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/dates.dart';
import '../../data/api/subscriptions_api.dart';
import '../../data/models/supplier.dart';
import '../../state/auth_provider.dart';
import 'perf/perf_parts.dart';

const _red = Color(0xFFE5484D);
const _support = '21693616162'; // même numéro que le site

SupplierAccess _access(WidgetRef ref) =>
    ref.watch(authProvider.select((a) => a.valueOrNull?.supplier?.access)) ?? const SupplierAccess();

String _amount(double v) => v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '').replaceAll('.', ',');
String _day(DateTime d) => '${longDate(d).split(' ').skip(1).join(' ')} ${d.year}';

String _dueText(SupplierAccess a) {
  final n = _amount(a.due), at = a.dueAt;
  var t = tr('Il reste {n} TND à payer.');
  if (at != null) t = a.late ? tr('Il reste {n} TND à payer. La date limite était le {d}.') : tr('Il reste {n} TND à payer avant le {d}.');
  return t.replaceAll('{n}', n).replaceAll('{d}', at == null ? '' : _day(at));
}

Future<void> _whatsapp(String text) async {
  await launchUrl(Uri.parse('https://wa.me/$_support?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
}

class AccessBar extends ConsumerWidget {
  /// Page Abonnement : pas de bouton, la page explique déjà.
  final bool button;
  const AccessBar({super.key, this.button = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = _access(ref);
    if (a.due <= 0) return const SizedBox.shrink();
    final c = a.late ? _red : sOrange;
    return Material(
      color: a.late ? const Color(0xFFFEF2F2) : const Color(0xFFFFF6EA),
      child: InkWell(
        onTap: button ? () => context.push('/supplier/plan') : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: a.late ? const Color(0xFFFBDCDC) : const Color(0xFFFFE6C2)))),
          child: Row(children: [
            Icon(GsIcons.wallet, size: 19, color: c),
            const SizedBox(width: 11),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Abonnement pas encore payé', style: sText(13, w: FontWeight.w600, h: 1.35)),
                Text.raw(_dueText(a), style: sText(13, h: 1.35)),
              ]),
            ),
            if (button) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                constraints: const BoxConstraints(maxWidth: 130),
                decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(99)),
                child: Text('Payer', maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(12.5, w: FontWeight.w600, c: Colors.white, h: 1.2)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class DueCard extends ConsumerWidget {
  const DueCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = _access(ref);
    if (a.due <= 0) return const SizedBox.shrink();
    final info = ref.watch(payInfoProvider).valueOrNull;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: sBox(r: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Abonnement pas encore payé', style: sText(14, c: sMute)),
        Text.raw('${_amount(a.due)} TND', style: sText(28, w: FontWeight.w500, c: a.late ? _red : sOrange, h: 1.3)),
        Text.raw('${_dueText(a)} ${tr('Payez en espèces à notre équipe, par D17 ou par virement.')}', style: sText(14, c: sMute, h: 1.5)),
        if (info != null && info.d17Number.isNotEmpty) _Copy('D17 · ${info.d17Name}', info.d17Number),
        if (info != null && info.bankAvailable) ...[
          _Copy('RIB${info.bankName.isEmpty ? '' : ' · ${info.bankName}'}', info.rib),
          _Copy(tr('Motif du virement'), info.reference),
        ],
        const SizedBox(height: 14),
        SButton('Écrire à GROSHOP sur WhatsApp', main: true, icon: GsIcons.messageCircle,
            onTap: () => _whatsapp(tr('Bonjour, je veux payer mon abonnement GROSHOP ({n} TND).').replaceAll('{n}', _amount(a.due)))),
      ]),
    );
  }
}

class _Copy extends StatelessWidget {
  final String label, value;
  const _Copy(this.label, this.value);
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () {
          Clipboard.setData(ClipboardData(text: value));
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copié'), duration: Duration(seconds: 1)));
        },
        child: Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(color: const Color(0xFFFAFAFA), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.raw(label, style: sText(12, c: sMute)),
                Text.raw(value, textDirection: TextDirection.ltr, style: sText(14.5, w: FontWeight.w500, h: 1.35)),
              ]),
            ),
            const SizedBox(width: 8),
            const Icon(GsIcons.copy, size: 17, color: sMute),
          ]),
        ),
      );
}

class AccessBlocked extends ConsumerWidget {
  const AccessBlocked({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = _access(ref), shop = ref.watch(authProvider).valueOrNull?.supplier?.companyName ?? '';
    final why = a.reason.isNotEmpty ? a.reason : a.due > 0 ? _dueText(a) : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(20),
      decoration: sBox(r: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(16)),
            child: const Icon(GsIcons.lock, size: 23, color: _red),
          ),
        ),
        const SizedBox(height: 14),
        Text('Votre accès est bloqué', style: sText(21, w: FontWeight.w500, h: 1.25)),
        const SizedBox(height: 6),
        Text('Vous ne pouvez plus gérer vos produits, vos commandes et vos messages pour le moment. Contactez-nous pour rouvrir votre espace.',
            style: sText(14, c: sMute, h: 1.55)),
        if (why.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFFAFAFA), borderRadius: BorderRadius.circular(12)),
            child: Text.raw(why, style: sText(14, h: 1.5)),
          ),
        if (a.due <= 0) ...[
          const SizedBox(height: 16),
          SButton('Écrire à GROSHOP sur WhatsApp', main: true, icon: GsIcons.messageCircle,
              onTap: () => _whatsapp(tr('Bonjour, je vous écris pour l’abonnement de ma boutique {n}.').replaceAll('{n}', shop))),
        ],
      ]),
    );
  }
}
