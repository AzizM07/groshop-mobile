import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../data/api/customization_api.dart';
import '../../data/models/messaging_models.dart';
import '../../state/cart_provider.dart';
import 'chat_parts.dart';

const _purple = Color(0xFF6D3EF5);
const _tint = Color(0xFFF3EEFF);
const _green = Color(0xFF0E9F6E);
const _red = Color(0xFFB91C1C);

String _money(num n) => n.toStringAsFixed(2).replaceAll('.', ',');

/// Demande de personnalisation, devis reçu, devis accepté ou refusé (comme le site) :
/// le fournisseur envoie son prix, l'acheteur accepte (→ panier) ou refuse.
class QuoteCard extends ConsumerStatefulWidget {
  final ChatMessage message;
  final bool mine, supplierSide;
  final VoidCallback onChanged;
  const QuoteCard({super.key, required this.message, required this.mine, required this.supplierSide, required this.onChanged});

  @override
  ConsumerState<QuoteCard> createState() => _QuoteCardState();
}

class _QuoteCardState extends ConsumerState<QuoteCard> {
  bool _busy = false;

  Map<String, dynamic> get _q => widget.message.quote!;
  String get _status => '${_q['status'] ?? ''}';

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _reject(String question) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.pop(c, true), child: const Text('Refuser', style: TextStyle(color: _red))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(customizationApiProvider).reject('${_q['id']}');
      widget.onChanged();
    } catch (e) {
      if (mounted) _snack(apiErrorMessage(e, 'Impossible de refuser le devis.'));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await ref.read(customizationApiProvider).accept('${_q['id']}');
      await ref.read(cartProvider.notifier).refresh();
      widget.onChanged();
      if (mounted) context.go('/panier');
    } catch (e) {
      if (mounted) _snack(apiErrorMessage(e, "Impossible d'accepter le devis."));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _sendQuote() async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _QuoteForm(quote: _q),
    );
    if (sent == true) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.message.messageType;
    if (type == 'quote_accepted' || type == 'quote_rejected') {
      final ok = type == 'quote_accepted';
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: _pill(ok ? 'Devis accepté' : 'Devis refusé', ok ? _green : _red, ok ? const Color(0xFFE9F9F0) : const Color(0xFFFEF2F2),
              ok ? GsIcons.check : GsIcons.circleX),
        ),
      );
    }
    if (widget.message.quote == null) {
      return Align(
        alignment: widget.mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: chatLine)),
          child: Text(widget.message.content.isNotEmpty ? widget.message.content : 'Devis',
              style: AppTheme.body(size: 13, color: chatMute)),
        ),
      );
    }
    final answer = type == 'quote_response';
    return Align(
      alignment: widget.mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: widget.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x406D3EF5), width: 1.5),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  color: answer ? _purple : _tint,
                  child: Row(children: [
                    Icon(GsIcons.sparkles, size: 14, color: answer ? Colors.white : _purple),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(answer ? 'Devis proposé' : 'Demande de personnalisation',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: answer ? Colors.white : _purple)),
                    ),
                  ]),
                ),
                Padding(padding: const EdgeInsets.all(14), child: answer ? _answer() : _request()),
              ]),
            ),
            const SizedBox(height: 4),
            Text(chatTime(widget.message.createdAt), style: AppTheme.body(size: 11, color: chatFaint)),
          ]),
        ),
      ),
    );
  }

  Widget _title() => Text.raw('${_q['product_name'] ?? ''}',
      style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: chatInk));

  Widget _request() {
    final values = _q['values'] is List ? (_q['values'] as List).whereType<Map>().toList() : const <Map>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(),
      const SizedBox(height: 4),
      Text('Quantité : ${_q['quantity'] ?? 1}', style: AppTheme.body(size: 12.5, color: chatMute)),
      const SizedBox(height: 10),
      for (final v in values)
        if ('${v['value'] ?? ''}'.isNotEmpty) _value(v),
      const SizedBox(height: 4),
      if (_status == 'pending' && widget.supplierSide)
        Row(children: [
          Expanded(child: _primary('Envoyer un devis', GsIcons.send, _busy ? null : _sendQuote)),
          const SizedBox(width: 6),
          _ghost('Refuser', () => _reject('Refuser cette demande ?')),
        ])
      else
        _statusPill(request: true),
    ]);
  }

  Widget _value(Map v) {
    final val = '${v['value']}', type = '${v['field_type']}';
    Widget body;
    if (type == 'image') {
      body = GestureDetector(
        onTap: () => openExternal(context, val),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: CachedNetworkImage(
              cacheManager: AppImageCache.instance,
              imageUrl: val,
              height: 110,
              fit: BoxFit.contain,
              alignment: Alignment.centerLeft,
              errorWidget: (_, __, ___) => const Icon(GsIcons.imageOff, color: chatFaint)),
        ),
      );
    } else if (type == 'file') {
      body = GestureDetector(
        onTap: () => openExternal(context, val),
        child: Text('Ouvrir le fichier',
            style: AppTheme.body(size: 12.5, weight: FontWeight.w600, color: chatOrange)
                .copyWith(decoration: TextDecoration.underline)),
      );
    } else if (type == 'color') {
      final hex = int.tryParse(val.replaceAll('#', ''), radix: 16);
      body = Row(children: [
        if (hex != null && val.replaceAll('#', '').length == 6)
          Container(
              width: 20,
              height: 20,
              margin: const EdgeInsetsDirectional.only(end: 6),
              decoration: BoxDecoration(
                  color: Color(0xFF000000 | hex), borderRadius: BorderRadius.circular(5), border: Border.all(color: chatLine))),
        Flexible(child: Text.raw(val, style: AppTheme.body(size: 12.5, color: chatInk))),
      ]);
    } else {
      body = Text.raw(val, style: AppTheme.body(size: 12.5, color: chatInk));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 84,
            child: Text('${v['label']} :', style: AppTheme.body(size: 11.5, weight: FontWeight.w600, color: chatMute))),
        Expanded(child: body),
      ]),
    );
  }

  Widget _answer() {
    final price = double.tryParse('${_q['quoted_price_tnd'] ?? 0}') ?? 0;
    final qty = int.tryParse('${_q['quantity'] ?? 1}') ?? 1;
    final note = '${_q['supplier_note'] ?? ''}'.trim();
    final expired = _q['is_expired'] == true;
    final until = DateTime.tryParse('${_q['expires_at'] ?? ''}');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: _tint, borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Prix unitaire', style: AppTheme.body(size: 11.5, weight: FontWeight.w600, color: _purple)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.raw('${_money(price)} TND', style: AppTheme.body(size: 24, weight: FontWeight.w800, color: chatInk)),
          ),
          const Divider(height: 16, color: Color(0x336D3EF5)),
          Row(children: [
            Expanded(
                child: Text.raw('$qty × ${_money(price)}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: chatMute))),
            Text.raw('${_money(price * qty)} TND', style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _purple)),
          ]),
        ]),
      ),
      if (note.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text.raw(note, style: AppTheme.body(size: 12.5, color: const Color(0xFF3D4853)).copyWith(height: 1.5)),
      ],
      const SizedBox(height: 8),
      Text(
          expired
              ? 'Devis expiré'
              : until == null
                  ? "Sans date d'expiration"
                  : "Valide jusqu'au ${until.day.toString().padLeft(2, '0')}/${until.month.toString().padLeft(2, '0')}/${until.year}",
          style: AppTheme.body(size: 11.5, color: expired ? _red : chatMute)),
      const SizedBox(height: 10),
      if (!widget.supplierSide && _status == 'quoted' && !expired)
        Row(children: [
          Expanded(child: _primary(_busy ? 'Ajout au panier…' : 'Accepter', GsIcons.shoppingCart, _busy ? null : _accept)),
          const SizedBox(width: 6),
          _ghost('Refuser', () => _reject('Refuser ce devis ?')),
        ])
      else
        _statusPill(),
    ]);
  }

  Widget _statusPill({bool request = false}) => switch (_status) {
        'accepted' => _pill('Accepté', _green, const Color(0xFFE9F9F0), GsIcons.check),
        'rejected' => _pill('Refusé', _red, const Color(0xFFFEF2F2), GsIcons.circleX),
        'expired' => _pill('Expiré', chatMute, chatBg, GsIcons.clock),
        'quoted' => request
            ? _pill('Devis envoyé, voir plus bas', _purple, _tint, GsIcons.check)
            : _pill("En attente de la réponse de l'acheteur", _purple, _tint, GsIcons.clock),
        _ => _pill('En attente du fournisseur', chatMute, chatBg, GsIcons.clock),
      };

  Widget _pill(String t, Color c, Color bg, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: c),
          const SizedBox(width: 5),
          Flexible(child: Text(t, style: AppTheme.body(size: 12, weight: FontWeight.w600, color: c))),
        ]),
      );

  Widget _primary(String t, IconData i, VoidCallback? tap) => FilledButton(
        onPressed: tap,
        style: FilledButton.styleFrom(
            backgroundColor: _purple,
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(i, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
              child: Text(t,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 13, weight: FontWeight.w600, color: Colors.white))),
        ]),
      );

  Widget _ghost(String t, VoidCallback tap) => OutlinedButton(
        onPressed: _busy ? null : tap,
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            foregroundColor: const Color(0xFF3D4853),
            side: const BorderSide(color: chatLine),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        child: Text(t, style: AppTheme.body(size: 13, weight: FontWeight.w500, color: const Color(0xFF3D4853))),
      );
}

