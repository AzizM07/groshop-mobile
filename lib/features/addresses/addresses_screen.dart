// lib/features/addresses/addresses_screen.dart — GROSHOP mobile
// Carnet d'adresses de livraison (même API que le web : /auth/addresses/).
//  • liste, adresse par défaut en un tap, modifier, supprimer (avec confirmation)
//  • formulaire : nom, téléphone, gouvernorat, ville, code postal, adresse, complément
import 'package:groshop/core/gs_icons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/tn_phone.dart';
import '../../data/api/api_client.dart';
import '../../widgets/page_kit.dart';
import '../settings/profile_pages.dart' show prettyPhone;
import '../../widgets/saved_list_kit.dart';
import '../../widgets/neutral_refresh.dart';
import 'package:groshop/core/i18n/i18n.dart';

const _gouvernorats = <String>[
  'Ariana', 'Béja', 'Ben Arous', 'Bizerte', 'Gabès', 'Gafsa', 'Jendouba', 'Kairouan', 'Kasserine',
  'Kébili', 'Le Kef', 'Mahdia', 'La Manouba', 'Médenine', 'Monastir', 'Nabeul', 'Sfax',
  'Sidi Bouzid', 'Siliana', 'Sousse', 'Tataouine', 'Tozeur', 'Tunis', 'Zaghouan',
];

class _Addr {
  final String id, fullName, phone, region, city, postalCode, street, additional;
  final bool isDefault;
  const _Addr({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.region,
    required this.city,
    required this.postalCode,
    required this.street,
    required this.additional,
    required this.isDefault,
  });

  factory _Addr.fromJson(Map j) {
    String s(Object? v) => v?.toString() ?? '';
    return _Addr(
      id: s(j['id']),
      fullName: s(j['full_name']),
      phone: s(j['phone']),
      region: s(j['region']),
      city: s(j['city']),
      postalCode: s(j['postal_code']),
      street: s(j['street']),
      additional: s(j['additional']),
      isDefault: j['is_default'] == true,
    );
  }
}

class AddressesScreen extends ConsumerStatefulWidget {
  const AddressesScreen({super.key});
  @override
  ConsumerState<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends ConsumerState<AddressesScreen> {
  List<_Addr> _items = [];
  bool _loading = true;
  String? _error;

  Dio get _dio => ref.read(dioProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await _dio.get('/auth/addresses/');
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final data = r.data;
      final list = data is List ? data : (data is Map ? (data['results'] ?? const []) : const []);
      _items = (list as List).whereType<Map>().map(_Addr.fromJson).toList();
    } catch (_) {
      _error = 'Impossible de charger vos adresses.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _makeDefault(_Addr a) async {
    try {
      final r = await _dio.post('/auth/addresses/${a.id}/default/');
      if (r.statusCode != null && r.statusCode! >= 400) throw Exception();
      await _load();
    } catch (_) {
      _toast('Échec. Réessayez.');
    }
  }

  Future<void> _delete(_Addr a) async {
    final ok = await askSheet(context,
        title: 'Supprimer cette adresse ?', text: '${a.street}, ${a.city}', confirm: 'Supprimer');
    if (ok != true) return;
    try {
      final r = await _dio.delete('/auth/addresses/${a.id}/');
      if (r.statusCode != null && r.statusCode! >= 400) throw Exception();
      await _load();
    } catch (_) {
      _toast('Suppression impossible. Réessayez.');
    }
  }

  Future<void> _edit([_Addr? a]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _AddressForm(initial: a, dio: _dio),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SavedColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          PageBar('Mes adresses', count: _items.length),
          Expanded(child: _body()),
          if (!_loading && _error == null)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: FilledButton.icon(
                onPressed: () => _edit(),
                style: FilledButton.styleFrom(
                    backgroundColor: kOrange,
                    minimumSize: const Size.fromHeight(47),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                icon: const Icon(GsIcons.plus, size: 18, color: Colors.white),
                label: Text('Ajouter une nouvelle adresse',
                    style: AppTheme.body(size: 15, weight: FontWeight.w500, color: Colors.white)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: kOrange));
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!),
          const SizedBox(height: 12),
          PillButton('Réessayer', onTap: _load),
        ]),
      );
    }
    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(GsIcons.mapPin, size: 38, color: kFaint),
            const SizedBox(height: 10),
            Text('Aucune adresse enregistrée.\nAjoutez-en une pour commander plus vite.',
                textAlign: TextAlign.center, style: AppTheme.body(size: 14, color: kMute)),
          ]),
        ),
      );
    }
    return NeutralRefresh(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 16),
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _card(_items[i]),
      ),
    );
  }

  Widget _card(_Addr a) {
    final line = ['${a.street}${a.additional.isNotEmpty ? ', ${a.additional}' : ''}', '${a.city} ${a.postalCode}'.trim(), a.region]
        .where((s) => s.isNotEmpty)
        .join(', ');
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: a.isDefault ? kOrange : kLine),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(GsIcons.mapPin, size: 16, color: kOrange),
          const SizedBox(width: 7),
          Expanded(
            child: Text.raw(a.region.isEmpty ? a.city : a.region, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 15, weight: FontWeight.w600, color: kInk)),
          ),
          if (a.isDefault)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFFFF1E8), borderRadius: BorderRadius.circular(99)),
              child: Text('Par défaut', style: AppTheme.body(size: 11.5, color: kOrange)),
            ),
        ]),
        const SizedBox(height: 7),
        Text.raw('${a.fullName} · ${prettyPhone(a.phone)}', style: AppTheme.body(size: 13.5, color: kInk)),
        const SizedBox(height: 3),
        Text.raw(line, style: AppTheme.body(size: 13.5, color: const Color(0xFF3D4853)).copyWith(height: 1.4)),
        const SizedBox(height: 10),
        const Divider(height: 1, color: kLine),
        Row(children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: a.isDefault ? null : () => _makeDefault(a),
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 2)),
                icon: Icon(a.isDefault ? GsIcons.circleCheck : GsIcons.circle, size: 15, color: a.isDefault ? kOrange : kFaint),
                label: Text(a.isDefault ? 'Par défaut' : 'Définir par défaut', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 13, color: a.isDefault ? kOrange : kMute)),
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () => _edit(a),
            icon: const Icon(GsIcons.pencil, size: 14, color: kInk),
            label: Text('Modifier', style: AppTheme.body(size: 13, color: kInk)),
          ),
          IconButton(
              tooltip: tr('Supprimer'),
              visualDensity: VisualDensity.compact,
              onPressed: () => _delete(a),
              icon: const Icon(GsIcons.trash2, size: 17, color: SavedColors.danger)),
        ]),
      ]),
    );
  }
}

