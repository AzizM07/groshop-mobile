// lib/features/supplier/supplier_badge_screen.dart — BADGE_APP_V113
// Achat du badge Vérifié (99 DT / an) : D17 ou virement + reçu -> validation par l'équipe.
//   GET /store/badge/   POST /store/badge/pay/
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';

import '../../core/theme.dart';
import '../../data/api/api_client.dart';
import '../../data/api/customization_api.dart';

const _orange = Color(0xFFFF8A00);
const _orangeSoft = Color(0xFFFFEEDB);
const _ink = Color(0xFF1E1E2D);
const _mute = Color(0xFF6B6B7B);
const _grid = Color(0xFFE9E9EF);
const _green = Color(0xFFE2F8EE);
const _greenInk = Color(0xFF0B7A4F);
const _pink = Color(0xFFFFE8EA);
const _pinkInk = Color(0xFFB4233C);
const _maxProofBytes = 10 * 1024 * 1024;

String? _errMsg(dynamic d) {
  if (d is Map) {
    final e = d['error'] ?? d['detail'];
    if (e != null) return e.toString();
  }
  return null;
}

class _BadgeData {
  final double price;
  final bool active;
  final String? expiresAt;
  final int daysLeft;
  final bool canRenew;
  final bool eligible;
  final bool pending;
  final String lastStatus;
  final String lastNote;
  final bool bankAvailable;
  final String rib;
  final String holder;
  final String bank;
  final String reference;
  final String d17Number;
  final String d17Name;

  const _BadgeData({
    required this.price,
    required this.active,
    required this.expiresAt,
    required this.daysLeft,
    required this.canRenew,
    required this.eligible,
    required this.pending,
    required this.lastStatus,
    required this.lastNote,
    required this.bankAvailable,
    required this.rib,
    required this.holder,
    required this.bank,
    required this.reference,
    required this.d17Number,
    required this.d17Name,
  });

  factory _BadgeData.fromJson(Map m) {
    final last = m['last'] is Map ? m['last'] as Map : const {};
    final bank = m['bank'] is Map ? m['bank'] as Map : const {};
    final d17 = m['d17'] is Map ? m['d17'] as Map : const {};
    return _BadgeData(
      price: double.tryParse('${m['price_tnd']}') ?? 99,
      active: m['active'] == true,
      expiresAt: m['expires_at']?.toString(),
      daysLeft: (m['days_left'] as num?)?.toInt() ?? 0,
      canRenew: m['can_renew'] == true,
      eligible: m['eligible'] == true,
      pending: m['pending'] == true,
      lastStatus: last['status']?.toString() ?? '',
      lastNote: last['note']?.toString() ?? '',
      bankAvailable: bank['available'] == true,
      rib: bank['rib']?.toString() ?? '',
      holder: bank['holder']?.toString() ?? '',
      bank: bank['bank']?.toString() ?? '',
      reference: bank['reference']?.toString() ?? '',
      d17Number: d17['number']?.toString() ?? '',
      d17Name: d17['name']?.toString() ?? '',
    );
  }
}

final _badgeProvider = FutureProvider.autoDispose<_BadgeData>((ref) async {
  final Dio dio = ref.read(dioProvider);
  final r = await dio.get('/store/badge/');
  final code = r.statusCode ?? 0;
  if (code < 200 || code >= 300 || r.data is! Map) {
    throw Exception(_errMsg(r.data) ?? 'Chargement impossible.');
  }
  return _BadgeData.fromJson(r.data as Map);
});

class SupplierBadgeScreen extends ConsumerStatefulWidget {
  const SupplierBadgeScreen({super.key});
  @override
  ConsumerState<SupplierBadgeScreen> createState() => _SupplierBadgeScreenState();
}

class _SupplierBadgeScreenState extends ConsumerState<SupplierBadgeScreen> {
  bool _showForm = false;
  String _method = 'd17';
  final _ref = TextEditingController();
  PlatformFile? _proof;
  bool _busy = false;
  String _error = '';

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  String _date(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }

