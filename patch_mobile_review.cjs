// Patch minimal app Flutter : bandeau « motif du refus » dans le formulaire produit (mode édition).
// Usage (depuis C:\Users\moham\groshop_mobile) : node patch_mobile_review.cjs
const fs = require('fs')
const CR = {}
const R = (f) => { const t = fs.readFileSync(f, 'utf8'); CR[f] = t.includes('\r\n'); return t.replace(/\r\n/g, '\n') }
const W = (f, s) => fs.writeFileSync(f, CR[f] ? s.replace(/\n/g, '\r\n') : s, 'utf8')
function once(s, find, repl, label) {
  const n = s.split(find).length - 1
  if (n !== 1) throw new Error(`[${label}] motif trouvé ${n} fois (attendu 1)`)
  return s.replace(find, () => repl)
}
function patch(file, marker, fn) {
  let s = R(file)
  if (s.includes(marker)) { console.log(`= déjà fait : ${file}`); return }
  W(file, fn(s)); console.log(`+ ${file}`)
}
const hasLauncher = fs.existsSync('pubspec.yaml') && /url_launcher\s*:/.test(fs.readFileSync('pubspec.yaml', 'utf8'))
console.log(hasLauncher ? 'url_launcher présent : le document s\'ouvre au toucher' : 'url_launcher absent : le lien du document est copié au toucher')

patch('lib/data/api/product_form_api.dart', 'review(String id)', (s) => once(s,
  "  // POST /products/create/\n",
  "  // GET /products/mine/{id}/review/  (motif de refus + document de l'équipe)\n" +
  "  Future<Map<String, dynamic>> review(String id) async {\n" +
  "    final d = _decode((await _dio.get('/products/mine/$id/review/')).data);\n" +
  "    return (d is Map) ? d.cast<String, dynamic>() : <String, dynamic>{};\n  }\n\n" +
  "  // POST /products/create/\n", 'api'))

patch('lib/features/supplier/supplier_product_form_screen.dart', '_loadReview', (s) => {
  s = once(s, "import 'package:dio/dio.dart';\n",
    "import 'package:dio/dio.dart';\n" + (hasLauncher ? "import 'package:url_launcher/url_launcher.dart';\n" : "import 'package:flutter/services.dart' show Clipboard, ClipboardData;\n"), 'imp')
  s = once(s, "  @override\n  void initState() {\n    super.initState();\n    if (_isEdit) _loadProduct();\n",
`  Map<String, dynamic>? _review;   // retour de l'équipe GROSHOP (refus / brouillon)

  Future<void> _loadReview() async {
    try {
      final r = await ref.read(productFormApiProvider).review(widget.productId!);
      if (mounted) setState(() => _review = r);
    } catch (_) {}
  }

  Widget _rejectionBanner() {
    final r = _review;
    if (r == null) return const SizedBox.shrink();
    final status = '\${r['status'] ?? ''}';
    final reason = '\${r['reason'] ?? ''}'.trim();
    final docUrl = '\${r['document_url'] ?? ''}';
    final docName = '\${r['document_name'] ?? ''}';
    if (status == 'approved' || (status != 'rejected' && reason.isEmpty)) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(status == 'rejected' ? "Produit refusé par l'équipe GROSHOP" : "Message de l'équipe GROSHOP",
              style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: const Color(0xFF7F1D1D))),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(reason, style: AppTheme.body(size: 13.5, color: const Color(0xFF7F1D1D))),
          ],
          if (docUrl.isNotEmpty) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () async {
${hasLauncher
  ? "                final u = Uri.tryParse(docUrl);\n                if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);"
  : "                await Clipboard.setData(ClipboardData(text: docUrl));\n                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lien du document copié')));"}
              },
              child: Row(children: [
                const Icon(Icons.attach_file_rounded, size: 16, color: Color(0xFFB91C1C)),
                const SizedBox(width: 4),
                Flexible(child: Text(docName.isNotEmpty ? docName : 'Document joint',
                    style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: const Color(0xFFB91C1C)))),
              ]),
            ),
          ],
          const SizedBox(height: 8),
          Text("Corrigez le produit puis touchez « Soumettre » pour le renvoyer en validation.",
              style: AppTheme.body(size: 12.5, color: const Color(0xFF7F1D1D))),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (_isEdit) _loadProduct();
    if (_isEdit) _loadReview();
`, 'init')
  s = once(s, "          if (_errors.isNotEmpty) _errorBanner(),\n          _mediaSection(),\n",
    "          if (_isEdit) _rejectionBanner(),\n          if (_errors.isNotEmpty) _errorBanner(),\n          _mediaSection(),\n", 'list')
  return s
})
console.log('\nOK app. Lance : flutter analyze lib/features/supplier/supplier_product_form_screen.dart')