/// Fournisseur : prix, durée de validité et message.
class _QuoteForm extends ConsumerStatefulWidget {
  final Map<String, dynamic> quote;
  const _QuoteForm({required this.quote});
  @override
  ConsumerState<_QuoteForm> createState() => _QuoteFormState();
}

class _QuoteFormState extends ConsumerState<_QuoteForm> {
  final _price = TextEditingController(), _note = TextEditingController();
  int _days = 7;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _value => double.tryParse(_price.text.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _submit() async {
    if (_value <= 0) {
      setState(() => _error = 'Renseignez un prix unitaire valide.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(customizationApiProvider)
          .sendQuote('${widget.quote['id']}', price: _value, validityDays: _days, note: _note.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = apiErrorMessage(e, "Erreur lors de l'envoi du devis.");
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final qty = int.tryParse('${widget.quote['quantity'] ?? 1}') ?? 1;
    InputDecoration deco(String hint) => InputDecoration(
          hintText: tr(hint),
          hintStyle: AppTheme.body(size: 14, color: chatFaint),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: chatLine)),
          focusedBorder:
              OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _purple, width: 1.5)),
        );
    Widget label(String t) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(t, style: AppTheme.body(size: 13, weight: FontWeight.w600, color: const Color(0xFF3D4853))));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text.raw('${widget.quote['product_name'] ?? ''}',
                style: AppTheme.body(size: 16, weight: FontWeight.w700, color: chatInk)),
            Text('Quantité demandée : $qty', style: AppTheme.body(size: 12.5, color: chatMute)),
            label('Prix unitaire (TND)'),
            TextField(
                controller: _price,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: AppTheme.body(size: 16, weight: FontWeight.w600, color: chatInk),
                decoration: deco('0,000')),
            label('Validité du devis'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final d in const [3, 7, 14, 30])
                ChoiceChip(
                  label: Text('$d jours'),
                  selected: _days == d,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _days = d),
                  backgroundColor: Colors.white,
                  selectedColor: _tint,
                  side: BorderSide(color: _days == d ? _purple : chatLine),
                  labelStyle: AppTheme.body(size: 13, weight: FontWeight.w500, color: _days == d ? _purple : chatInk),
                ),
            ]),
            label("Message pour l'acheteur"),
            TextField(
                controller: _note,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                style: AppTheme.body(size: 14, color: chatInk),
                decoration: deco('Détails, délai, conditions spéciales…').copyWith(counterText: '')),
            if (_value > 0)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text.raw('$qty × ${_money(_value)} = ${_money(_value * qty)} TND',
                    style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _purple)),
              ),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: AppTheme.body(size: 13, color: const Color(0xFFE11900)))),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                  backgroundColor: _purple,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: Text(_busy ? 'Envoi…' : 'Envoyer le devis',
                  style: AppTheme.body(size: 15, weight: FontWeight.w600, color: Colors.white)),
            ),
          ]),
        ),
      ),
    );
  }
}