  Future<void> _pick() async {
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

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final f = _proof;
    if (f == null) {
      setState(() => _error = tr('Ajoutez la capture ou la photo du paiement.'));
      return;
    }
    if (_method == 'd17' && _ref.text.trim().isEmpty) {
      setState(() => _error = tr('Indiquez la référence de la transaction D17.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final Uint8List bytes = await f.readAsBytes();
      if (bytes.length > _maxProofBytes) throw Exception(tr('Fichier trop lourd (max 10 Mo).'));
      final url = await ref.read(customizationApiProvider).uploadBytes(bytes, filename: f.name);
      final r = await ref.read(dioProvider).post('/store/badge/pay/', data: {
        'method': _method,
        'd17_reference': _ref.text.trim(),
        'proof_image_url': url,
      });
      final code = r.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        throw Exception(_errMsg(r.data) ?? tr("L'envoi a échoué. Réessayez."));
      }
      if (!mounted) return;
      setState(() {
        _showForm = false;
        _proof = null;
        _ref.clear();
      });
      ref.invalidate(_badgeProvider);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_badgeProvider);
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: _ink,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.canPop() ? context.pop() : context.go('/supplier/settings'),
        ),
        title: Text('Badge Vérifié', style: AppTheme.body(size: 17, weight: FontWeight.w800, color: _ink)),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: _orange)),
        error: (_, __) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Impossible de charger le badge.', style: AppTheme.body(size: 14, color: _mute)),
              const SizedBox(height: 12),
              TextButton(onPressed: () => ref.invalidate(_badgeProvider), child: Text('Réessayer')),
            ]),
          ),
        ),
        data: _content,
      ),
    );
  }

  Widget _banner(Color bg, Color fg, String text) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: Text(text, style: AppTheme.body(size: 13.5, weight: FontWeight.w600, color: fg)),
      );

  BoxDecoration get _cardDeco => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _grid),
        boxShadow: const [BoxShadow(color: Color(0x121B1B3A), blurRadius: 24, offset: Offset(0, 8))],
      );

  Widget _content(_BadgeData b) {
    final price = b.price.round();
    final canBuy = b.eligible && !b.pending && b.canRenew;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        if (b.active)
          _banner(_green, _greenInk,
              "Votre badge est actif jusqu'au ${_date(b.expiresAt)} (${b.daysLeft} jours restants)."),
        if (b.pending)
          _banner(_orangeSoft, const Color(0xFF8A4B00), 'En attente de validation — nous vérifions votre paiement.'),
        if (!b.pending && !b.active && b.lastStatus == 'rejected')
          _banner(_pink, _pinkInk,
              'Paiement refusé${b.lastNote.isNotEmpty ? ' : ${b.lastNote}' : '.'} Vous pouvez réessayer.'),
        if (!b.eligible)
          _banner(_orangeSoft, const Color(0xFF8A4B00),
              "Votre boutique doit d'abord être validée par notre équipe pour acheter le badge."),
        Container(
          padding: const EdgeInsets.all(18),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: _cardDeco,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('Prix pour 1 an', style: AppTheme.body(size: 14, color: _mute))),
              Text('$price TND', style: AppTheme.body(size: 26, weight: FontWeight.w800, color: _ink)),
            ]),
            const SizedBox(height: 12),
            for (final t in const [
              'Badge Vérifié sur votre boutique et vos produits',
              'Plus de confiance de la part des acheteurs',
              'Meilleure visibilité dans la recherche',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.check_rounded, size: 18, color: _orange),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t, style: AppTheme.body(size: 13.5, color: _ink))),
                ]),
              ),
          ]),
        ),
        if (canBuy && !_showForm)
          _bigButton(b.active ? 'Renouveler le badge' : 'Acheter le badge', () => setState(() => _showForm = true)),
        if (canBuy && _showForm) _form(b, price),
      ],
    );
  }

  Widget _bigButton(String label, VoidCallback? onTap) => SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: onTap,
          style: ElevatedButton.styleFrom(
            backgroundColor: _orange,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: Text(label, style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
        ),
      );

  Widget _copyRow(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: AppTheme.body(size: 12, color: _mute)),
            const SizedBox(height: 2),
            Text(value, style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: _ink)),
          ]),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: value));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copié'), duration: const Duration(seconds: 1)));
          },
          style: TextButton.styleFrom(
            backgroundColor: _orangeSoft,
            foregroundColor: _orange,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text('Copier', style: AppTheme.body(size: 13, weight: FontWeight.w700, color: _orange)),
        ),
      ]),
    );
  }

  Widget _methodChip(String key, String label, bool enabled) {
    final sel = _method == key;
    return Expanded(
      child: GestureDetector(
        onTap: enabled ? () => setState(() => _method = key) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? _orangeSoft : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: sel ? _orange : _grid, width: 1.5),
            ),
            child: Text(label, style: AppTheme.body(size: 14, weight: FontWeight.w700, color: sel ? _orange : _ink)),
          ),
        ),
      ),
    );
  }

  Widget _form(_BadgeData b, int price) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDeco,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('1. Payez $price TND', style: AppTheme.body(size: 15, weight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 10),
        Row(children: [
          _methodChip('d17', 'D17', true),
          const SizedBox(width: 8),
          _methodChip('bank', 'Virement', b.bankAvailable),
        ]),
        const SizedBox(height: 8),
        if (_method == 'd17') ...[
          _copyRow('Numéro D17', b.d17Number),
          _copyRow('Nom', b.d17Name),
          const SizedBox(height: 6),
          Text('Référence de la transaction D17', style: AppTheme.body(size: 12, color: _mute)),
          const SizedBox(height: 4),
          TextField(
            controller: _ref,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _grid)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _grid)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _orange, width: 1.5)),
            ),
          ),
        ] else ...[
          _copyRow('RIB', b.rib),
          _copyRow('Titulaire', b.holder),
          _copyRow('Banque', b.bank),
          _copyRow('Motif du virement (obligatoire)', b.reference),
        ],
        const SizedBox(height: 16),
        Text('2. Envoyez votre preuve', style: AppTheme.body(size: 15, weight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: _busy ? null : _pick,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _orangeSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _orange),
            ),
            child: Text(
              _proof?.name ?? 'Choisir la capture / photo du paiement',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _orange),
            ),
          ),
        ),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_error, style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _pinkInk)),
          ),
        const SizedBox(height: 14),
        _bigButton(_busy ? 'Envoi…' : "J'ai payé — envoyer", _busy ? null : _submit),
      ]),
    );
  }
}
