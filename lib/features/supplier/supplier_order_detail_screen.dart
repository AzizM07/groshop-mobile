// Détail d'une commande côté fournisseur : client, livraison, articles, paiement,
// et — tant qu'elle est « En attente » — ACCEPTER / REFUSER avec compte à rebours.
// Ouvert en touchant une commande ou une notification « Nouvelle commande ».
import 'package:groshop/core/gs_icons.dart';
import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import 'perf/perf_parts.dart' show amount;
import '../../data/api/supplier_api.dart';
import '../../data/models/supplier_models.dart';
import 'order_flow.dart';

const _orange = Color(0xFFFF8A00);
const _orangeSoft = Color(0xFFFFEEDB);
const _blue = Color(0xFF4F7CFF);
const _blueSoft = Color(0xFFE8EEFF);
const _pink = Color(0xFFF25C6E);
const _pinkSoft = Color(0xFFFFE8EA);
const _green = Color(0xFF1FB57A);
const _greenSoft = Color(0xFFE2F8EE);
const _violet = Color(0xFF8B5CF6);
const _violetSoft = Color(0xFFF0EAFF);
const _red = Color(0xFFDC2626);
const _redSoft = Color(0xFFFEF2F2);
const _bg = Color(0xFFFAFAFB);
const _ink = Color(0xFF1E1E2D);
const _mute = Color(0xFF8A8A99);
const _faint = Color(0xFFB5B5C3);
const _tile = Color(0xFFF4F4F6);
const _grid = Color(0xFFE9E9EF);

const _shadow = <BoxShadow>[
  BoxShadow(color: Color(0x0F1B1B3A), blurRadius: 24, offset: Offset(0, 8)),
];

const _statusStyle = <String, (Color, Color)>{
  'pending': (_pinkSoft, _pink),
  'confirmed': (_blueSoft, _blue),
  'in_production': (_blueSoft, _blue),
  'shipped': (_violetSoft, _violet),
  'delivered': (_greenSoft, _green),
  'cancelled': (_tile, _mute),
};

String _tnd(num v) => '${amount(v)} TND';

String _date(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} · ${two(d.hour)}:${two(d.minute)}';
}

class SupplierOrderDetailScreen extends ConsumerStatefulWidget {
  final String orderId;
  const SupplierOrderDetailScreen({super.key, required this.orderId});

  @override
  ConsumerState<SupplierOrderDetailScreen> createState() => _SupplierOrderDetailScreenState();
}

