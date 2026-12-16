// lib/features/orders/order_confirmation_screen.dart — GROSHOP mobile
// Port Flutter de OrderConfirmationPage.jsx.
// Reçoit la commande via GoRouter `extra` (juste après le POST /orders/create/)
// ou la recharge par id via /commande/:id/confirmation.
//
// Bannière : assets/images/order-confirmation-banner.jpg (même image que le web,
// à déclarer dans pubspec.yaml). Sans fichier → bandeau orange de secours.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';

import '../../core/theme.dart';
import '../../data/api/api_client.dart' show dioProvider;
import '../../state/auth_provider.dart';
import 'package:groshop/core/i18n/i18n.dart';

const _orange = Color(0xFFFF7F02);
const _orangeSoft = Color(0xFFFFF1E3);
const _ink = Color(0xFF14171A);
const _mute = Color(0xFF6B7280);
const _faint = Color(0xFF9CA3AF);
const _bg = Color(0xFFF5F5F7);


const _paymentLabels = {
  'cod': 'Paiement à la livraison',
  'd17': 'D17',
  'flouci': 'Flouci',
  'sobflous': 'Sobflous',
  'virement': 'Virement bancaire',
};

const _months = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
];

double _num(Object? v) => double.tryParse('${v ?? 0}') ?? 0;

String _fmt(Object? v) {
  final s = _num(v).toStringAsFixed(2);
  final p = s.split('.');
  final b = StringBuffer();
  for (var i = 0; i < p[0].length; i++) {
    if (i > 0 && (p[0].length - i) % 3 == 0) b.write(' ');
    b.write(p[0][i]);
  }
  return '${b.toString()},${p[1]} TND';
}

String _fmtDate(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// Doit rester aligné avec shortRef() côté web (CommandesPage).
String _shortRef(Map<String, dynamic> o) {
  final ref = o['reference'];
  if (ref != null && '$ref'.isNotEmpty) return '$ref'.toUpperCase();
  final id = '${o['id'] ?? ''}';
  return (id.length > 8 ? id.substring(0, 8) : id).toUpperCase();
}

/// Statuts backend : pending, confirmed, call_confirmed, in_production, shipped, delivered, cancelled
int _stepIndex(String? status) => switch (status) {
      'delivered' => 3,
      'shipped' => 2,
      'in_production' => 1,
      _ => 0,
    };

const _steps = ['Confirmée', 'Préparation', 'En transit', 'Livrée'];

// ═════════════════════════════════════════════════════════════════
class OrderConfirmationScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? order;
  final String? orderId;
  const OrderConfirmationScreen({super.key, this.order, this.orderId});

  @override
  ConsumerState<OrderConfirmationScreen> createState() => _OrderConfirmationScreenState();
}

class _OrderConfirmationScreenState extends ConsumerState<OrderConfirmationScreen> {
  Map<String, dynamic>? _order;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    if (_order == null && widget.orderId != null) _load(widget.orderId!);
    if (_order != null) HapticFeedback.mediumImpact();
  }

  Future<void> _load(String id) async {
    setState(() => _loading = true);
    try {
      final r = await ref.read(dioProvider).get('/orders/$id/');
      final code = r.statusCode ?? 0;
      if (code >= 200 && code < 300 && r.data is Map && mounted) {
        setState(() => _order = Map<String, dynamic>.from(r.data as Map));
      }
    } on DioException catch (_) {
      /* → « Commande introuvable » */
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _firstName() {
    final n = (ref.watch(authProvider).valueOrNull?.user?.fullName ?? '').trim();
    return n.isEmpty ? '' : n.split(RegExp(r'\s+')).first;
  }

  @override
  Widget build(BuildContext context) {
    // Pas de retour vers le checkout (la commande est déjà créée) : retour = accueil.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/');
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: _bg,
          body: _loading
              ? const Center(child: CircularProgressIndicator(color: _orange))
              : _order == null
                  ? _NotFound(onHome: () => context.go('/'))
                  : _Content(
                      order: _order!,
                      firstName: _firstName(),
                      email: ref.watch(authProvider).valueOrNull?.user?.email ?? '',
                    ),
        ),
      ),
    );
  }
}

// ─── Contenu ─────────────────────────────────────────────────────
const _tint = Color(0xFFFFF4EA);

