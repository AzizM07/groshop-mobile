// Dossier de vérification du fournisseur — même contenu et mêmes appels que le site
// (src/pages/SupplierVerificationPage.jsx) :
//   GET/POST /auth/supplier/verification/ ; documents : POST /auth/upload-document/
//   « Enregistrer et finir plus tard » garde un brouillon ; « Envoyer pour vérification »
//   prévient l'équipe GROSHOP.
import 'package:groshop/core/gs_icons.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../widgets/page_kit.dart' show PageAppBar;
import '../../data/api/supplier_api.dart';

const _bg = Colors.white;
const _ink = Color(0xFF16161D);
const _mute = Color(0xFF6B7280);
const _faint = Color(0xFF9CA3AF);
const _line = Color(0xFFE5E7EB);
const _orange = Color(0xFFFF8A00);
const _orangeSoft = Color(0xFFFFF3EC);
const _green = Color(0xFF16A34A);
const _greenSoft = Color(0xFFECFDF3);
const _red = Color(0xFFDC2626);
const _redSoft = Color(0xFFFEF2F2);
const _blue = Color(0xFF2563EB);
const _blueSoft = Color(0xFFEFF6FF);

const _maxFileMb = 5;
final _mfRe = RegExp(r'^\d{7}[A-Z](/[A-Z]/[A-Z]/\d{3})?$');

const _governorates = [
  'Tunis', 'Ariana', 'Ben Arous', 'Manouba', 'Nabeul', 'Zaghouan', 'Bizerte',
  'Béja', 'Jendouba', 'Le Kef', 'Siliana', 'Sousse', 'Monastir', 'Mahdia',
  'Sfax', 'Kairouan', 'Kasserine', 'Sidi Bouzid', 'Gabès', 'Médenine',
  'Tataouine', 'Gafsa', 'Tozeur', 'Kébili',
];

// Champ API → clé du formulaire
const _fieldKeys = {
  'legal_name': 'legalName', 'tax_number': 'mf', 'wilaya': 'wilaya', 'address': 'address',
  'doc_rne': 'docRne', 'doc_cin': 'docCin', 'doc_logo': 'docLogo',
};

class _Doc {
  final String url;
  final String name;
  final bool uploading;
  const _Doc({this.url = '', this.name = '', this.uploading = false});
}

class SupplierVerificationScreen extends ConsumerStatefulWidget {
  const SupplierVerificationScreen({super.key});

  @override
  ConsumerState<SupplierVerificationScreen> createState() => _SupplierVerificationScreenState();
}

class _SupplierVerificationScreenState extends ConsumerState<SupplierVerificationScreen> {
  bool _loading = true;
  // Déjà dans le dossier : on ne les redemande pas.
  bool _hadMf = false, _hadRne = false;
  Map<String, dynamic>? _state;
  String? _busy; // 'save' | 'submit'
  Map<String, String> _errors = {};
  String _notice = '';

