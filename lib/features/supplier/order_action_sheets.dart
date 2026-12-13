// Fenêtres d'action sur une commande fournisseur, comme sur le site :
//   • Expédier : choix du transporteur (ou « Livraison par mes soins »), poids, service,
//     montant à encaisser si paiement à la livraison (ShipOrderDrawer.jsx) ;
//   • Annuler : motif + message d'excuse envoyé à l'acheteur (obligatoire côté serveur).
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/api/supplier_api.dart';
import '../../data/models/supplier_models.dart';

const _ink = Color(0xFF16161D);
const _mute = Color(0xFF6B7280);
const _faint = Color(0xFF9CA3AF);
const _line = Color(0xFFE5E7EB);
const _orange = Color(0xFFFF7A2B);
const _orangeSoft = Color(0xFFFFF3EC);
const _red = Color(0xFFDC2626);
const _redSoft = Color(0xFFFEF2F2);

const _selfCode = '__self__';

String _ref(SubOrder o) => o.displayRef;   // ORD-2026-0027, comme dans la notification

String _tnd(double v) => v.toStringAsFixed(3);

Widget _handle() => Center(
      child: Container(
        width: 36,
        height: 4,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(color: _line, borderRadius: BorderRadius.circular(2)),
      ),
    );

Widget _errorBox(String e) => Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: _redSoft, borderRadius: BorderRadius.circular(12)),
      child: Text.raw(e, style: AppTheme.body(size: 13, color: _red)),
    );

Future<T?> _sheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      // Barre de navigation Android (mode bord à bord) : le bas de la feuille ne passe jamais dessous.
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(ctx).bottom),
        child: child,
      ),
    );

/// Expédition. Renvoie true si la commande est passée « Expédiée ».
Future<bool> showShipOrderSheet(BuildContext context, SubOrder order) async =>
    (await _sheet<bool>(context, _ShipSheet(order: order))) == true;

/// Annulation (ou refus d'une nouvelle commande : refuse = true). Renvoie true si la commande est annulée.
Future<bool> showCancelOrderSheet(BuildContext context, SubOrder order, {bool refuse = false}) async =>
    (await _sheet<bool>(context, _CancelSheet(order: order, refuse: refuse))) == true;

// ═════════════════════════════ Expédier ═════════════════════════════
class _Carrier {
  final String code;
  final String label;
  final bool isDefault;
  final bool configured;
  const _Carrier(this.code, this.label, {this.isDefault = false, this.configured = false});
}

class _ShipSheet extends ConsumerStatefulWidget {
  final SubOrder order;
  const _ShipSheet({required this.order});
  @override
  ConsumerState<_ShipSheet> createState() => _ShipSheetState();
}

class _ShipSheetState extends ConsumerState<_ShipSheet> {
  List<_Carrier>? _rows;
  String? _picked;
  String _service = 'standard';
  final _weight = TextEditingController(text: '1');
  bool _busy = false;
  String? _error;

  double get _cod => widget.order.paymentMethod == 'cod' ? widget.order.subtotalTnd : 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = ref.read(supplierApiProvider);
    List<Map<String, dynamic>> cfgs = const [];
    List<Map<String, dynamic>> cat = const [];
    try {
      cfgs = await api.carrierConfigs();
    } catch (_) {}
    try {
      cat = await api.carriers();
    } catch (_) {}
    String labelOf(String code) {
      for (final c in cat) {
        if ('${c['code']}' == code) return '${c['label'] ?? code}';
      }
      return code;
    }