BoxDecoration _cardDeco() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFEEEEF0)),
    );

String _fmtDay(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// Date estimée : champ backend s'il existe, sinon commande + 3 à 5 jours (comme le site).
String _estimated(Map<String, dynamic> o) {
  final est = DateTime.tryParse('${o['estimated_delivery'] ?? ''}')?.toLocal();
  if (est != null) return 'le ${_fmtDay(est)}';
  final base = DateTime.tryParse('${o['created_at'] ?? ''}')?.toLocal() ?? DateTime.now();
  return 'entre le ${_fmtDay(base.add(const Duration(days: 3)))} et le ${_fmtDay(base.add(const Duration(days: 5)))}';
}

class _Content extends StatelessWidget {
  final Map<String, dynamic> order;
  final String firstName;
  final String email;
  const _Content({required this.order, required this.firstName, required this.email});

  @override
  Widget build(BuildContext context) {
    final status = '${order['status'] ?? 'pending'}';
    final cancelled = status == 'cancelled';

    final subOrders = <Map<String, dynamic>>[];
    for (final so in (order['sub_orders'] as List? ?? const [])) {
      final m = Map<String, dynamic>.from(so as Map);
      if ((m['items'] as List? ?? const []).isNotEmpty) subOrders.add(m);
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          _FadeUp(delay: 0, child: _Hero(order: order, firstName: firstName, cancelled: cancelled)),
          if (!cancelled) ...[
            const SizedBox(height: 12),
            _FadeUp(delay: 60, child: _Tracking(order: order, status: status)),
          ],
          const SizedBox(height: 12),
          _FadeUp(delay: 120, child: _Items(subOrders: subOrders)),
          const SizedBox(height: 12),
          _FadeUp(delay: 160, child: _Summary(order: order)),
          const SizedBox(height: 12),
          _FadeUp(delay: 200, child: _Details(order: order, email: email)),
        ],
      ),
    );
  }
}

// ─── Bandeau « merci » ───────────────────────────────────────────
class _Hero extends StatelessWidget {
  final Map<String, dynamic> order;
  final String firstName;
  final bool cancelled;
  const _Hero({required this.order, required this.firstName, required this.cancelled});

  @override
  Widget build(BuildContext context) {
    final placed = _fmtDate(order['created_at']);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
      decoration: _cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: cancelled
              ? Container(
                  width: 64,
                  height: 64,
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFFFF0EF)),
                  child: const Icon(Icons.close_rounded, size: 30, color: Color(0xFFFF3B30)),
                )
              : SizedBox(
                  width: 200,
                  height: 100,
                  child: Lottie.asset(
                    'assets/lottie/orderconfirmed.json',
                    repeat: false,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: _orange),
                        child: const Icon(Icons.check_rounded, size: 34, color: Colors.white),
                      ),
                    ),
                  ),
                ),
        ),
        Container(height: 1, color: const Color(0xFFEEEEF0), margin: const EdgeInsets.fromLTRB(0, 8, 0, 16)),
        Text(
          cancelled
              ? 'Cette commande a été annulée'
              : 'Merci${firstName.isEmpty ? '' : ' $firstName'}, votre commande est confirmée',
          textAlign: TextAlign.center,
          style: AppTheme.body(size: 21, weight: FontWeight.w600, color: _ink).copyWith(height: 1.3),
        ),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            text: 'Commande ',
            style: AppTheme.body(size: 14, color: _mute),
            children: [
              TextSpan(
                  text: '#${_shortRef(order)}',
                  style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _orange)),
              if (placed.isNotEmpty) TextSpan(text: ' · passée le $placed'),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: () => context.go('/commandes'),
            style: FilledButton.styleFrom(
              backgroundColor: _orange,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                child: Text('Voir ma commande', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: Colors.white)),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: OutlinedButton(
            onPressed: () => context.go('/'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _orange,
              side: const BorderSide(color: _orange, width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('Continuer mes achats', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 14.5, weight: FontWeight.w500, color: _orange)),
          ),
        ),
      ]),
    );
  }
}

// ─── Suivi en 4 étapes ───────────────────────────────────────────
class _Tracking extends StatelessWidget {
  final Map<String, dynamic> order;
  final String status;
  const _Tracking({required this.order, required this.status});