class _SupplierOrderDetailScreenState extends ConsumerState<SupplierOrderDetailScreen> {
  Timer? _tick;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Données fraîches à l'ouverture (la commande vient peut-être d'arriver).
    Future.microtask(() {
      if (mounted) ref.invalidate(supplierOrdersProvider);
    });
    // Le compte à rebours avance toutes les 30 s.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  SubOrder? _find(List<SubOrder> all) {
    for (final o in all) {
      if (o.id == widget.orderId) return o;
    }
    return null;
  }

  Future<void> _do(SubOrder o, String status) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await changeOrderStatus(context, ref, o, status);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _open(Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _snack("Impossible d'ouvrir.");
    } catch (_) {
      _snack("Impossible d'ouvrir.");
    }
  }

  void _copy(String value) {
    Clipboard.setData(ClipboardData(text: value));
    _snack('Copié');
  }

  /// 55 123 456 → +21655123456 (WhatsApp veut l'indicatif pays).
  String _waNumber(String phone) {
    var d = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('00')) d = d.substring(2);
    if (d.length == 8) d = '216$d';
    return d;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(supplierOrdersProvider);
    final all = async.valueOrNull;
    final o = all == null ? null : _find(all);

    Widget body;
    if (o == null) {
      if (async.isLoading || all == null && !async.hasError) {
        body = const Center(child: CircularProgressIndicator(color: _orange));
      } else {
        body = Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(GsIcons.searchX, size: 40, color: _faint),
              const SizedBox(height: 10),
              Text('Commande introuvable',
                  textAlign: TextAlign.center, style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink)),
              const SizedBox(height: 6),
              Text('Elle a peut-être été supprimée. Revenez à la liste et tirez pour actualiser.',
                  textAlign: TextAlign.center, style: AppTheme.body(size: 12.5, color: _mute)),
              const SizedBox(height: 14),
              TextButton(
                onPressed: () => ref.invalidate(supplierOrdersProvider),
                child: Text('Réessayer', style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _orange)),
              ),
            ]),
          ),
        );
      }
    } else {
      body = RefreshIndicator(
        color: _orange,
        onRefresh: () async {
          ref.invalidate(supplierOrdersProvider);
          try {
            await ref.read(supplierOrdersProvider.future);
          } catch (_) {}
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          // Sans barre d'actions (commande livrée / annulée), le bas du contenu ne doit pas passer sous la barre Android.
          padding: EdgeInsets.fromLTRB(
            16, 4, 16,
            24 + (['pending', 'confirmed', 'in_production', 'shipped'].contains(o.status) ? 0 : MediaQuery.viewPaddingOf(context).bottom),
          ),
          children: [
            _headerCard(o),
            if (o.status == 'pending') ...[const SizedBox(height: 12), _respondCard(o)],
            const SizedBox(height: 12),
            _clientCard(o),
            const SizedBox(height: 12),
            _deliveryCard(o),
            const SizedBox(height: 12),
            _itemsCard(o),
            const SizedBox(height: 12),
            _paymentCard(o),
            if (o.status == 'cancelled') ...[const SizedBox(height: 12), _cancelledCard(o)],
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: _ink),
        titleSpacing: 0,
        leading: IconButton(
            tooltip: tr('Retour'),
            icon: const Icon(GsIcons.chevronLeft, size: 25, color: _ink),
            onPressed: () => context.canPop() ? context.pop() : context.go('/supplier/orders')),
        title: Text.raw(o?.displayRef ?? '',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 17, weight: FontWeight.w800, color: _ink)),
        actions: [
          if (o != null && (o.status == 'pending' || o.status == 'confirmed' || o.status == 'in_production'))
            PopupMenuButton<String>(
              icon: const Icon(GsIcons.ellipsisVertical, color: _ink),
              onSelected: (v) {
                if (v == 'cancel') _do(o, 'cancelled');
                if (v == 'ship') _do(o, 'shipped');
              },
              itemBuilder: (_) => [
                if (o.status == 'confirmed')
                  PopupMenuItem<String>(
                    value: 'ship',
                    child: Text('Expédier directement', style: AppTheme.body(size: 14, color: _ink)),
                  ),
                PopupMenuItem<String>(
                  value: 'cancel',
                  child: Text(o.status == 'pending' ? 'Refuser la commande' : 'Annuler la commande',
                      style: AppTheme.body(size: 14, color: _red)),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(top: false, bottom: false, child: body),
      bottomNavigationBar: o == null ? null : _actionBar(o),
    );
  }

  // ═══════ En-tête : n°, date, statut, avancement ═══════
  Widget _headerCard(SubOrder o) {
    final st = _statusStyle[o.status] ?? _statusStyle['pending']!;
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.raw(_date(o.createdAt), style: AppTheme.body(size: 12.5, color: _mute)),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text.raw(_tnd(o.totalTnd), style: AppTheme.body(size: 26, weight: FontWeight.w800, color: _ink)),
              ),
              Text(
                '${o.itemsCount} article${o.itemsCount > 1 ? 's' : ''} · livraison comprise',
                style: AppTheme.body(size: 12, color: _mute),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: st.$1, borderRadius: BorderRadius.circular(999)),
            child: Text(orderStatusLabel[o.status] ?? o.status,
                style: AppTheme.body(size: 12, weight: FontWeight.w700, color: st.$2)),
          ),
        ]),
        if (o.status != 'cancelled') ...[const SizedBox(height: 16), _steps(o.status)],
      ]),
    );
  }

  Widget _steps(String status) {
    const steps = [
      ('confirmed', 'Confirmée'),
      ('in_production', 'Production'),
      ('shipped', 'Expédiée'),
      ('delivered', 'Livrée'),
    ];
    const order = ['pending', 'confirmed', 'in_production', 'shipped', 'delivered'];
    final cur = order.indexOf(status);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: Column(children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cur >= i + 1 ? _green : _tile,
                ),
                child: Icon(GsIcons.check, size: 14, color: cur >= i + 1 ? Colors.white : _faint),
              ),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(steps[i].$2,
                    maxLines: 1,
                    style: AppTheme.body(
                        size: 10.5,
                        weight: cur == i + 1 ? FontWeight.w700 : FontWeight.w500,
                        color: cur >= i + 1 ? _ink : _faint)),
              ),
            ]),
          ),
      ],
    );
  }

  // ═══════ Accepter / refuser : compte à rebours ═══════
  Widget _respondCard(SubOrder o) {
    final overdue = orderIsOverdue(o);
    final left = orderTimeLeft(o);
    final urgent = overdue || (left != null && left.inHours < 4);
    final fg = urgent ? _red : _orange;
    final bg = urgent ? _redSoft : _orangeSoft;

    double? progress;
    if (o.respondBy != null && o.createdAt != null) {
      final total = o.respondBy!.difference(o.createdAt!).inSeconds;
      if (total > 0) {
        progress = (DateTime.now().difference(o.createdAt!).inSeconds / total).clamp(0.0, 1.0).toDouble();
      }
    }

    final String headline = overdue ? 'Réponse en retard' : 'Nouvelle commande à confirmer';
    final String detail = overdue
        ? (left == null
            ? 'Le client attend : acceptez ou refusez maintenant.'
            : 'Délai dépassé de ${orderDurationText(left)}. Le client attend : acceptez ou refusez maintenant.')
        : (left == null
            ? 'Acceptez ou refusez : le client attend votre réponse.'
            : 'Il reste ${orderDurationText(left)} pour répondre. Le client attend votre réponse.');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: fg.withOpacity(0.35))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(overdue ? GsIcons.triangleAlert : GsIcons.timer, size: 20, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(headline, style: AppTheme.body(size: 14.5, weight: FontWeight.w800, color: fg)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(detail, style: AppTheme.body(size: 12.5, color: _ink)),
        if (progress != null) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              color: fg,
              backgroundColor: Colors.white,
            ),
          ),
        ],
      ]),
    );
  }

  // ═══════ Client ═══════
  Widget _clientCard(SubOrder o) {
    final name = (o.buyerName ?? '').trim().isEmpty ? 'Client' : o.buyerName!.trim();
    final phone = o.buyerPhone;
    final email = o.buyerEmail;
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title('Client', GsIcons.user),
        const SizedBox(height: 12),
        Row(children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: _orangeSoft, shape: BoxShape.circle),
            child: Text.raw(name.characters.first.toUpperCase(),
                style: AppTheme.body(size: 17, weight: FontWeight.w800, color: _orange)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.raw(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink)),
              if (o.buyerCompany != null)
                Text.raw(o.buyerCompany!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: _mute)),
            ]),
          ),
        ]),
        if (phone != null) ...[const SizedBox(height: 12), _infoRow(GsIcons.phone, phone, onCopy: () => _copy(phone))],
        if (email != null) ...[const SizedBox(height: 8), _infoRow(GsIcons.mail, email, onCopy: () => _copy(email))],
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (phone != null)
            _chipBtn(GsIcons.phone, 'Appeler', () => _open(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')))),
          if (phone != null)
            _chipBtn(GsIcons.messageCircle, 'WhatsApp', () => _open(Uri.parse('https://wa.me/${_waNumber(phone)}'))),
          _chipBtn(GsIcons.messagesSquare, 'Messages', () => context.go('/supplier/messages')),
        ]),
      ]),
    );
  }

  /// Un champ de l'adresse (masqué s'il est vide) — le fournisseur voit tout ce que le client a rempli.
  Widget _detailField(String label, String? value, {IconData? icon, bool copy = false}) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: AppTheme.body(size: 11.5, color: _mute)),
        const SizedBox(height: 2),
        icon != null || copy
            ? _infoRow(icon ?? GsIcons.mapPin, v, onCopy: () => _copy(v), maxLines: 4)
            : Text.raw(v, style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink)),
      ]),
    );
  }

  // ═══════ Livraison ═══════
  Widget _deliveryCard(SubOrder o) {
    final addr = o.shippingAddress;
    final det = o.shippingDetails;
    final rec = o.recipientName;
    final differs = rec != null && rec.toLowerCase() != (o.buyerName ?? '').trim().toLowerCase();
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title('Livraison', GsIcons.truck),
        const SizedBox(height: 12),
        if (differs) ...[
          Text('Destinataire', style: AppTheme.body(size: 11.5, color: _mute)),
          const SizedBox(height: 2),
          Text.raw(rec, style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink)),
          const SizedBox(height: 10),
        ],
        if (det != null) ...[
          _detailField('Téléphone du destinataire', det['phone'], icon: GsIcons.phone),
          _detailField('Gouvernorat', det['region']),
          _detailField('Ville', det['city']),
          _detailField('Adresse', det['street'], icon: GsIcons.mapPin, copy: true),
          _detailField('Complément (apt, étage…)', det['additional']),
          _detailField('Code postal', det['postal_code']),
          if ((det['map_url'] ?? '').isNotEmpty) ...[
            _detailField('Position choisie sur la carte', '${double.tryParse(det['latitude'] ?? '')?.toStringAsFixed(5) ?? ''}, ${double.tryParse(det['longitude'] ?? '')?.toStringAsFixed(5) ?? ''}', icon: GsIcons.locateFixed, copy: true),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ActionChip(
                  avatar: const Icon(GsIcons.map, size: 16, color: _orange),
                  label: Text('Voir sur la carte', style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _orange)),
                  backgroundColor: _orange.withValues(alpha: 0.10),
                  side: BorderSide.none,
                  onPressed: () => launchUrl(Uri.parse(det['map_url']!), mode: LaunchMode.externalApplication),
                ),
              ),
            ),
          ],
        ] else ...[
          Text('Adresse', style: AppTheme.body(size: 11.5, color: _mute)),
          const SizedBox(height: 2),
          if (addr != null)
            _infoRow(GsIcons.mapPin, addr, onCopy: () => _copy(addr), maxLines: 6)
          else
            Text('Adresse non renseignée', style: AppTheme.body(size: 13, color: _faint)),
        ],
        if (o.deliveryType != null) ...[
          const SizedBox(height: 10),
          Text('Mode de livraison', style: AppTheme.body(size: 11.5, color: _mute)),
          const SizedBox(height: 2),
          Text(orderDeliveryLabel[o.deliveryType] ?? o.deliveryType!,
              style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink)),
        ],
        if (o.notes != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _orangeSoft, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Note du client', style: AppTheme.body(size: 11.5, weight: FontWeight.w700, color: _orange)),
              const SizedBox(height: 3),
              Text.raw(o.notes!, style: AppTheme.body(size: 13, color: _ink)),
            ]),
          ),
        ],
      ]),
    );
  }

  // ═══════ Articles ═══════
  Widget _itemsCard(SubOrder o) {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title('Articles à préparer', GsIcons.package),
        const SizedBox(height: 12),
        for (var i = 0; i < o.items.length; i++) ...[
          if (i > 0) const Divider(height: 22, color: _grid),
          _itemRow(o.items[i]),
        ],
        if (o.items.isEmpty) Text('Aucun article', style: AppTheme.body(size: 13, color: _faint)),
      ]),
    );
  }

  Widget _itemRow(SubOrderItem it) {
    const ph = Icon(GsIcons.package, size: 22, color: _faint);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 58,
        height: 58,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(14)),
        child: (it.image != null)
            ? Image.network(it.image!, cacheWidth: 240, width: 58, height: 58, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: ph))
            : const Center(child: ph),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.raw(it.productName, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _ink)),
          if (it.variantLabel.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text.raw(it.variantLabel, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, weight: FontWeight.w600, color: _orange)),
          ],
          for (final c in it.customLines) ...[
            const SizedBox(height: 2),
            Text.raw(c, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: _ink)),
          ],
          const SizedBox(height: 4),
          Text.raw('${it.quantity} × ${_tnd(it.unitPriceTnd)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: _mute)),
        ]),
      ),
      const SizedBox(width: 8),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 96),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerEnd,
          child: Text.raw(_tnd(it.totalTnd), style: AppTheme.body(size: 13, weight: FontWeight.w800, color: _ink)),
        ),
      ),
    ]);
  }

  // ═══════ Paiement ═══════
  Widget _paymentCard(SubOrder o) {
    final method = orderPaymentLabel[o.paymentMethod] ?? (o.paymentMethod ?? '—');
    final paid = o.paymentStatus == 'paid';
    final refunded = o.paymentStatus == 'refunded';
    final cod = o.paymentMethod == 'cod';
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title('Paiement', GsIcons.banknote),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text(method, style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink))),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: paid ? _greenSoft : (refunded ? _tile : _pinkSoft), borderRadius: BorderRadius.circular(999)),
            child: Text(paid ? 'Payée' : (refunded ? 'Remboursée' : 'Non payée'),
                style: AppTheme.body(size: 11, weight: FontWeight.w700, color: paid ? _green : (refunded ? _mute : _pink))),
          ),
        ]),
        const Divider(height: 24, color: _grid),
        _amountRow('Sous-total', _tnd(o.subtotalTnd)),
        const SizedBox(height: 6),
        _amountRow('Livraison', o.shippingTnd > 0 ? _tnd(o.shippingTnd) : 'Offerte'),
        const SizedBox(height: 10),
        _amountRow('Total', _tnd(o.totalTnd), bold: true),
        if (cod && !paid) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _blueSoft, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Icon(GsIcons.info, size: 18, color: _blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text('À encaisser à la livraison : ${_tnd(o.totalTnd)}',
                    style: AppTheme.body(size: 12.5, weight: FontWeight.w600, color: _ink)),
              ),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _cancelledCard(SubOrder o) {
    final reason = o.cancellationReason;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        const Icon(GsIcons.circleX, size: 20, color: _mute),
        const SizedBox(width: 10),
        Expanded(
          child: Text.raw(
            reason == null
                ? tr('Commande annulée')
                : '${tr('Commande annulée')} · ${tr(orderCancelReasonLabel[reason] ?? reason)}',
            style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _mute),
          ),
        ),
      ]),
    );
  }

  // ═══════ Barre d'actions du bas ═══════
  Widget? _actionBar(SubOrder o) {
    List<Widget> btns;
    switch (o.status) {
      case 'pending':
        btns = [Expanded(child: _barBtn('Accepter la commande', _green, filled: true, onTap: () => _do(o, 'confirmed')))];
        break;
      case 'confirmed':
        btns = [Expanded(child: _barBtn('En production', _blue, filled: true, onTap: () => _do(o, 'in_production')))];
        break;
      case 'in_production':
        btns = [Expanded(child: _barBtn('Expédier', _orange, filled: true, onTap: () => _do(o, 'shipped')))];
        break;
      case 'shipped':
        btns = [Expanded(child: _barBtn('Marquer comme livrée', _green, filled: true, onTap: () => _do(o, 'delivered')))];
        break;
      default:
        return null;
    }
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _grid)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: btns),
        ),
      ),
    );
  }

  Widget _barBtn(String label, Color color, {required bool filled, required VoidCallback onTap}) {
    final child = _busy
        ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: filled ? Colors.white : color))
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: filled ? Colors.white : color)),
          );
    return SizedBox(
      height: 50,
      child: filled
          ? ElevatedButton(
              onPressed: _busy ? null : onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                disabledBackgroundColor: color.withOpacity(0.5),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: const StadiumBorder(),
              ),
              child: child,
            )
          : OutlinedButton(
              onPressed: _busy ? null : onTap,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: color),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: const StadiumBorder(),
              ),
              child: child,
            ),
    );
  }

  // ═══════ Petits blocs ═══════
  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: _shadow),
        child: child,
      );

  Widget _title(String label, IconData icon) => Row(children: [
        Icon(icon, size: 18, color: _orange),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: AppTheme.body(size: 15, weight: FontWeight.w800, color: _ink))),
      ]);

  Widget _infoRow(IconData icon, String value, {VoidCallback? onCopy, int maxLines = 2}) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 17, color: _mute)),
          const SizedBox(width: 8),
          Expanded(
            child: Text.raw(value, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 13.5, color: _ink)),
          ),
          if (onCopy != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onCopy,
              child: const Padding(padding: EdgeInsets.all(4), child: Icon(GsIcons.copy, size: 16, color: _faint)),
            ),
        ],
      );

  Widget _chipBtn(IconData icon, String label, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: _orangeSoft, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: _orange),
            const SizedBox(width: 6),
            Text(label, style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: _orange)),
          ]),
        ),
      );

  Widget _amountRow(String label, String value, {bool bold = false}) => Row(children: [
        Expanded(child: Text(label, style: AppTheme.body(size: bold ? 14.5 : 13, weight: bold ? FontWeight.w800 : FontWeight.w500, color: bold ? _ink : _mute))),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerEnd,
            child: Text.raw(value, style: AppTheme.body(size: bold ? 16 : 13, weight: bold ? FontWeight.w800 : FontWeight.w600, color: _ink)),
          ),
        ),
      ]);
}
