import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../../data/api/supplier_access_reviews_api.dart';
import 'chat_parts.dart';

/// Fournisseur : ce client voit-il mes prix masqués ? Donner ou retirer l'accès
/// (ce produit ou tout le catalogue), comme sur le site.
class AccessBanner extends ConsumerStatefulWidget {
  final String userId, buyerName;
  final String? productId;
  const AccessBanner({super.key, required this.userId, required this.buyerName, this.productId});

  @override
  ConsumerState<AccessBanner> createState() => _AccessBannerState();
}

class _AccessBannerState extends ConsumerState<AccessBanner> {
  Map<String, dynamic>? _s;
  bool _busy = false;

  SupplierAccessReviewsApi get _api => ref.read(supplierAccessReviewsApiProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AccessBanner old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId || old.productId != widget.productId) _load();
  }

  Future<void> _load() async {
    try {
      final s = await _api.check(widget.userId, productId: widget.productId);
      if (mounted) setState(() => _s = s);
    } catch (_) {}
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _revoke(String type) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text("Révoquer l'accès de ${widget.buyerName} ?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Révoquer')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _api.revokeById(type, '${_s!['unlock_id']}');
      ref.invalidate(supplierUnlocksProvider);
      await _load();
    } catch (_) {
      if (mounted) _snack('Échec de la révocation.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _give() async {
    final r = await showModalBottomSheet<(bool, int?)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _GiveSheet(hasProduct: widget.productId != null, productName: '${_s?['product_name'] ?? ''}'),
    );
    if (r == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _api.unlock(widget.userId, productId: r.$1 ? widget.productId : null, days: r.$2);
      ref.invalidate(supplierUnlocksProvider);
      await _load();
    } catch (_) {
      if (mounted) _snack('Échec du déblocage. Réessayez.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null || s.isEmpty) return const SizedBox.shrink();
    final type = '${s['unlock_type'] ?? 'none'}';
    final open = type == 'supplier' || type == 'product' || type == 'auto_verified';
    final exp = DateTime.tryParse('${s['expires_at'] ?? ''}');
    final until = exp == null
        ? 'Aucune expiration'
        : 'Expire le ${exp.day.toString().padLeft(2, '0')}/${exp.month.toString().padLeft(2, '0')}/${exp.year}';
    final (icon, title, text) = switch (type) {
      'auto_verified' => (GsIcons.shieldCheck, 'Boutique vérifiée', 'Accès automatique GROSHOP — non révocable.'),
      'supplier' => (GsIcons.lockOpen, 'Catalogue entier débloqué', until),
      'product' => (GsIcons.lockOpen, 'Ce produit est débloqué', until),
      'public' => (
          GsIcons.eye,
          'Prix visibles par tous',
          widget.productId != null
              ? 'Ce produit a un prix public : aucun accès à donner.'
              : 'Tous vos prix sont publics : aucun accès à donner.'
        ),
      _ => (GsIcons.lock, 'Prix masqués pour ce client', 'Débloquez ce produit ou tout votre catalogue.'),
    };
    final c = open ? const Color(0xFF059669) : chatMute;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: chatLine))),
      child: Row(children: [
        Icon(icon, size: 18, color: c),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 13, weight: FontWeight.w500, color: chatInk)),
            Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 11.5, color: chatMute)),
          ]),
        ),
        if (type == 'supplier' || type == 'product')
          TextButton(
              onPressed: _busy ? null : () => _revoke(type),
              child: Text('Révoquer', style: AppTheme.body(size: 13, weight: FontWeight.w500, color: chatMute)))
        else if (type != 'public' && type != 'auto_verified')
          FilledButton(
            onPressed: _busy ? null : _give,
            style: FilledButton.styleFrom(
                backgroundColor: chatOrange,
                shape: const StadiumBorder(),
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14)),
            child: Text("Donner l'accès", style: AppTheme.body(size: 12.5, weight: FontWeight.w600, color: Colors.white)),
          ),
      ]),
    );
  }
}

/// Portée (ce produit / tout le catalogue) et durée de l'accès.
class _GiveSheet extends StatefulWidget {
  final bool hasProduct;
  final String productName;
  const _GiveSheet({required this.hasProduct, required this.productName});
  @override
  State<_GiveSheet> createState() => _GiveSheetState();
}

class _GiveSheetState extends State<_GiveSheet> {
  late bool _product = widget.hasProduct;
  int? _days;

  @override
  Widget build(BuildContext context) {
    Widget scope(String title, String sub, bool value) {
      final on = _product == value;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _product = value),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: on ? chatOrange : chatLine, width: on ? 1.6 : 1)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: AppTheme.body(size: 14, weight: FontWeight.w600, color: chatInk)),
                  Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12.5, color: chatMute)),
                ]),
              ),
              Icon(on ? Icons.radio_button_checked : GsIcons.circle, size: 20, color: on ? chatOrange : chatFaint),
            ]),
          ),
        ),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text("Donner l'accès aux prix", style: AppTheme.body(size: 17, weight: FontWeight.w600, color: chatInk)),
          const SizedBox(height: 14),
          if (widget.hasProduct)
            scope('Ce produit seulement', widget.productName.isEmpty ? 'Le produit de cette discussion' : widget.productName, true),
          scope('Tout mon catalogue', 'Tous vos prix masqués deviennent visibles pour ce client.', false),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (d, l) in const [(null, 'Permanent'), (30, '30 jours'), (90, '90 jours'), (180, '180 jours')])
              ChoiceChip(
                label: Text(l),
                selected: _days == d,
                showCheckmark: false,
                onSelected: (_) => setState(() => _days = d),
                backgroundColor: Colors.white,
                selectedColor: const Color(0xFFFFF1E0),
                side: BorderSide(color: _days == d ? chatOrange : chatLine),
                labelStyle: AppTheme.body(size: 13, weight: FontWeight.w500, color: chatInk),
              ),
          ]),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, (_product, _days)),
            style: FilledButton.styleFrom(
                backgroundColor: chatOrange, minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
            child: Text("Donner l'accès", style: AppTheme.body(size: 15, weight: FontWeight.w600, color: Colors.white)),
          ),
        ]),
      ),
    );
  }
}
