// Paiement d'une formule d'abonnement — même parcours que la fenêtre du site
// (src/pages/SupplierPlanPage.jsx → PaymentModal) :
//   D17 (référence 6 chiffres + capture conseillée), virement bancaire (RIB + reçu),
//   espèces (code remis par l'équipe → activation immédiate).
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/api/customization_api.dart';
import '../../data/api/subscriptions_api.dart';

const _ink = Color(0xFF16161D);
const _mute = Color(0xFF6B7280);
const _faint = Color(0xFF9CA3AF);
const _line = Color(0xFFE5E7EB);
const _orange = Color(0xFFFF7A2B);
const _orangeSoft = Color(0xFFFFF3EC);
const _red = Color(0xFFDC2626);
const _redSoft = Color(0xFFFEF2F2);

const _d17RefLen = 6;
const _maxProofBytes = 10 * 1024 * 1024;

String _fmtTnd(double v) {
  final t = v.toStringAsFixed(3);
  return t.replaceFirst(RegExp(r'\.?0+$'), '');
}

String _cycle(int days) {
  if (days >= 360) return tr('an');
  if (days >= 28 && days <= 31) return tr('mois');
  return '$days ${tr('jours')}';
}

String _fmtRib(String rib) {
  final b = StringBuffer();
  for (var i = 0; i < rib.length; i++) {
    if (i == 2 || i == 5 || i == 18) b.write(' ');
    b.write(rib[i]);
  }
  return b.toString();
}

/// Ouvre la fenêtre de paiement. Renvoie true si un paiement a été déclaré / confirmé.
Future<bool> showPlanPaymentSheet(BuildContext context, SubPlan plan) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _PaymentSheet(plan: plan),
  );
  return ok == true;
}

class _PaymentSheet extends ConsumerStatefulWidget {
  final SubPlan plan;
  const _PaymentSheet({required this.plan});
  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  String? _method; // null | d17 | bank | cash
  String _pick = 'd17';
  PayInfo? _info;
  bool _infoError = false;
  bool _loading = false;
  String _error = '';