    final active = cfgs.where((c) => c['is_active'] == true).toList();
    final codes = active.map((c) => '${c['carrier_code']}').toSet();
    final rows = <_Carrier>[
      for (final c in active)
        _Carrier('${c['carrier_code']}', labelOf('${c['carrier_code']}'),
            isDefault: c['is_default'] == true, configured: true),
      for (final c in cat)
        if (!codes.contains('${c['code']}')) _Carrier('${c['code']}', '${c['label'] ?? c['code']}'),
    ];
    if (!mounted) return;
    setState(() {
      _rows = rows;
      final def = rows.where((r) => r.isDefault).toList();
      _picked = def.isNotEmpty ? def.first.code : (active.isNotEmpty ? rows.first.code : _selfCode);
    });
  }

  Future<void> _submit() async {
    if (_picked == null || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = ref.read(supplierApiProvider);
    try {
      final self = _picked == _selfCode;
      if (!self) {
        final w = double.tryParse(_weight.text.replaceAll(',', '.')) ?? 1;
        await api.createShipment(
          orderId: widget.order.id,
          carrierCode: _picked!,
          service: _service,
          codAmountTnd: _cod,
          weightKg: w <= 0 ? 1 : w,
        );
      }
      await api.setOrderStatus(widget.order.id, 'shipped',
          extra: self ? const {'delivery_type': 'supplier'} : const {});
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is SupplierApiError ? e.message : tr("Création de l'expédition échouée."));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _option(String code, String title, String sub, {Widget? trailing, IconData? icon}) {
    final on = _picked == code;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _busy ? null : () => setState(() => _picked = code),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? _orangeSoft : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? _orange : _line, width: on ? 1.5 : 1),
          ),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: on ? Colors.white : const Color(0xFFF3F4F6), shape: BoxShape.circle),
              child: icon != null
                  ? Icon(icon, size: 18, color: _orange)
                  : Text.raw(
                      title.trim().isEmpty ? '?' : title.trim().substring(0, title.trim().length >= 2 ? 2 : 1).toUpperCase(),
                      style: AppTheme.body(size: 12, weight: FontWeight.w800, color: _ink)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.raw(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink)),
                Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: _mute)),
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 6), trailing],
            Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: on ? _orange : _faint, size: 20),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final rows = _rows;
    final self = _picked == _selfCode;
    return PopScope(
      canPop: !_busy,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            _handle(),
            Text('Expédier la commande', style: AppTheme.body(size: 18, weight: FontWeight.w800, color: _ink)),
            const SizedBox(height: 2),
            Text.raw('${_ref(o)}${o.buyerName != null ? ' · ${o.buyerName}' : ''}',
                style: AppTheme.body(size: 12.5, color: _mute)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFF9FAFB), borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Expanded(
                  child: Text(_cod > 0 ? 'Montant à encaisser' : 'Paiement',
                      style: AppTheme.body(size: 12.5, color: _mute)),
                ),
                Text.raw(_cod > 0 ? '${_tnd(_cod)} TND' : tr('Prépayé'),
                    style: AppTheme.body(size: 15, weight: FontWeight.w800, color: _cod > 0 ? _orange : _ink)),
              ]),
            ),
            const SizedBox(height: 16),
            Text('Choisir le transporteur', style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 10),
            if (rows == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator(color: _orange)),
              )
            else ...[
              _option(_selfCode, tr('Livraison par mes soins'),
                  "Sans transporteur GROSHOP — je gère moi-même l'acheminement",
                  icon: Icons.local_shipping_outlined),
              for (final r in rows)
                _option(
                  r.code,
                  r.label,
                  r.configured ? (r.isDefault ? 'Activé · Par défaut' : 'Activé') : 'Non configuré',
                ),
            ],
            if (rows != null && !self) ...[
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Poids (kg)', style: AppTheme.body(size: 12, color: _mute)),
                    const SizedBox(height: 5),
                    TextField(
                      controller: _weight,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _line)),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Service', style: AppTheme.body(size: 12, color: _mute)),
                    const SizedBox(height: 5),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final sv in const ['standard', 'express'])
                        ChoiceChip(
                          label: Text(sv == 'standard' ? 'Standard' : 'Express'),
                          selected: _service == sv,
                          onSelected: (_) => setState(() => _service = sv),
                          selectedColor: _ink,
                          labelStyle: AppTheme.body(size: 12.5, color: _service == sv ? Colors.white : _mute),
                          showCheckmark: false,
                        ),
                    ]),
                  ]),
                ),
              ]),
            ],
            if (self)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text.raw(
                  "${tr("Vous êtes responsable de l'acheminement jusqu'au client")}${_cod > 0 ? tr(" ainsi que de l'encaissement du paiement à la livraison") : ''}${tr('. Le statut passera directement à « Expédiée ».')}",
                  style: AppTheme.body(size: 12.5, color: _mute),
                ),
              ),
            if (_error != null) _errorBox(_error!),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: (_busy || _picked == null) ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _orange,
                  disabledBackgroundColor: const Color(0xFFFFB98F),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(self ? 'Marquer comme expédiée' : "Créer l'expédition",
                        style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ═════════════════════════════ Annuler ═════════════════════════════
const _reasons = [
  ('out_of_stock', 'Rupture de stock', Icons.inventory_2_outlined),
  ('pricing_error', 'Erreur de prix', Icons.sell_outlined),
  ('unable_to_fulfill', 'Impossible à honorer', Icons.warning_amber_rounded),
  ('buyer_request', "Demande de l'acheteur", Icons.person_off_outlined),
  ('other', 'Autre', Icons.more_horiz_rounded),
];

String _template(String reason, SubOrder o) {
  final r = _ref(o);
  switch (reason) {
    case 'out_of_stock':
      return "${tr("Bonjour, nous sommes désolés mais l'un des articles de votre commande")} $r ${tr("n'est malheureusement plus en stock. Nous vous prions de nous excuser pour la gêne occasionnée.")}";
    case 'pricing_error':
      return '${tr('Bonjour, une erreur de tarification a été détectée sur votre commande')} $r. ${tr("Nous sommes dans l'obligation de l'annuler et nous nous excusons pour ce désagrément.")}';
    case 'unable_to_fulfill':
      return '${tr("Bonjour, nous ne sommes malheureusement pas en mesure d'honorer votre commande")} $r ${tr('pour le moment. Toutes nos excuses pour la gêne occasionnée.')}';
    case 'buyer_request':
      return '${tr('Bonjour, votre commande')} $r ${tr('a été annulée conformément à votre demande.')}';
    default:
      return '${tr('Bonjour, nous sommes désolés mais nous ne pouvons malheureusement pas traiter votre commande')} $r. ${tr('Nous vous prions de nous excuser pour la gêne occasionnée.')}';
  }
}

class _CancelSheet extends ConsumerStatefulWidget {
  final SubOrder order;
  final bool refuse;
  const _CancelSheet({required this.order, this.refuse = false});
  @override
  ConsumerState<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends ConsumerState<_CancelSheet> {
  String _reason = 'out_of_stock';
  late final TextEditingController _msg = TextEditingController(text: _template('out_of_stock', widget.order));
  bool _edited = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  void _pickReason(String r) {
    setState(() {
      _reason = r;
      if (!_edited) _msg.text = _template(r, widget.order);
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final text = _msg.text.trim();
    if (text.isEmpty) {
      setState(() => _error = tr("Un message d'excuse est requis pour annuler une commande."));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(supplierApiProvider).setOrderStatus(widget.order.id, 'cancelled',
          extra: {'cancellation_reason': _reason, 'apology_message': text});
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e is SupplierApiError ? e.message : tr('Statut non modifié.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            _handle(),
            Text(widget.refuse ? 'Refuser la commande' : 'Annuler la commande',
                style: AppTheme.body(size: 18, weight: FontWeight.w800, color: _ink)),
            const SizedBox(height: 4),
            Text(
                widget.refuse
                    ? "Le client est prévenu tout de suite, avec le motif et votre message d'excuse."
                    : "Un message d'excuse sera automatiquement envoyé à l'acheteur avec le motif de l'annulation.",
                style: AppTheme.body(size: 12.5, color: _mute)),
            const SizedBox(height: 14),
            Text(widget.refuse ? 'Motif du refus' : "Motif de l'annulation",
                style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final r in _reasons)
                ChoiceChip(
                  avatar: Icon(r.$3, size: 15, color: _reason == r.$1 ? _red : _mute),
                  label: Text(r.$2),
                  selected: _reason == r.$1,
                  onSelected: _busy ? null : (_) => _pickReason(r.$1),
                  selectedColor: _redSoft,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: _reason == r.$1 ? _red : _line),
                  labelStyle: AppTheme.body(size: 12.5, color: _reason == r.$1 ? _red : _mute),
                  showCheckmark: false,
                ),
            ]),
            const SizedBox(height: 14),
            Text("Message envoyé à l'acheteur", style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 6),
            TextField(
              controller: _msg,
              minLines: 4,
              maxLines: 8,
              enabled: !_busy,
              onChanged: (_) => _edited = true,
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                enabledBorder:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
              ),
            ),
            const SizedBox(height: 4),
            Text("Ce message sera visible par l'acheteur dans sa messagerie.",
                style: AppTheme.body(size: 11.5, color: _faint)),
            if (_error != null) _errorBox(_error!),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: _busy ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _red,
                  disabledBackgroundColor: const Color(0xFFF3A5A5),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(widget.refuse ? 'Confirmer le refus' : "Confirmer l'annulation",
                        style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
