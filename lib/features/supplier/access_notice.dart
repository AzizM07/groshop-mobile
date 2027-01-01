// lib/features/supplier/access_notice.dart — GROSHOP mobile (SUPPLIER_ACCESS_V1), comme le site
//   • AccessBar     : bandeau permanent « Abonnement pas encore payé » en haut de l'espace fournisseur ;
//   • DueCard       : ce qu'il reste à payer et comment payer (page Abonnement) ;
//   • PayWindow     : grande fenêtre le dernier jour, puis en rouge à chaque ouverture en cas de retard (PAY_LOCK_V1) ;
//   • AccessBlocked : écran affiché quand GROSHOP a bloqué l'accès.
import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/dates.dart';
import '../../data/api/api_client.dart';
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

/// Textes de PAY_LOCK_V1, traduits ici.
String _say(String fr, String en, String ar) => switch (I18n.lang.value) { 'ar' => ar, 'en' => en, _ => fr };
String _checking() => _say('Vous avez dit avoir payé : nous vérifions.', 'You said you have paid: we are checking.', 'قلت إنك دفعت: نحن نتحقق.');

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
    var text = _dueText(a);
    if (a.claim == 'waiting') {
      text = _checking();
    } else if (a.stage == 'late' && a.blockOn != null) {
      final d = _day(a.blockOn!);
      text = '$text ${_say('Votre espace sera bloqué le $d.', 'Your space will be blocked on $d.', 'سيتم إيقاف مساحتك يوم $d.')}';
    }
    return Material(
      color: c, // plein : le bandeau pâle passait inaperçu
      child: InkWell(
        onTap: button ? () => context.push('/supplier/plan') : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
          child: Row(children: [
            const Icon(GsIcons.wallet, size: 20, color: Colors.white),
            const SizedBox(width: 11),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Abonnement pas encore payé', style: sText(13.5, w: FontWeight.w700, c: Colors.white, h: 1.35)),
                Text.raw(text, style: sText(13.5, w: FontWeight.w500, c: Colors.white, h: 1.35)),
              ]),
            ),
            if (button) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                constraints: const BoxConstraints(maxWidth: 130),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                child: Text('Payer', maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(13, w: FontWeight.w700, c: c, h: 1.2)),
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
        const AlreadyPaid(),
      ]),
    );
  }
}

/// « J'ai déjà payé » : l'équipe vérifie, et l'espace n'est pas bloqué en attendant.
class AlreadyPaid extends ConsumerStatefulWidget {
  final VoidCallback? onDone;
  const AlreadyPaid({super.key, this.onDone});

  @override
  ConsumerState<AlreadyPaid> createState() => _AlreadyPaidState();
}

class _AlreadyPaidState extends ConsumerState<AlreadyPaid> {
  bool _busy = false, _failed = false;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    var ok = false;
    try {
      final r = await ref.read(dioProvider).post('/store/subscriptions/already-paid/');
      ok = r.statusCode == 200;
      if (ok && mounted) await ref.read(authProvider.notifier).refreshMe();
    } catch (_) {
      // réseau coupé : on propose de réessayer
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !ok;
    });
    if (ok) widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final a = _access(ref);
    if (a.due <= 0) return const SizedBox.shrink();
    if (a.claim.isNotEmpty) {
      final waiting = a.claim == 'waiting';
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text.raw(
          waiting
              ? _checking()
              : _say('Nous n’avons pas trouvé votre paiement. Envoyez-nous une photo du reçu sur WhatsApp.',
                  'We could not find your payment. Send us a photo of the receipt on WhatsApp.', 'لم نجد دفعتك. أرسل لنا صورة الوصل على واتساب.'),
          textAlign: TextAlign.center,
          style: sText(13.5, c: waiting ? const Color(0xFF15803D) : _red, h: 1.45),
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextButton(
        onPressed: _busy ? null : _send,
        child: Text.raw(_say('J’ai déjà payé', 'I have already paid', 'لقد دفعت بالفعل'),
            textAlign: TextAlign.center,
            style: sText(14.5, w: FontWeight.w500, c: _busy ? sFaint : sInk).copyWith(decoration: TextDecoration.underline)),
      ),
      if (_failed)
        Text.raw(_say('Envoi impossible. Réessayez.', 'Could not send. Try again.', 'تعذر الإرسال. أعد المحاولة.'),
            textAlign: TextAlign.center, style: sText(13, c: _red)),
    ]);
  }
}

/// PAY_LOCK_V1 : une fois par ouverture de l'app (et par jour) tant que ce n'est pas payé. On peut la fermer.
class PayWindow extends ConsumerStatefulWidget {
  /// Page Abonnement : la page explique déjà.
  final bool enabled;
  const PayWindow({super.key, this.enabled = true});

