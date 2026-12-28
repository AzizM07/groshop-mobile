// Notes de l'équipe GROSHOP sur les produits : carte de l'accueil, bandeau du formulaire, note en direct.
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/api/supplier_api.dart';
import '../../../data/models/product_perf.dart';
import 'perf_parts.dart';
import 'product_score.dart';

/// Accueil : les notes à traiter.
class ProductNotesCard extends ConsumerStatefulWidget {
  const ProductNotesCard({super.key});
  @override
  ConsumerState<ProductNotesCard> createState() => _ProductNotesCardState();
}

class _ProductNotesCardState extends ConsumerState<ProductNotesCard> {
  bool _all = false;
  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(productNotesProvider).valueOrNull ?? const <ProductNote>[];
    if (notes.isEmpty) return const SizedBox.shrink();
    final n = notes.length;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: sBox(r: 18, line: sOrange),
      child: Column(children: [
        Row(children: [
          const NoteMark(size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n > 1 ? "$n notes de l'équipe GROSHOP" : "Une note de l'équipe GROSHOP", style: sText(16, w: FontWeight.w600, h: 1.3)),
              Text('Corrigez le produit ou répondez-nous.', style: sText(13, c: sMute, h: 1.4)),
            ]),
          ),
        ]),
        const SizedBox(height: 6),
        for (final (i, p) in (_all ? notes : notes.take(3)).indexed)
          InkWell(
            onTap: () => context.push('/supplier/products/${p.id}/edit'),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: sLine))),
              child: Row(children: [
                SThumb(p.image, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.raw(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sText(14.5, w: FontWeight.w500, h: 1.35)),
                    Text.raw(p.note, maxLines: 2, overflow: TextOverflow.ellipsis, style: sText(13.5, c: sMute, h: 1.4)),
                  ]),
                ),
                const SizedBox(width: 10),
                Text('Ouvrir', style: sText(14, w: FontWeight.w600, c: sOrange)),
              ]),
            ),
          ),
        if (n > 3)
          TextButton(
              onPressed: () => setState(() => _all = !_all),
              child: Text(_all ? 'Voir moins' : 'Voir les ${n - 3} autres', style: sText(14, c: sMute))),
      ]),
    );
  }
}

/// Formulaire produit : lire la note, puis corriger et renvoyer, ou répondre à l'équipe.
class ProductNoteBanner extends ConsumerStatefulWidget {
  final Map<String, dynamic> review;
  final VoidCallback onFix;
  final ValueChanged<String> onAnswered;
  const ProductNoteBanner({super.key, required this.review, required this.onFix, required this.onAnswered});
  @override
  ConsumerState<ProductNoteBanner> createState() => _ProductNoteBannerState();
}