class _AddressForm extends StatefulWidget {
  final _Addr? initial;
  final Dio dio;
  const _AddressForm({required this.initial, required this.dio});
  @override
  State<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<_AddressForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _phone, _city, _zip, _street, _extra;
  String? _region;
  bool _default = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = widget.initial;
    _name = TextEditingController(text: a?.fullName ?? '');
    _phone = TextEditingController(text: a?.phone ?? '');
    _city = TextEditingController(text: a?.city ?? '');
    _zip = TextEditingController(text: a?.postalCode ?? '');
    _street = TextEditingController(text: a?.street ?? '');
    _extra = TextEditingController(text: a?.additional ?? '');
    _region = _gouvernorats.contains(a?.region) ? a?.region : null;
    _default = a?.isDefault ?? false;
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _city, _zip, _street, _extra]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? tr('Champ obligatoire') : null;

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = {
      'full_name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'country': 'TN',
      'region': _region,
      'city': _city.text.trim(),
      'postal_code': _zip.text.trim(),
      'street': _street.text.trim(),
      'additional': _extra.text.trim(),
      'is_default': _default,
    };
    try {
      final a = widget.initial;
      final r = a == null
          ? await widget.dio.post('/auth/addresses/', data: body)
          : await widget.dio.patch('/auth/addresses/${a.id}/', data: body);
      final code = r.statusCode ?? 0;
      if (code >= 200 && code < 300) {
        if (mounted) Navigator.pop(context, true);
        return;
      }
      final d = r.data;
      String msg = 'Enregistrement impossible. Vérifiez les champs.';
      if (d is Map && d.isNotEmpty) {
        final first = d.values.first;
        final t = first is List && first.isNotEmpty ? first.first : first;
        msg = '${d.keys.first}: $t';
      }
      if (mounted) setState(() => _error = msg);
    } catch (_) {
      if (mounted) setState(() => _error = 'Pas de connexion. Réessayez.');
    }
    if (mounted) setState(() => _saving = false);
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: trn(label),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      );

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.initial == null ? 'Nouvelle adresse' : 'Modifier l’adresse',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            TextFormField(controller: _name, decoration: _dec('Nom complet'), validator: _req, textCapitalization: TextCapitalization.words),
            const SizedBox(height: 10),
            TextFormField(
              controller: _phone,
              decoration: _dec('Téléphone'),
              keyboardType: TextInputType.phone,
              // Même règle que le serveur : 8 chiffres tunisiens, avec ou sans +216
              validator: (v) => isValidTnPhone(v) ? null : tr('Numéro invalide : 8 chiffres (ex. 22 123 456)'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _region,
              isExpanded: true,
              decoration: _dec('Gouvernorat'),
              items: [for (final g in _gouvernorats) DropdownMenuItem(value: g, child: Text(g))],
              onChanged: (v) => setState(() => _region = v),
              validator: (v) => v == null ? tr('Choisissez un gouvernorat') : null,
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(flex: 3, child: TextFormField(controller: _city, decoration: _dec('Ville'), validator: _req)),
              const SizedBox(width: 10),
              Expanded(
                  flex: 2,
                  child: TextFormField(
                      controller: _zip, decoration: _dec('Code postal'), keyboardType: TextInputType.number, validator: _req)),
            ]),
            const SizedBox(height: 10),
            TextFormField(controller: _street, decoration: _dec('Adresse (rue, n°)'), validator: _req),
            const SizedBox(height: 10),
            TextFormField(controller: _extra, decoration: _dec('Complément (facultatif)')),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Adresse par défaut'),
              value: _default,
              onChanged: (v) => setState(() => _default = v),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: SavedColors.danger)),
              ),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                  backgroundColor: SavedColors.orange, padding: const EdgeInsets.symmetric(vertical: 14)),
              child: _saving
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Enregistrer'),
            ),
          ]),
        ),
      ),
    );
  }
}