  @override
  Widget build(BuildContext context) {
    final idx = _stepIndex(status);
    const lineOff = Color(0xFFEEEEF0);
    final cols = <Widget>[];
    for (var i = 0; i < _steps.length; i++) {
      final done = i < idx, active = i == idx, on = done || active;
      cols.add(Expanded(
        child: Column(children: [
          Row(children: [
            Expanded(
              child: i == 0
                  ? const SizedBox(height: 3)
                  : Container(height: 3, color: i <= idx ? _orange : lineOff),
            ),
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? _orange : Colors.white,
                border: on ? null : Border.all(color: lineOff, width: 2),
                boxShadow: active ? [BoxShadow(color: _orange.withOpacity(.28), spreadRadius: 5)] : null,
              ),
              child: done
                  ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                  : Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: active ? Colors.white : lineOff),
                    ),
            ),
            Expanded(
              child: i == _steps.length - 1
                  ? const SizedBox(height: 3)
                  : Container(height: 3, color: i < idx ? _orange : lineOff),
            ),
          ]),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_steps[i],
                maxLines: 1,
                style: AppTheme.body(size: 12, weight: on ? FontWeight.w600 : FontWeight.w500, color: on ? _orange : _faint)),
          ),
        ]),
      ));
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 18, 8, 16),
      decoration: _cardDeco(),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: cols),
        if (status != 'delivered') ...[
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.local_shipping_outlined, size: 17, color: _orange),
              const SizedBox(width: 7),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    text: 'Livraison estimée ',
                    style: AppTheme.body(size: 13.5, color: _mute),
                    children: [
                      TextSpan(
                          text: _estimated(order),
                          style: AppTheme.body(size: 13.5, weight: FontWeight.w600, color: _ink)),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}

// ─── Articles groupés par fournisseur ────────────────────────────
class _Items extends StatelessWidget {
  final List<Map<String, dynamic>> subOrders;
  const _Items({required this.subOrders});

  @override
  Widget build(BuildContext context) {
    var count = 0;
    for (final so in subOrders) {
      count += (so['items'] as List).length;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      decoration: _cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Articles ($count)', style: AppTheme.body(size: 17, weight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 6),
        for (var k = 0; k < subOrders.length; k++) ...[
          if (k > 0) Container(height: 1, color: const Color(0xFFEEEEF0), margin: const EdgeInsets.only(top: 6, bottom: 4)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(color: _tint, borderRadius: BorderRadius.circular(7)),
                child: const Icon(Icons.storefront_outlined, size: 14, color: _orange),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  '${subOrders[k]['supplier_name'] ?? 'Fournisseur'} · colis ${k + 1}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 12.5, weight: FontWeight.w500, color: _orange),
                ),
              ),
            ]),
          ),
          for (final it in (subOrders[k]['items'] as List)) _ItemRow(item: Map<String, dynamic>.from(it as Map)),
        ],
      ]),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final Map<String, dynamic> item;
  const _ItemRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final img = '${item['product_image'] ?? ''}';
    final cat = '${item['product_category'] ?? ''}';
    final variant = '${item['variant_label'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 60,
            height: 60,
            child: img.isNotEmpty
                ? CachedNetworkImage(cacheManager: AppImageCache.instance, 
                    imageUrl: img,
                    fit: BoxFit.cover,
                    memCacheWidth: 180,
                    errorWidget: (_, __, ___) => const _ImgFallback(),
                  )
                : const _ImgFallback(),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${item['product_name'] ?? ''}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 14, weight: FontWeight.w500, color: _ink).copyWith(height: 1.35)),
            if (variant.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(variant,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 12.5, weight: FontWeight.w500, color: _ink)),
            ],
            const SizedBox(height: 3),
            Text('${item['quantity'] ?? ''} × ${_fmt(item['unit_price_tnd'])}${cat.isEmpty ? '' : ' · $cat'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 12.5, color: _mute)),
          ]),
        ),
        const SizedBox(width: 10),
        Text(_fmt(item['total_tnd']), style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: _ink)),
      ]),
    );
  }
}

class _ImgFallback extends StatelessWidget {
  const _ImgFallback();
  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: Color(0xFFF6F6F8),
        child: Center(child: Icon(Icons.inventory_2_outlined, color: _faint)),
      );
}