  final _legal = TextEditingController();
  final _mf = TextEditingController();
  final _city = TextEditingController();
  final _address = TextEditingController();
  String? _wilaya;
  _Doc _rne = const _Doc();
  _Doc _cin = const _Doc();
  _Doc _logo = const _Doc();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _legal.dispose();
    _mf.dispose();
    _city.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await ref.read(supplierApiProvider).verification();
      if (mounted) _fill(d);
    } catch (e) {
      if (mounted) setState(() => _errors = {'form': e.toString()});
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _str(dynamic v) => v == null ? '' : '$v';

  void _fill(Map<String, dynamic> d) {
    setState(() {
      _state = d;
      _legal.text = _str(d['legal_name']);
      _mf.text = _str(d['tax_number']);
      _hadMf = _mf.text.isNotEmpty;
      _hadRne = _str(d['doc_rne']).isNotEmpty;
      final w = _str(d['wilaya']);
      _wilaya = _governorates.contains(w) ? w : null;
      _city.text = _str(d['city']);
      _address.text = _str(d['address']);
      _rne = _str(d['doc_rne']).isEmpty ? const _Doc() : _Doc(url: _str(d['doc_rne']), name: tr('Extrait RNE envoyé'));
      _cin = _str(d['doc_cin']).isEmpty ? const _Doc() : _Doc(url: _str(d['doc_cin']), name: tr('CIN envoyée'));
      _logo = _str(d['doc_logo']).isEmpty ? const _Doc() : _Doc(url: _str(d['doc_logo']), name: tr('Logo envoyé'));
    });
  }

  void _clearErr(String key) {
    if (_errors.isEmpty && _notice.isEmpty) return;
    setState(() {
      _notice = '';
      _errors = Map.of(_errors)
        ..remove(key)
        ..remove('form');
    });
  }

  Future<void> _pick(String key, {bool imageOnly = false}) async {
    _clearErr(key);
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: imageOnly ? const ['jpg', 'jpeg', 'png'] : const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (file == null || !mounted) return;
    final name = file.name;
    if (!RegExp(r'\.(pdf|jpe?g|png)$', caseSensitive: false).hasMatch(name)) {
      setState(() => _errors = {..._errors, key: '« $name » : ${tr('format non accepté. Choisissez un PDF, JPG ou PNG.')}'});
      return;
    }
    void setDoc(_Doc d) => setState(() {
          if (key == 'docRne') _rne = d;
          if (key == 'docCin') _cin = d;
          if (key == 'docLogo') _logo = d;
        });
    setDoc(_Doc(name: name, uploading: true));
    try {
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxFileMb * 1024 * 1024) {
        throw SupplierApiError('« $name » ${tr('dépasse')} $_maxFileMb Mo.');
      }
      final url = await ref.read(supplierApiProvider).uploadDocument(bytes, name);
      if (mounted) setDoc(_Doc(url: url, name: name));
    } catch (e) {
      if (!mounted) return;
      setDoc(const _Doc());
      setState(() => _errors = {..._errors, key: e is SupplierApiError ? e.message : tr("Échec de l'envoi du fichier.")});
    }
  }

  Future<void> _save(bool submit) async {
    if (_busy != null) return;
    FocusScope.of(context).unfocus();
    if (_rne.uploading || _cin.uploading || _logo.uploading) {
      setState(() => _errors = {'form': tr("Attendez la fin de l'envoi des fichiers.")});
      return;
    }
    final mf = _mf.text.toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (mf.isNotEmpty && !_mfRe.hasMatch(mf)) {
      setState(() => _errors = {'mf': tr('Format invalide. Exemple : 1234567A/B/M/000 ou 1234567A.')});
      return;
    }
    setState(() {
      _busy = submit ? 'submit' : 'save';
      _errors = {};
      _notice = '';
    });
    try {
      final d = await ref.read(supplierApiProvider).saveVerification({
        'legal_name': _legal.text.trim(),
        'tax_number': mf,
        'wilaya': _wilaya ?? '',
        'city': _city.text.trim(),
        'address': _address.text.trim(),
        'doc_rne': _rne.url,
        'doc_cin': _cin.url,
        'doc_logo': _logo.url,
        'submit': submit,
      });
      if (!mounted) return;
      _fill(d);
      setState(() => _notice = _str(_state?['status']) == 'approved'
          ? tr('Ajouté à votre dossier. Merci !')
          : submit
          ? tr('Dossier envoyé. Nous le vérifions généralement sous 24 h, vous recevrez un e-mail.')
          : tr('Enregistré. Vous pouvez terminer plus tard.'));
    } on SupplierFieldErrors catch (e) {
      final next = <String, String>{};
      e.fields.forEach((k, v) {
        final key = _fieldKeys[k];
        if (key != null) next[key] = v;
      });
      if (next.isEmpty) next['form'] = e.message;
      if (mounted) setState(() => _errors = next);
    } catch (e) {
      if (mounted) setState(() => _errors = {'form': e is SupplierApiError ? e.message : tr('Une erreur est survenue. Réessayez.')});
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  // ─────────────────────────── UI ───────────────────────────

  InputDecoration _deco(String hint, IconData icon, String? error) => InputDecoration(
        hintText: tr(hint),
        hintStyle: AppTheme.body(size: 14, color: _faint),
        prefixIcon: Icon(icon, size: 19, color: _faint),
        errorText: error,
        errorMaxLines: 3,
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
        focusedBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _orange)),
      );

  Widget _label(String text, {bool required = false, String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 12),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: tr(text), style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _ink)),
          if (required) TextSpan(text: ' *', style: AppTheme.body(size: 13, weight: FontWeight.w600, color: _red)),
          if (hint != null) TextSpan(text: ' · ${tr(hint)}', style: AppTheme.body(size: 12, color: _faint)),
        ])),
      );

  Widget _card({required String title, required IconData icon, String? sub, required List<Widget> children}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 19, color: _orange),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: AppTheme.body(size: 15.5, weight: FontWeight.w700, color: _ink))),
            ]),
            if (sub != null) ...[
              const SizedBox(height: 4),
              Text(sub, style: AppTheme.body(size: 12, color: _faint)),
            ],
            ...children,
          ],
        ),
      );

  Widget _docTile(String label, IconData icon, _Doc doc, String key,
      {bool required = false, bool optional = false, bool imageOnly = false}) {
    final err = _errors[key];
    final done = doc.url.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: doc.uploading || _busy != null ? null : () => _pick(key, imageOnly: imageOnly),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: done ? _greenSoft : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: err != null ? _red : (done ? _green.withOpacity(0.4) : _line)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: done ? Colors.white : _orangeSoft, borderRadius: BorderRadius.circular(10)),
                    child: Icon(done ? Icons.check_circle_rounded : icon, size: 20, color: done ? _green : _orange),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(TextSpan(children: [
                          TextSpan(text: tr(label), style: AppTheme.body(size: 13.5, weight: FontWeight.w600, color: _ink)),
                          if (required) TextSpan(text: ' *', style: AppTheme.body(size: 13.5, color: _red)),
                          if (optional) TextSpan(text: ' · ${tr('facultatif')}', style: AppTheme.body(size: 12, color: _faint)),
                        ])),
                        const SizedBox(height: 2),
                        Text.raw(
                          doc.uploading
                              ? tr('Envoi…')
                              : (doc.name.isNotEmpty ? doc.name : tr('Choisir un fichier (PDF, JPG, PNG)')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 12, color: done ? _green : _mute),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (doc.uploading)
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: _orange))
                  else
                    Text(done ? 'Remplacer' : 'Choisir',
                        style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: _orange)),
                ],
              ),
            ),
          ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 4),
              child: Text.raw(err, style: AppTheme.body(size: 12, color: _red)),
            ),
        ],
      ),
    );
  }

  Widget _banner() {
    final d = _state;
    if (d == null) return const SizedBox.shrink();
    final s = _str(d['status']);
    Color bg, fg;
    IconData icon;
    String title, text;
    if (d['docs_later'] == true) {
      bg = _greenSoft;
      fg = _green;
      icon = GsIcons.store;
      title = tr('Envoyez votre CIN');
      text = tr('Votre boutique est ouverte. Il manque votre CIN et quelques infos.');
    } else if (s == 'approved') {
      bg = _greenSoft;
      fg = _green;
      icon = Icons.verified_rounded;
      title = tr('Boutique vérifiée');
      text = tr('Votre boutique et vos produits approuvés sont visibles par les acheteurs.');
    } else if (s == 'rejected') {
      bg = _redSoft;
      fg = _red;
      icon = GsIcons.circleAlert;
      title = tr('Dossier à corriger');
      final reason = _str(d['rejection_reason']);
      text = reason.isNotEmpty ? '${tr('Motif :')} $reason' : tr('Corrigez votre dossier puis renvoyez-le.');
    } else if (d['submitted'] == true) {
      bg = _blueSoft;
      fg = _blue;
      icon = GsIcons.clock;
      title = tr('Dossier en cours de vérification');
      text = tr('Nous le vérifions généralement sous 24 h. Vous pouvez encore corriger une information.');
    } else {
      bg = _orangeSoft;
      fg = _orange;
      icon = GsIcons.store;
      title = tr("Votre boutique n'est pas encore en ligne");
      text = tr('Complétez ces informations et envoyez vos documents pour la mettre en ligne.');
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 21, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.raw(title, style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: fg)),
                const SizedBox(height: 3),
                Text.raw(text, style: AppTheme.body(size: 13, color: _mute)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(String text, {required bool ok}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(color: ok ? _greenSoft : _redSoft, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(ok ? Icons.check_circle_rounded : GsIcons.circleAlert, size: 18, color: ok ? _green : _red),
          const SizedBox(width: 8),
          Expanded(child: Text.raw(text, style: AppTheme.body(size: 13.5, color: ok ? _green : _red))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final status = _str(_state?['status']);
    final later = _state?['docs_later'] == true; // boutique ouverte sur invitation : la CIN reste à envoyer
    final approved = status == 'approved' && !later;

    return Scaffold(
      backgroundColor: _bg,
      appBar: const PageAppBar('Vérification'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32) + EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
                children: [
                  Text('Vérification de votre boutique',
                      style: AppTheme.body(size: 22, weight: FontWeight.w800, color: _ink)),
                  const SizedBox(height: 4),
                  Text(
                    'Ces informations restent privées. Elles servent à vérifier votre entreprise et à établir vos factures.',
                    style: AppTheme.body(size: 13.5, color: _mute),
                  ),
                  const SizedBox(height: 16),
                  _banner(),
                  if (_notice.isNotEmpty) _message(_notice, ok: true),
                  if (_errors['form'] != null) _message(_errors['form']!, ok: false),
                  if (approved) ...[
                    _card(
                      title: 'Votre entreprise',
                      icon: GsIcons.building2,
                      children: [
                        const SizedBox(height: 10),
                        Text.raw('${tr("Nom officiel de l'entreprise :")} ${_legal.text.isEmpty ? '—' : _legal.text}',
                            style: AppTheme.body(size: 14, color: _ink)),
                        const SizedBox(height: 4),
                        Text.raw('${tr('Matricule fiscal :')} ${_mf.text.isEmpty ? '—' : _mf.text}',
                            style: AppTheme.body(size: 14, color: _ink)),
                        const SizedBox(height: 10),
                        Text('Pour modifier ces informations, contactez le support GROSHOP.',
                            style: AppTheme.body(size: 13, color: _mute)),
                      ],
                    ),
                    if (!_hadMf || !_hadRne)
                      _card(
                        title: 'Ajoutez-les pour obtenir le badge Vérifié',
                        icon: GsIcons.shieldCheck,
                        sub: 'Pas obligatoire : votre boutique reste en ligne sans.',
                        children: [
                          if (!_hadMf) ...[
                            _label('Matricule fiscal', hint: 'facultatif'),
                            TextField(
                              controller: _mf,
                              textCapitalization: TextCapitalization.characters,
                              autocorrect: false,
                              onChanged: (_) {
                                _clearErr('mf');
                                setState(() {});
                              },
                              decoration: _deco('1234567A/B/M/000', GsIcons.hash, _errors['mf']),
                            ),
                          ],
                          if (!_hadRne) _docTile('Extrait RNE', GsIcons.fileText, _rne, 'docRne', optional: true),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: _busy != null || ((_hadMf || _mf.text.trim().isEmpty) && (_hadRne || _rne.url.isEmpty))
                                ? null
                                : () => _save(false),
                            style: FilledButton.styleFrom(
                                backgroundColor: _orange,
                                disabledBackgroundColor: const Color(0xFFFFD9AC),
                                minimumSize: const Size.fromHeight(46),
                                shape: const StadiumBorder()),
                            child: Text(_busy != null ? 'Enregistrement…' : 'Ajouter à mon dossier',
                                style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: Colors.white)),
                          ),
                        ],
                      ),
                  ] else ...[
                    _card(
                      title: 'Votre entreprise',
                      icon: GsIcons.building2,
                      children: [
                        _label("Nom officiel de l'entreprise", required: true),
                        TextField(
                          controller: _legal,
                          maxLength: 200,
                          onChanged: (_) => _clearErr('legalName'),
                          decoration: _deco('Ex : STE Ben Ali', GsIcons.building2, _errors['legalName'])
                              .copyWith(counterText: ''),
                        ),
                        const SizedBox(height: 4),
                        Text('Le nom écrit sur votre patente. Pas de société ? Mettez votre nom et prénom.',
                            style: AppTheme.body(size: 12, color: _faint)),
                        _label('Matricule fiscal', hint: 'facultatif'),
                        TextField(
                          controller: _mf,
                          textCapitalization: TextCapitalization.characters,
                          autocorrect: false,
                          onChanged: (_) => _clearErr('mf'),
                          decoration: _deco('1234567A/B/M/000', GsIcons.hash, _errors['mf']),
                        ),
                        const SizedBox(height: 4),
                        Text("Le matricule figure sur votre carte d'identification fiscale (patente).",
                            style: AppTheme.body(size: 12, color: _faint)),
                        _label('Gouvernorat', required: true),
                        DropdownButtonFormField<String>(
                          value: _wilaya,
                          isExpanded: true,
                          items: [
                            for (final g in _governorates)
                              DropdownMenuItem(value: g, child: Text.raw(g, overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) {
                            setState(() => _wilaya = v);
                            _clearErr('wilaya');
                          },
                          decoration: _deco('Choisir…', GsIcons.mapPin, _errors['wilaya']),
                        ),
                        _label('Ville', hint: 'facultatif'),
                        TextField(
                          controller: _city,
                          decoration: _deco('La Marsa', GsIcons.mapPin, null),
                        ),
                        _label('Adresse complète', required: true),
                        TextField(
                          controller: _address,
                          onChanged: (_) => _clearErr('address'),
                          keyboardType: TextInputType.streetAddress,
                          decoration: _deco('Rue, ville, code postal', GsIcons.house, _errors['address']),
                        ),
                      ],
                    ),
                    _card(
                      title: 'Documents',
                      icon: GsIcons.fileText,
                      sub: '${tr('PDF, JPG ou PNG')} · $_maxFileMb Mo max. ${tr('Une photo nette prise avec le téléphone suffit.')}',
                      children: [
                        _docTile('Extrait RNE', GsIcons.fileText, _rne, 'docRne', optional: true),
                        _docTile('Copie CIN du gérant', GsIcons.idCard, _cin, 'docCin', required: true),
                        _docTile("Logo de l'entreprise", GsIcons.image, _logo, 'docLogo',
                            optional: true, imageOnly: true),
                        const SizedBox(height: 12),
                        Row(children: [
                          const Icon(GsIcons.shield, size: 15, color: _faint),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text('Vos documents ne sont jamais affichés sur le site.',
                                style: AppTheme.body(size: 12, color: _faint)),
                          ),
                        ]),
                      ],
                    ),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _busy != null ? null : () => _save(true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _orange,
                          disabledBackgroundColor: const Color(0xFFFFD9AC),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          _busy == 'submit'
                              ? 'Envoi…'
                              : (status == 'rejected' ? 'Renvoyer mon dossier' : later ? 'Envoyer' : 'Envoyer pour vérification'),
                          style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: _busy != null ? null : () => _save(false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _ink,
                          side: const BorderSide(color: _line),
                          shape: const StadiumBorder(),
                          backgroundColor: Colors.white,
                        ),
                        child: Text(
                          _busy == 'save' ? 'Enregistrement…' : 'Enregistrer et finir plus tard',
                          style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: _ink),
                        ),
                      ),
                    ),
                    if (_errors.keys.any((k) => k != 'form'))
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text('Complétez les champs indiqués en rouge.',
                            textAlign: TextAlign.center, style: AppTheme.body(size: 12.5, color: _red)),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}