class _ProductNoteBannerState extends ConsumerState<ProductNoteBanner> {
  final _text = TextEditingController();
  bool _writing = false, _busy = false;
  String _error = '';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _open(String url) async {
    final u = Uri.tryParse(url);
    if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  Future<void> _send() async {
    final m = _text.text.trim();
    if (m.length < 3) {
      setState(() => _error = 'Écrivez votre réponse.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await ref.read(supplierApiProvider).answerNote('${widget.review['id']}', m);
      ref.invalidate(productNotesProvider);
      ref.invalidate(supplierMyProductsProvider);
      widget.onAnswered(m);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = "Votre réponse n'est pas partie. Réessayez.";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.review;
    final refused = r['status'] == 'rejected', reason = '${r['reason'] ?? ''}'.trim(), doc = '${r['document_url'] ?? ''}';
    if (reason.isNotEmpty && r['acknowledged'] == true) {
      final reply = '${r['reply'] ?? ''}'.trim();
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: sBox(r: 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              width: 30, height: 30, decoration: const BoxDecoration(color: Color(0xFF16A34A), shape: BoxShape.circle),
              child: const Icon(GsIcons.check, size: 17, color: Colors.white)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r['reply_kind'] == 'fixed' ? 'Produit renvoyé' : 'Réponse envoyée', style: sText(16, w: FontWeight.w600)),
              Text("L'équipe GROSHOP vérifie et vous prévient.", style: sText(14, c: sMute, h: 1.5)),
              if (reply.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text.raw(reply, style: sText(14.5, h: 1.5))),
            ]),
          ),
        ]),
      );
    }
    if (!refused && reason.isEmpty) return const SizedBox.shrink();
    final image = RegExp(r'\.(png|jpe?g|webp)(\?|$)', caseSensitive: false).hasMatch(doc);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: sBox(r: 18, line: sOrange),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const NoteMark(size: 32),
          const SizedBox(width: 12),
          Expanded(
              child: Text(refused ? "Votre produit n'a pas été validé" : "Une note de l'équipe GROSHOP",
                  style: sText(17, w: FontWeight.w600, h: 1.3))),
        ]),
        if (reason.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text.raw(reason, style: sText(15.5, h: 1.55))),
        if (doc.isNotEmpty) ...[
          const SizedBox(height: 12),
          if (image)
            GestureDetector(
              onTap: () => _open(doc),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(doc, height: 200, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
              ),
            ),
          SButton('Voir le document joint', icon: GsIcons.paperclip, onTap: () => _open(doc)),
        ],
        const SizedBox(height: 12),
        Text(
            r['status'] == 'approved'
                ? "Corrigez le produit plus bas puis enregistrez-le : il quitte le site le temps de notre validation. Ou répondez-nous : il reste en ligne."
                : 'Corrigez le produit plus bas puis enregistrez-le : nous le validons ensuite. Ou répondez-nous.',
            style: sText(14, c: sMute, h: 1.5)),
        const SizedBox(height: 12),
        if (_writing) ...[
          Text('Votre réponse', style: sText(14, w: FontWeight.w500)),
          const SizedBox(height: 6),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            maxLength: 1000,
            onChanged: (_) {
              if (_error.isNotEmpty) setState(() => _error = '');
            },
            style: sText(16, h: 1.5),
            decoration: InputDecoration(
              counterText: '',
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.all(14),
              hintText: tr('Ex. : ce modèle est plus cher car il est rechargeable et garanti 1 an.'),
              hintMaxLines: 3,
              hintStyle: sText(15, c: sFaint),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _error.isEmpty ? const Color(0xFFD6D3CB) : sRed)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: sOrange, width: 1.5)),
            ),
          ),
          if (_error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_error, style: sText(14, c: sRed))),
          const SizedBox(height: 10),
          SButton('Envoyer ma réponse', icon: GsIcons.send, main: true, busy: _busy, onTap: _send),
          const SizedBox(height: 8),
          SButton('Annuler', onTap: () => setState(() => _writing = false)),
        ] else ...[
          SButton('Corriger le produit', icon: GsIcons.penLine, main: true, onTap: widget.onFix),
          const SizedBox(height: 8),
          SButton("Répondre à l'équipe", icon: GsIcons.send, onTap: () => setState(() => _writing = true)),
          const SizedBox(height: 8),
          SButton('WhatsApp', icon: GsIcons.messageCircle, onTap: () {
            final text = tr('Bonjour, à propos de mon produit « ${r['name'] ?? ''} » sur GROSHOP.');
            final phone = '${r['support_whatsapp'] ?? ''}'.isEmpty ? '21693616162' : '${r['support_whatsapp']}';
            _open('https://wa.me/$phone?text=${Uri.encodeComponent(text)}');
          }),
        ],
      ]),
    );
  }
}

/// Formulaire produit : la note monte en direct ; un appui ouvre les conseils.
class FormScoreCard extends StatefulWidget {
  final List<String> issues;
  final List<Tip> advice;
  final ValueChanged<String> onGo;
  const FormScoreCard({super.key, required this.issues, required this.onGo, this.advice = const []});
  @override
  State<FormScoreCard> createState() => _FormScoreCardState();
}

class _FormScoreCardState extends State<FormScoreCard> {
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    final score = scoreOf(widget.issues);
    final tips = [for (final k in widget.issues) ?issueTip(k), ...widget.advice];
    final n = tips.length;
    final sub = tr(n == 0 ? 'Rien à corriger.' : n == 1 ? '1 conseil' : '$n conseils');
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: sBox(r: 18),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        InkWell(
          onTap: n == 0 ? null : () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              ScoreRing(score, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(scoreLevel(score), style: sText(15.5, w: FontWeight.w600, h: 1.3)),
                  Text.raw('${tr('$score sur 100')} · $sub', style: sText(13.5, c: sMute, h: 1.45)),
                ]),
              ),
              if (n > 0) Icon(_open ? GsIcons.chevronUp : GsIcons.chevronDown, size: 20, color: sMute),
            ]),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
            child: Column(children: [for (final t in tips) TipRow(t, onTap: () => widget.onGo(t.field ?? ''))]),
          ),
      ]),
    );
  }
}