// ─── Récapitulatif ───────────────────────────────────────────────
class _Summary extends StatelessWidget {
  final Map<String, dynamic> order;
  const _Summary({required this.order});

  @override
  Widget build(BuildContext context) {
    final total = _num(order['total_tnd']);
    final discount = _num(order['discount_tnd']);
    final pm = '${order['payment_method'] ?? ''}';
    final isCod = pm == 'cod';
    Widget row(String l, String v, {Color color = _ink, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(l, style: AppTheme.body(size: 14, color: _mute))),
            const SizedBox(width: 8),
            Text(v, style: AppTheme.body(size: 14, weight: bold ? FontWeight.w600 : FontWeight.w400, color: color)),
          ]),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Récapitulatif', style: AppTheme.body(size: 17, weight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 8),
        row('Sous-total', _fmt(total + discount)),
        if (discount > 0) row('Remise', '− ${_fmt(discount)}', color: _orange, bold: true),
        row('Livraison', 'Gratuite', color: const Color(0xFF12B84F), bold: true),
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.only(top: 12),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEEEF0)))),
          child: Row(children: [
            Expanded(child: Text('Total', style: AppTheme.body(size: 16, weight: FontWeight.w600, color: _ink))),
            const SizedBox(width: 8),
            Text(_fmt(total), style: AppTheme.body(size: 20, weight: FontWeight.w600, color: _ink)),
          ]),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: _tint, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            Icon(isCod ? Icons.payments_outlined : Icons.credit_card_outlined, size: 18, color: _orange),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isCod ? 'À payer à la livraison' : 'Payé via ${_paymentLabels[pm] ?? pm}',
                style: AppTheme.body(size: 13.5, weight: FontWeight.w500, color: _orange),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ─── Adresse + support ───────────────────────────────────────────
class _Details extends StatelessWidget {
  final Map<String, dynamic> order;
  final String email;
  const _Details({required this.order, required this.email});

  @override
  Widget build(BuildContext context) {
    Widget dot(IconData i) => Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: _tint, borderRadius: BorderRadius.circular(10)),
          child: Icon(i, size: 17, color: _orange),
        );
    final addr = '${order['shipping_address'] ?? ''}'.trim();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: _cardDeco(),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            dot(Icons.location_on_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Adresse de livraison', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink)),
                const SizedBox(height: 2),
                Text(addr.isEmpty ? '—' : addr, style: AppTheme.body(size: 13, color: _mute).copyWith(height: 1.5)),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(email, style: AppTheme.body(size: 13, color: _mute)),
                ],
              ]),
            ),
          ]),
        ),
        Container(height: 1, color: const Color(0xFFEEEEF0)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            dot(Icons.headset_mic_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Une question ?', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink)),
                const SizedBox(height: 2),
                GestureDetector(
                  onTap: () => context.push('/assistance'),
                  child: Text('Contacter le support →',
                      style: AppTheme.body(size: 13.5, weight: FontWeight.w500, color: _orange)),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ─── Introuvable ─────────────────────────────────────────────────
class _NotFound extends StatelessWidget {
  final VoidCallback onHome;
  const _NotFound({required this.onHome});
  @override
  Widget build(BuildContext context) => SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(color: _orangeSoft, borderRadius: BorderRadius.circular(24)),
                child: const Icon(Icons.receipt_long_outlined, size: 40, color: _orange),
              ),
              const SizedBox(height: 16),
              Text('Commande introuvable', style: AppTheme.body(size: 17, weight: FontWeight.w800, color: _ink)),
              const SizedBox(height: 6),
              Text('Retrouvez vos commandes dans « Mes commandes ».',
                  textAlign: TextAlign.center, style: AppTheme.body(size: 13, color: _mute)),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onHome,
                style: FilledButton.styleFrom(
                  backgroundColor: _orange,
                  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text('Retour à l’accueil',
                    style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: Colors.white)),
              ),
            ]),
          ),
        ),
      );
}

// ─── Animation d'entrée (fade + slide) ───────────────────────────
class _FadeUp extends StatelessWidget {
  final int delay;
  final Widget child;
  const _FadeUp({required this.delay, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 450 + delay),
      curve: Interval(delay / (450 + delay), 1, curve: Curves.easeOut),
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 6 * (1 - t)), child: c),
      ),
      child: child,
    );
  }
}