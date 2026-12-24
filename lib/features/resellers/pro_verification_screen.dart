// lib/features/resellers/pro_verification_screen.dart — GROSHOP
// PRO_VERIFY_APP_V1 : « Vérifiez votre compte pro », comme le site
// (pages/MaBoutiquePage.jsx, PROFORM_V32). Un compte vérifié voit les prix
// réservés aux revendeurs. Données : GET / PATCH /auth/business/.
// Écrans : formulaire · « Demande envoyée » · « Compte pro vérifié ».
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';

import '../../core/resellers.dart';
import '../../core/theme.dart';
import '../../data/api/business_api.dart';

const _orange = Color(0xFFFF7A2B);
const _ink = Color(0xFF0F1419);
const _sub = Color(0xFF5B6470);
const _border = Color(0xFFC9CED6);
const _red = Color(0xFFDC2626);
const _green = Color(0xFF22C55E);
const _soft = Color(0xFFFFF1E8);
const _maxFile = 10 * 1024 * 1024;

class ProVerificationScreen extends ConsumerStatefulWidget {
  const ProVerificationScreen({super.key});
  @override
  ConsumerState<ProVerificationScreen> createState() => _ProVerificationScreenState();
}

class _ProVerificationScreenState extends ConsumerState<ProVerificationScreen> {
  Map<String, dynamic>? _profile; // null = chargement
  final _name = TextEditingController();
  final _rne = TextEditingController();
  final _patente = TextEditingController();
  String? _fileName;
  List<int>? _fileBytes;
  Map<String, String> _errors = {};
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _rne.dispose();
    _patente.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    Map<String, dynamic> d;
    try {
      d = await ref.read(businessApiProvider).get();
    } catch (_) {
      d = {'business_status': 'none'};
    }
    if (!mounted) return;
    setState(() {
      _profile = d;
      _name.text = '${d['business_name'] ?? ''}';
      _rne.text = '${d['business_rne'] ?? ''}';
      _patente.text = '${d['business_patente'] ?? ''}';
    });
  }

  String get _status {
    final s = '${_profile?['business_status'] ?? ''}';
    return s.isEmpty ? 'none' : s;
  }

  bool get _hasOldDoc => '${_profile?['business_document_url'] ?? _profile?['business_document'] ?? ''}'.isNotEmpty;

  void _clear(String k) {
    if (_errors.containsKey(k) || _errors.containsKey('send')) {
      setState(() => _errors = {..._errors}..remove(k)..remove('send'));
    }
  }

  Future<void> _pick() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png']);
    if (f == null || !mounted) return;
    if (!RegExp(r'\.(pdf|jpe?g|png)$', caseSensitive: false).hasMatch(f.name)) {
      setState(() => _errors = {..._errors, 'file': tr('Choisissez un fichier PDF, JPG ou PNG.')});
      return;
    }
    final bytes = await f.readAsBytes();
    if (!mounted) return;
    if (bytes.length > _maxFile) {
      setState(() => _errors = {..._errors, 'file': tr('Ce fichier dépasse 10 Mo.')});
      return;
    }
    setState(() {
      _fileName = f.name;
      _fileBytes = bytes;
      _errors = {..._errors}..remove('file')..remove('send');
    });
  }

  Future<void> _submit() async {
    if (_sending) return;
    FocusScope.of(context).unfocus();
    final err = <String, String>{};
    if (_name.text.trim().isEmpty) err['name'] = tr("Écrivez le nom de l'entreprise.");
    if (_rne.text.trim().isEmpty) err['rne'] = tr('Écrivez le numéro RNE.');
    if (_fileBytes == null && !_hasOldDoc) err['file'] = tr('Ajoutez votre extrait RNE ou votre patente.');
    setState(() => _errors = err);
    if (err.isNotEmpty) return;
    setState(() => _sending = true);
    try {
      final d = await ref.read(businessApiProvider).submit(
            name: _name.text.trim(),
            rne: _rne.text.trim(),
            patente: _patente.text.trim(),
            bytes: _fileBytes,
            filename: _fileName,
          );
      if (!mounted) return;
      setState(() {
        _profile = {...d, 'business_status': '${d['business_status'] ?? ''}'.isEmpty ? 'pending' : d['business_status']};
        _fileBytes = null;
        _fileName = null;
      });
      ref.invalidate(proStatusProvider);
    } catch (e) {
      if (!mounted) return;
      final msg = e is DioException && (e.message ?? '').isNotEmpty && e.type == DioExceptionType.badResponse
          ? e.message!
          : tr("L'envoi a échoué. Réessayez.");
      setState(() => _errors = {'send': msg});
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_profile == null) {
      body = const Center(child: CircularProgressIndicator(strokeWidth: 2, color: _orange));
    } else if (_status == 'pending') {
      body = _result(
        icon: Icons.schedule_rounded,
        color: _orange,
        bg: _soft,
        title: 'Demande envoyée',
        cta: 'Voir les marques revendeurs',
        lines: const [
          'Nous vérifions vos documents. Vous recevrez un e-mail, en général sous 48 h ouvrées.',
          "Dès que c'est validé, les prix réservés s'affichent tout seuls.",
        ],
      );
    } else if (_status == 'verified') {
      body = _result(
        icon: Icons.check_rounded,
        color: _green,
        bg: const Color(0xFFE9FBF0),
        title: 'Compte pro vérifié',
        cta: 'Voir les prix revendeurs',
        strong: true,
        lines: const ['Vous voyez maintenant les prix réservés aux revendeurs et vous pouvez commander.'],
      );
    } else {
      body = _form();
    }
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: _ink,
          title: Text('Compte pro', style: AppTheme.body(size: 17, weight: FontWeight.w700, color: _ink)),
        ),
        body: SafeArea(top: false, child: body),
      ),
    );
  }

  Widget _form() => ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
        children: [
          Text('Vérifiez votre compte pro',
              style: AppTheme.body(size: 28, weight: FontWeight.w700, color: _ink).copyWith(height: 1.12, letterSpacing: -0.8)),
          const SizedBox(height: 9),
          Text('À remplir une seule fois. Vous verrez ensuite les prix réservés aux revendeurs.',
              style: AppTheme.body(size: 16, color: _sub).copyWith(height: 1.5)),
          if (_status == 'rejected') ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(14)),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${tr('Votre demande a été refusée.')} ', style: const TextStyle(fontWeight: FontWeight.w700)),
                  if ('${_profile?['business_rejection_reason'] ?? ''}'.isNotEmpty)
                    TextSpan(text: '${_profile!['business_rejection_reason']} '),
                  TextSpan(text: tr('Corrigez puis renvoyez votre demande.')),
                ]),
                style: AppTheme.body(size: 15.5, color: _ink).copyWith(height: 1.5),
              ),
            ),
          ],
          const SizedBox(height: 22),
          _field('Nom de l\'entreprise', _name, 'name', hint: 'Ex : Sfax Textile SARL', autofill: const [AutofillHints.organizationName]),
          const SizedBox(height: 22),
          _field('Numéro RNE', _rne, 'rne', hint: 'Ex : B123456789', help: 'Registre National des Entreprises', ltr: true),
          const SizedBox(height: 22),
          _field('Numéro de patente', _patente, 'patente', hint: 'Ex : 1234567/A/N/M/000', optional: true, ltr: true),
          const SizedBox(height: 22),
          Text('Extrait RNE ou patente', style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 7),
          _fileBox(),
          const SizedBox(height: 7),
          if (_errors['file'] != null)
            Text.raw(_errors['file']!, style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: _red))
          else
            Text('PDF, JPG ou PNG, 10 Mo maximum', style: AppTheme.body(size: 14, color: _sub)),
          const SizedBox(height: 22),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.lock_outline_rounded, size: 18, color: _orange)),
            const SizedBox(width: 10),
            Expanded(
              child: Text("Vos documents sont vus seulement par l'équipe GROSHOP, jamais par les fournisseurs.",
                  style: AppTheme.body(size: 14.5, color: _sub).copyWith(height: 1.45)),
            ),
          ]),
          if (_errors['send'] != null) ...[
            const SizedBox(height: 16),
            Text.raw(_errors['send']!, style: AppTheme.body(size: 15.5, weight: FontWeight.w600, color: _red)),
          ],
          const SizedBox(height: 22),
          _mainButton(_sending ? 'Envoi en cours…' : 'Envoyer ma demande', _sending ? null : _submit),
          const SizedBox(height: 14),
          Text('Réponse par e-mail, en général sous 48 h ouvrées.',
              textAlign: TextAlign.center, style: AppTheme.body(size: 14.5, color: _sub)),
        ],
      );

  Widget _field(String label, TextEditingController c, String key,
      {String? hint, String? help, bool optional = false, bool ltr = false, List<String>? autofill}) {
    final error = _errors[key];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(
        TextSpan(children: [
          TextSpan(text: tr(label)),
          if (optional)
            TextSpan(text: ' · ${tr('facultatif')}', style: const TextStyle(fontWeight: FontWeight.w400, color: _sub)),
        ]),
        style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink),
      ),
      const SizedBox(height: 7),
      TextField(
        controller: c,
        onChanged: (_) => _clear(key),
        maxLength: key == 'name' ? 200 : 50,
        autofillHints: autofill,
        textDirection: ltr ? TextDirection.ltr : null,
        textAlign: ltr && I18n.isRtl ? TextAlign.right : TextAlign.start,
        style: AppTheme.body(size: 17, color: _ink),
        decoration: InputDecoration(
          counterText: '',
          hintText: hint == null ? null : tr(hint),
          hintStyle: AppTheme.body(size: 17, color: const Color(0xFF7A828D)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          filled: true,
          fillColor: Colors.white,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: error != null ? _red : _border, width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: error != null ? _red : _orange, width: 1.5),
          ),
        ),
      ),
      if (error != null) ...[
        const SizedBox(height: 7),
        Text.raw(error, style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: _red)),
      ] else if (help != null) ...[
        const SizedBox(height: 7),
        Text(help, style: AppTheme.body(size: 14, color: _sub)),
      ],
    ]);
  }

  Widget _fileBox() {
    final has = _fileName != null || _hasOldDoc;
    final bad = _errors['file'] != null;
    if (!has) {
      return InkWell(
        onTap: _pick,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 84),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF9F5),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: bad ? _red : const Color(0xFFFFB38A), width: 1.5),
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.photo_camera_outlined, size: 24, color: _orange),
            const SizedBox(width: 12),
            Flexible(child: Text('Ajouter une photo ou un PDF', style: AppTheme.body(size: 17, weight: FontWeight.w700, color: _ink))),
          ]),
        ),
      );
    }
    final size = _fileBytes == null ? null : _sizeLabel(_fileBytes!.length);
    return Container(
      constraints: const BoxConstraints(minHeight: 84),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bad ? _red : _border, width: 1.5),
      ),
      child: Row(children: [
        Container(
          width: 46,
          height: 56,
          decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(9)),
          child: const Icon(Icons.description_outlined, size: 22, color: _orange),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            _fileName != null
                ? Text.raw(_fileName!, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink))
                : Text('Document déjà envoyé', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink)),
            if (size != null) Text.raw(size, style: AppTheme.body(size: 14, color: _sub)),
          ]),
        ),
        TextButton(
          onPressed: _pick,
          style: TextButton.styleFrom(foregroundColor: _ink, minimumSize: const Size(44, 44)),
          child: Text('Changer',
              style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink).copyWith(decoration: TextDecoration.underline)),
        ),
      ]),
    );
  }

  String _sizeLabel(int n) {
    final mb = n / 1024 / 1024;
    return mb >= 0.1
        ? '${mb.toStringAsFixed(1).replaceAll('.', ',')} ${tr('Mo')}'
        : '${(n / 1024).round().clamp(1, 1 << 30)} ${tr('Ko')}';
  }

  Widget _mainButton(String label, VoidCallback? onTap, {bool strong = true}) => SizedBox(
        height: 56,
        width: double.infinity,
        child: ElevatedButton(
          onPressed: onTap,
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: strong ? _orange : Colors.white,
            foregroundColor: strong ? Colors.white : _ink,
            disabledBackgroundColor: _orange.withValues(alpha: .65),
            disabledForegroundColor: Colors.white,
            shape: StadiumBorder(side: strong ? BorderSide.none : const BorderSide(color: _border, width: 1.5)),
          ),
          child: Text(label, style: AppTheme.body(size: 18, weight: FontWeight.w700, color: strong ? Colors.white : _ink)),
        ),
      );

  Widget _result({
    required IconData icon,
    required Color color,
    required Color bg,
    required String title,
    required String cta,
    required List<String> lines,
    bool strong = false,
  }) =>
      ListView(
        padding: const EdgeInsets.fromLTRB(22, 34, 22, 32),
        children: [
          Center(
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Icon(icon, size: 38, color: color),
            ),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center,
              style: AppTheme.body(size: 28, weight: FontWeight.w700, color: _ink).copyWith(letterSpacing: -0.8)),
          for (final l in lines) ...[
            const SizedBox(height: 12),
            Text(l, textAlign: TextAlign.center, style: AppTheme.body(size: 16.5, color: _sub).copyWith(height: 1.5)),
          ],
          const SizedBox(height: 26),
          _mainButton(cta, () => context.pushReplacement(resellerHome), strong: strong),
        ],
      );
}