  final _ref = TextEditingController();
  final _cash = TextEditingController();
  PlatformFile? _proof;

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    try {
      final d = await ref.read(subscriptionsApiProvider).payInfo();
      if (mounted) setState(() => _info = d);
    } catch (_) {
      if (mounted) setState(() => _infoError = true);
    }
  }

  @override
  void dispose() {
    _ref.dispose();
    _cash.dispose();
    super.dispose();
  }

  Future<void> _pickProof() async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
    );
    if (f == null || !mounted) return;
    setState(() {
      _proof = f;
      _error = '';
    });
  }

  Future<String> _uploadProof() async {
    final f = _proof;
    if (f == null) return '';
    final Uint8List bytes = await f.readAsBytes();
    if (bytes.length > _maxProofBytes) throw SubscriptionError(tr('Fichier trop lourd (max 10 Mo).'));
    return ref.read(customizationApiProvider).uploadBytes(bytes, filename: f.name);
  }

  Future<void> _run(Future<void> Function() job, String fallback) async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      await job();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e is SubscriptionError ? e.message : tr(fallback));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _submitD17() {
    final r = _ref.text.trim();
    if (r.isEmpty) {
      setState(() => _error = tr('Indiquez la référence de la transaction D17.'));
      return;
    }
    if (r.length != _d17RefLen) {
      setState(() => _error = '${tr('La référence D17 contient')} $_d17RefLen ${tr('chiffres.')}');
      return;
    }
    _run(() async {
      final url = await _uploadProof();
      await ref.read(subscriptionsApiProvider).payD17(widget.plan.id, r, url);
    }, "L'envoi a échoué. Réessayez.");
  }

  void _submitBank() {
    if (_proof == null) {
      setState(() => _error = tr('Ajoutez la photo ou la capture du reçu de virement.'));
      return;
    }
    _run(() async {
      final url = await _uploadProof();
      await ref.read(subscriptionsApiProvider).payBank(widget.plan.id, url);
    }, "L'envoi a échoué. Réessayez.");
  }

  void _submitCash() {
    final c = _cash.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (c.isEmpty) {
      setState(() => _error = tr('Entrez le code remis par notre équipe.'));
      return;
    }
    _run(() => ref.read(subscriptionsApiProvider).confirmCash(c), 'Code invalide ou déjà utilisé.');
  }

  // ─────────────────────────── UI ───────────────────────────

  Widget _copyRow(String label, String value, {String? display}) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(color: const Color(0xFFF9FAFB), borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.raw(label, style: AppTheme.body(size: 11.5, color: _mute)),
              const SizedBox(height: 2),
              Text.raw(display ?? value, style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: _ink)),
            ]),
          ),
          IconButton(
            tooltip: tr('Copier'),
            icon: const Icon(Icons.copy_rounded, size: 19, color: _orange),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('Copié')));
            },
          ),
        ]),
      );

  Widget _step(int n, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: _orangeSoft, shape: BoxShape.circle),
            child: Text.raw('$n', style: AppTheme.body(size: 12, weight: FontWeight.w800, color: _orange)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children)),
        ]),
      );

  Widget _proofPicker({required bool required}) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _loading ? null : _pickProof,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
          child: Row(children: [
            Icon(_proof == null ? Icons.add_photo_alternate_outlined : Icons.check_circle_rounded,
                color: _proof == null ? _orange : const Color(0xFF16A34A)),
            const SizedBox(width: 10),
            Expanded(
              child: Text.raw(
                _proof?.name ?? tr(required ? 'Ajouter le reçu (photo ou PDF)' : 'Ajouter une capture (conseillé)'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 13.5, color: _proof == null ? _mute : _ink),
              ),
            ),
            if (_proof != null)
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 18, color: _faint),
                onPressed: _loading ? null : () => setState(() => _proof = null),
              ),
          ]),
        ),
      );

  Widget _primary(String label, VoidCallback onTap) => SizedBox(
        height: 50,
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _loading ? null : onTap,
          style: ElevatedButton.styleFrom(
            backgroundColor: _orange,
            disabledBackgroundColor: const Color(0xFFFFB98F),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: const StadiumBorder(),
          ),
          child: _loading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(label, style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
        ),
      );

  Widget _errorBox() => _error.isEmpty
      ? const SizedBox.shrink()
      : Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: _redSoft, borderRadius: BorderRadius.circular(12)),
          child: Text.raw(_error, style: AppTheme.body(size: 13, color: _red)),
        );

  InputDecoration _deco(String hint) => InputDecoration(
        hintText: tr(hint),
        isDense: true,
        counterText: '',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _orange)),
      );

  Widget _methodCard(String key, IconData icon, String title, String line, String note) {
    final sel = _pick == key;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _pick = key),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: sel ? _orangeSoft : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: sel ? _orange : _line, width: sel ? 1.5 : 1),
          ),
          child: Row(children: [
            Icon(icon, color: _orange),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: _ink)),
                const SizedBox(height: 2),
                Text.raw(line, style: AppTheme.body(size: 12.5, color: _mute)),
                Text(note, style: AppTheme.body(size: 11.5, color: _faint)),
              ]),
            ),
            Icon(sel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: sel ? _orange : _faint),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final info = _info;
    final bankOk = info?.bankAvailable == true;
    final price = '${_fmtTnd(plan.priceTnd)} TND';
    final title = switch (_method) {
      'd17' => 'Payer par D17',
      'bank' => 'Payer par virement',
      'cash' => 'Paiement en espèces',
      _ => 'Comment souhaitez-vous payer ?',
    };

    Widget body;
    if (_method == null) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _methodCard('d17', Icons.phone_iphone_rounded, 'D17', tr("Paiement mobile depuis l'application D17"),
            'Activation après vérification du paiement'),
        if (bankOk)
          _methodCard(
              'bank',
              Icons.account_balance_outlined,
              'Virement bancaire',
              '${tr('Virement sur le compte GROSHOP')}${info!.bankName.isNotEmpty ? ' (${info.bankName})' : ''}',
              'Activation après réception du virement'),
        _methodCard('cash', Icons.payments_outlined, 'Espèces', tr('Payé en main propre à notre équipe'),
            'Activation immédiate avec votre code'),
        if (_infoError)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text('Coordonnées de paiement indisponibles pour le moment. Réessayez plus tard ou contactez le support.',
                textAlign: TextAlign.center, style: AppTheme.body(size: 12.5, color: _faint)),
          ),
        const SizedBox(height: 8),
        SizedBox(
          height: 50,
          child: ElevatedButton(
            onPressed: (info == null && !_infoError)
                ? null
                : () => setState(() {
                      _method = _pick;
                      _error = '';
                    }),
            style: ElevatedButton.styleFrom(
              backgroundColor: _orange,
              disabledBackgroundColor: const Color(0xFFFFB98F),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: const StadiumBorder(),
            ),
            child: Text('Continuer', style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      ]);
    } else if (_method == 'd17') {
      final d17 = info ?? const PayInfo();
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _step(1, [
          Text.raw(
            '${tr('Envoyez')} $price ${tr("depuis l'application D17")}${d17.d17Number.isNotEmpty ? tr(' au compte :') : tr(' au compte GROSHOP.')}',
            style: AppTheme.body(size: 13.5, color: _ink),
          ),
          if (d17.d17Number.isNotEmpty) _copyRow(d17.d17Name, d17.d17Number),
        ]),
        _step(2, [
          Text.raw('${tr('Recopiez la référence de la transaction affichée par D17')} ($_d17RefLen ${tr('chiffres')}).',
              style: AppTheme.body(size: 13.5, color: _ink)),
        ]),
        Text('Référence de la transaction', style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 6),
        TextField(
          controller: _ref,
          keyboardType: TextInputType.number,
          maxLength: _d17RefLen,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() => _error = ''),
          style: AppTheme.body(size: 20, weight: FontWeight.w700, color: _ink),
          decoration: _deco('123456'),
        ),
        const SizedBox(height: 12),
        Text('Capture du reçu (conseillé, accélère la vérification)',
            style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 6),
        _proofPicker(required: false),
        const SizedBox(height: 14),
        _errorBox(),
        _primary(_loading ? 'Envoi…' : "J'ai payé, envoyer", _submitD17),
        const SizedBox(height: 8),
        Text('Votre formule est activée dès que notre équipe a vérifié le paiement.',
            textAlign: TextAlign.center, style: AppTheme.body(size: 12, color: _faint)),
      ]);
    } else if (_method == 'bank' && bankOk) {
      final b = info!;
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _step(1, [
          Text.raw('${tr('Faites un virement de')} $price ${tr('sur ce compte :')}',
              style: AppTheme.body(size: 13.5, color: _ink)),
          _copyRow('RIB${b.bankName.isNotEmpty ? ' · ${b.bankName}' : ''}', b.rib, display: _fmtRib(b.rib)),
          if (b.holder.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text.raw('${tr('Titulaire :')} ${b.holder}', style: AppTheme.body(size: 12.5, color: _mute)),
            ),
        ]),
        _step(2, [
          Text('Écrivez cette référence dans le motif du virement, pour que nous reconnaissions votre paiement :',
              style: AppTheme.body(size: 13.5, color: _ink)),
          _copyRow(tr('Motif du virement'), b.reference),
        ]),
        _step(3, [
          Text('Envoyez la photo ou la capture du reçu de virement.', style: AppTheme.body(size: 13.5, color: _ink)),
        ]),
        _proofPicker(required: true),
        const SizedBox(height: 14),
        _errorBox(),
        _primary(_loading ? 'Envoi…' : "J'ai fait le virement, envoyer", _submitBank),
        const SizedBox(height: 8),
        Text('Votre formule est activée dès que le virement arrive sur notre compte (en général 24 à 48 h).',
            textAlign: TextAlign.center, style: AppTheme.body(size: 12, color: _faint)),
      ]);
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Entrez le code que notre équipe vous a remis après votre paiement en espèces. Votre formule est activée immédiatement.',
          style: AppTheme.body(size: 13.5, color: _mute),
        ),
        const SizedBox(height: 14),
        Text('Code de paiement', style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 6),
        TextField(
          controller: _cash,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          onChanged: (_) => setState(() => _error = ''),
          style: AppTheme.body(size: 17, weight: FontWeight.w700, color: _ink),
          decoration: _deco('Code'),
        ),
        const SizedBox(height: 14),
        _errorBox(),
        _primary(_loading ? 'Vérification…' : 'Activer ma formule', _submitCash),
      ]);
    }

    return PopScope(
      canPop: !_loading,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: _line, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_method != null)
                IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, color: _ink),
                  onPressed: _loading
                      ? null
                      : () => setState(() {
                            _method = null;
                            _error = '';
                          }),
                ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: AppTheme.body(size: 18, weight: FontWeight.w800, color: _ink)),
                  const SizedBox(height: 2),
                  Text.raw('${plan.name} · $price / ${_cycle(plan.durationDays)}',
                      style: AppTheme.body(size: 13, color: _mute)),
                ]),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: _mute),
                onPressed: _loading ? null : () => Navigator.pop(context, false),
              ),
            ]),
            const SizedBox(height: 16),
            body,
          ]),
        ),
      ),
    );
  }
}