  static String _shown = '';

  @override
  ConsumerState<PayWindow> createState() => _PayWindowState();
}

class _PayWindowState extends ConsumerState<PayWindow> {
  Timer? _timer;

  String _key() {
    final s = ref.read(authProvider).valueOrNull?.supplier;
    return '${s?.id}:${s?.access.stage}:${s?.access.blockIn}';
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _open() {
    _timer = null;
    final a = ref.read(authProvider).valueOrNull?.supplier?.access;
    if (!mounted || !widget.enabled || a == null || a.stage.isEmpty || PayWindow._shown == _key()) return;
    PayWindow._shown = _key();
    showDialog<void>(context: context, builder: (_) => _PayDialog(access: a, plan: () => context.push('/supplier/plan')));
  }

  @override
  Widget build(BuildContext context) {
    // 2 s : le temps de relire le compte, pour ne pas réclamer un paiement déjà enregistré.
    if (widget.enabled && _access(ref).stage.isNotEmpty && PayWindow._shown != _key()) {
      _timer ??= Timer(const Duration(seconds: 2), _open);
    }
    return const SizedBox.shrink();
  }
}

class _PayDialog extends StatelessWidget {
  final SupplierAccess access;
  final VoidCallback plan;
  const _PayDialog({required this.access, required this.plan});

  @override
  Widget build(BuildContext context) {
    final a = access, late = a.stage == 'late', c = late ? _red : sOrange, n = a.blockIn;
    final due = a.dueAt == null ? '' : _day(a.dueAt!), on = a.blockOn == null ? '' : _day(a.blockOn!);
    final title = !late
        ? _say('Dernier jour pour payer', 'Last day to pay', 'آخر يوم للدفع')
        : n <= 1
            ? _say('Votre espace sera bloqué demain', 'Your space will be blocked tomorrow', 'سيتم إيقاف مساحتك غدًا')
            : _say('Votre espace sera bloqué dans $n jours', 'Your space will be blocked in $n days', 'الأيام المتبقية قبل إيقاف مساحتك: $n');
    final text = late
        ? _say('La date limite était le $due. Payez pour garder l’accès à vos produits, vos commandes et vos messages.',
            'The deadline was $due. Pay to keep access to your products, orders and messages.',
            'كان آخر أجل يوم $due. ادفع للحفاظ على الوصول إلى منتجاتك وطلباتك ورسائلك.')
        : _say('Votre abonnement est à payer aujourd’hui. Sans paiement, votre espace sera bloqué le $on.',
            'Your subscription is due today. Without payment, your space will be blocked on $on.', 'يجب دفع اشتراكك اليوم. بدون دفع، سيتم إيقاف مساحتك يوم $on.');
    void close() => Navigator.of(context).pop();
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              color: c,
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
              child: Column(children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: .2), borderRadius: BorderRadius.circular(18)),
                  child: Icon(late ? GsIcons.lock : GsIcons.wallet, size: 26, color: Colors.white),
                ),
                const SizedBox(height: 12),
                Text.raw(title, textAlign: TextAlign.center, style: sText(21, w: FontWeight.w700, c: Colors.white, h: 1.25)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text.raw('${_amount(a.due)} TND',
                    textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: sText(36, w: FontWeight.w700, c: c, h: 1.15)),
                const SizedBox(height: 8),
                Text.raw(text, textAlign: TextAlign.center, style: sText(14.5, c: sMute, h: 1.5)),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: c,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () {
                    close();
                    plan();
                  },
                  child: Text.raw(_say('Payer maintenant', 'Pay now', 'ادفع الآن'),
                      textAlign: TextAlign.center, style: sText(16, w: FontWeight.w700, c: Colors.white)),
                ),
                AlreadyPaid(onDone: close),
                TextButton(onPressed: close, child: Text.raw(_say('Plus tard', 'Later', 'لاحقًا'), style: sText(14, c: sFaint))),
              ]),
            ),
          ]),
        ),
      ),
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
    final why = a.autoBlocked && a.due > 0 ? _dueText(a) : a.reason.isNotEmpty ? a.reason : a.due > 0 ? _dueText(a) : '';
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
        if (a.autoBlocked)
          Text.raw(
              _say('Votre abonnement n’est pas payé. Votre espace se rouvre tout seul dès que nous recevons le paiement.',
                  'Your subscription is not paid. Your space reopens by itself as soon as we receive the payment.',
                  'اشتراكك غير مدفوع. تُفتح مساحتك من جديد تلقائيًا فور استلام الدفع.'),
              style: sText(14, c: sMute, h: 1.55))
        else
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
