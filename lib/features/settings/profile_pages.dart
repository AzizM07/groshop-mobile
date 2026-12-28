import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../../data/api/account_api.dart';
import '../../data/api/api_client.dart';
import '../../data/models/user.dart';
import '../../state/auth_provider.dart';
import '../../widgets/page_kit.dart';
import 'settings_screen.dart' show showChangeEmailDialog, showChangePasswordDialog;

const _green = Color(0xFF0E9F6E);
const _red = Color(0xFFDC2626);

/// « sam***@gmail.com »
String maskEmail(String e) {
  final i = e.indexOf('@');
  return i < 1 ? e : '${e.substring(0, i < 3 ? i : 3)}***${e.substring(i)}';
}

/// « +216 22 123 456 »
String prettyPhone(String? raw) {
  final d = (raw ?? '').replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^(00)?216'), '');
  return d.length == 8 ? '+216 ${d.substring(0, 2)} ${d.substring(2, 5)} ${d.substring(5)}' : (raw ?? '');
}

/// Nombre d'adresses enregistrées (petite valeur dans Paramètres).
final addressCountProvider = FutureProvider.autoDispose<int?>((ref) async {
  final d = (await ref.read(dioProvider).get('/auth/addresses/')).data;
  final l = d is List ? d : (d is Map ? d['results'] : null);
  return l is List ? l.length : null;
});

class ProfileAvatar extends StatelessWidget {
  final User user;
  final double size;
  const ProfileAvatar({super.key, required this.user, this.size = 60});
  @override
  Widget build(BuildContext context) {
    final n = user.fullName.isNotEmpty ? user.fullName : user.email;
    final letter = Text.raw(n.isEmpty ? '?' : n.characters.first.toUpperCase(),
        textScaler: TextScaler.noScaling,
        style: AppTheme.body(size: size * .42, weight: FontWeight.w500, color: kOrange));
    return Container(
      width: size, height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(color: Color(0xFFFFF4EC), shape: BoxShape.circle),
      child: (user.avatarUrl ?? '').isEmpty
          ? letter
          : CachedNetworkImage(
              cacheManager: AppImageCache.instance, imageUrl: user.avatarUrl!, width: size, height: size, fit: BoxFit.cover,
              placeholder: (_, __) => letter, errorWidget: (_, __, ___) => letter),
    );
  }
}

/// « Identifiant de membre 28A42857 » + copie de l'identifiant complet.
class MemberIdLine extends StatefulWidget {
  final String id;
  const MemberIdLine({super.key, required this.id});
  static String short(String id) {
    final s = id.replaceAll('-', '').toUpperCase();
    return s.length > 8 ? s.substring(0, 8) : s;
  }

  @override
  State<MemberIdLine> createState() => _MemberIdLineState();
}

class _MemberIdLineState extends State<MemberIdLine> {
  bool _copied = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Clipboard.setData(ClipboardData(text: widget.id));
          setState(() => _copied = true);
          Future.delayed(const Duration(milliseconds: 1500), () {
            if (mounted) setState(() => _copied = false);
          });
        },
        child: Row(children: [
          Flexible(
            child: Text.raw(_copied ? tr('Copié') : 'ID ${MemberIdLine.short(widget.id)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: _copied ? _green : kFaint)),
          ),
          const SizedBox(width: 6),
          Icon(_copied ? GsIcons.check : GsIcons.copy, size: 13, color: _copied ? _green : kFaint),
        ]),
      );
}

// ─────────────────────────── Mon profil ───────────────────────────

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(authProvider).valueOrNull?.user;
    if (u == null) return const SizedBox.shrink();
    final hasPhone = (u.phone ?? '').isNotEmpty;
    return Scaffold(
      backgroundColor: kPage,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const PageBar('Mon profil'),
          Expanded(
            child: ListView(children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(children: [
                  ProfileAvatar(user: u, size: 76),
                  const SizedBox(height: 10),
                  Text.raw(u.fullName, textAlign: TextAlign.center, style: AppTheme.body(size: 17, weight: FontWeight.w600, color: kInk)),
                ]),
              ),
              const SizedBox(height: 8),
              Container(
                color: Colors.white,
                child: Column(children: [
                  _InfoRow(GsIcons.user, 'Nom complet', u.fullName, action: 'Modifier', onTap: () => _editName(context, ref, u.fullName)),
                  _InfoRow(GsIcons.hash, 'Identifiant de membre', MemberIdLine.short(u.id), action: 'Copier', onTap: () {
                    Clipboard.setData(ClipboardData(text: u.id));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copié')));
                  }),
                  _InfoRow(GsIcons.mail, 'Adresse e-mail', u.email,
                      ok: u.isVerified, action: 'Changer', onTap: () => showChangeEmailDialog(context)),
                  _InfoRow(GsIcons.phone, 'Téléphone mobile', hasPhone ? prettyPhone(u.phone) : tr('Aucun numéro'),
                      ok: hasPhone ? u.phoneVerified : null,
                      action: hasPhone ? 'Changer' : 'Ajouter', onTap: () => showPhoneSheet(context, ref)),
                  _InfoRow(GsIcons.lock, 'Mot de passe', '••••••••', action: 'Modifier', onTap: () => showChangePasswordDialog(context)),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Future<void> _editName(BuildContext context, WidgetRef ref, String initial) => _sheet(
      context,
      _FieldSheet(
        title: 'Modifier le nom',
        label: 'Nom complet',
        initial: initial,
        check: (v) => v.length < 2 || v.length > 80 ? 'Entre 2 et 80 caractères.' : null,
        save: (v) async {
          await ref.read(accountApiProvider).updateName(v.replaceAll(RegExp(r'\s+'), ' '));
          await ref.read(authProvider.notifier).refreshMe();
        },
      ));
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label, value, action;
  final bool? ok;
  final VoidCallback onTap;
  const _InfoRow(this.icon, this.label, this.value, {required this.action, required this.onTap, this.ok});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF0F1F3)))),
          child: Row(children: [
            Icon(icon, size: 19, color: const Color(0xFF3D4853)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: AppTheme.body(size: 12.5, color: kMute)),
                const SizedBox(height: 2),
                Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text.raw(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 15, color: kInk)),
                  if (ok != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                      decoration: BoxDecoration(
                          color: ok! ? const Color(0xFFE8F7F1) : kPage, borderRadius: BorderRadius.circular(99)),
                      child: Text(ok! ? 'Vérifié' : 'Non vérifié', style: AppTheme.body(size: 11.5, color: ok! ? _green : kMute)),
                    ),
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            Text(action, style: AppTheme.body(size: 13.5, color: kOrange)),
          ]),
        ),
      );
}

Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 14), child: child)),
      ),
    );

InputDecoration _deco(String? hint, {bool error = false, Widget? prefix}) {
  OutlineInputBorder b(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: c));
  return InputDecoration(
      hintText: hint,
      prefixIcon: prefix,
      prefixIconConstraints: const BoxConstraints(),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      enabledBorder: b(error ? _red : const Color(0xFFE2E5E9)),
      focusedBorder: b(error ? _red : kOrange));
}

Widget _mainButton(String label, VoidCallback? onTap) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
            backgroundColor: kOrange,
            disabledBackgroundColor: const Color(0xFFFFBD95),
            minimumSize: const Size.fromHeight(47),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: Text(label, style: AppTheme.body(size: 15, weight: FontWeight.w600, color: Colors.white)),
      ),
    );

String _message(Object e, String fallback) =>
    (e is DioException ? AccountApi.messageOf(e.response?.data) : null) ?? fallback;

class _FieldSheet extends StatefulWidget {
  final String title, label, initial;
  final String? Function(String) check;
  final Future<void> Function(String) save;
  const _FieldSheet({required this.title, required this.label, required this.initial, required this.check, required this.save});
  @override
  State<_FieldSheet> createState() => _FieldSheetState();
}

class _FieldSheetState extends State<_FieldSheet> {
  late final _c = TextEditingController(text: widget.initial);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final v = _c.text.trim();
    final e = widget.check(v);
    if (e != null) return setState(() => _error = e);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(v);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _message(e, 'Une erreur est survenue.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: AppTheme.body(size: 16.5, weight: FontWeight.w600, color: kInk)),
        const SizedBox(height: 14),
        Text(widget.label, style: AppTheme.body(size: 13, color: kMute)),
        const SizedBox(height: 6),
        TextField(
            controller: _c, autofocus: true, textCapitalization: TextCapitalization.words, onSubmitted: (_) => _go(),
            decoration: _deco(null, error: _error != null)),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: AppTheme.body(size: 13, color: _red))),
        _mainButton(_busy ? 'Enregistrement…' : 'Enregistrer', _busy ? null : _go),
      ]);
}

// ─────────────────────────── Téléphone (code SMS) ───────────────────────────

const _otpErrors = {
  'phone_invalid': 'Numéro invalide : 8 chiffres attendus (ex. 22 123 456).',
  'phone_banned': 'Ce numéro ne peut pas être utilisé. Contactez le support.',
  'phone_taken': 'Ce numéro est déjà vérifié sur un autre compte.',
  'cooldown': "Un code vient d'être envoyé. Attendez une minute avant de réessayer.",
  'sms_failed': "Le SMS n'a pas pu être envoyé. Réessayez dans un instant.",
  'invalid': 'Entrez le code reçu par SMS.',
  'no_code': 'Aucun code en cours pour ce numéro. Demandez un nouveau code.',
  'expired': 'Ce code a expiré. Demandez un nouveau code.',
  'too_many': "Trop d'essais. Demandez un nouveau code.",
  'wrong_code': 'Code incorrect.',
};

Future<void> showPhoneSheet(BuildContext context, WidgetRef ref) => _sheet(context, const _PhoneSheet());

class _PhoneSheet extends ConsumerStatefulWidget {
  const _PhoneSheet();
  @override
  ConsumerState<_PhoneSheet> createState() => _PhoneSheetState();
}

class _PhoneSheetState extends ConsumerState<_PhoneSheet> {
  late final TextEditingController _num;
  final _code = TextEditingController();
  bool _busy = false, _codeStep = false;
  late final bool _had;
  String? _error;
  int _left = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final p = ref.read(authProvider).valueOrNull?.user?.phone ?? '';
    _had = p.isNotEmpty;
    _num = TextEditingController(text: prettyPhone(p).replaceFirst('+216 ', ''));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _num.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _digits => _num.text.replaceAll(RegExp(r'\D'), '');
  String get _full => '+216$_digits';

  void _toCode() {
    _codeStep = true;
    _left = 60;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  Future<void> _done() async {
    final m = ScaffoldMessenger.of(context);
    await ref.read(authProvider.notifier).refreshMe();
    m.showSnackBar(const SnackBar(content: Text('Numéro enregistré')));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _run(Future<void> Function() job, String fallback) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } catch (e) {
      final code = e is DioException && e.response?.data is Map ? '${(e.response!.data as Map)['error'] ?? ''}' : '';
      if (code == 'cooldown') _toCode();
      _error = _otpErrors[code] ?? _message(e, fallback);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _send() {
    if (_digits.length != 8) return setState(() => _error = _otpErrors['phone_invalid']);
    _run(() async {
      if (await ref.read(accountApiProvider).requestPhoneCode(_full)) return _done();
      _code.clear();
      _toCode();
    }, "Impossible d'envoyer le SMS.");
  }

  void _verify() {
    final c = _code.text.replaceAll(RegExp(r'\D'), '');
    if (c.length < 4) return setState(() => _error = _otpErrors['invalid']);
    _run(() async {
      await ref.read(accountApiProvider).verifyPhoneCode(_full, c);
      await _done();
    }, 'Code incorrect ou expiré.');
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_had ? 'Changer de numéro' : 'Ajouter un numéro', style: AppTheme.body(size: 16.5, weight: FontWeight.w600, color: kInk)),
        const SizedBox(height: 14),
        if (!_codeStep) ...[
          Text('Numéro mobile', style: AppTheme.body(size: 13, color: kMute)),
          const SizedBox(height: 6),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _num,
              autofocus: true,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              onSubmitted: (_) => _send(),
              decoration: _deco('22 123 456',
                  error: _error != null,
                  prefix: Padding(
                      padding: const EdgeInsets.only(left: 13), child: Text.raw('+216 ', style: AppTheme.body(size: 16, color: kMute)))),
            ),
          ),
          const SizedBox(height: 6),
          Text(_error ?? 'Numéro mobile tunisien à 8 chiffres.', style: AppTheme.body(size: 13, color: _error != null ? _red : kMute)),
          _mainButton(_busy ? 'Envoi…' : 'Continuer', _busy ? null : _send),
        ] else ...[
          Text('Code envoyé par SMS au ${prettyPhone(_full)}', style: AppTheme.body(size: 13.5, color: kMute)),
          const SizedBox(height: 10),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            style: AppTheme.body(size: 22, weight: FontWeight.w600, color: kInk),
            decoration: _deco('••••••', error: _error != null).copyWith(counterText: ''),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: AppTheme.body(size: 13, color: _red))),
          _mainButton(_busy ? 'Vérification…' : 'Valider', _busy ? null : _verify),
          TextButton(
            onPressed: _busy || _left > 0 ? null : _send,
            child: Text(_left > 0 ? 'Renvoyer le code dans $_left s' : 'Renvoyer le code',
                style: AppTheme.body(size: 13.5, color: _left > 0 ? kFaint : kOrange)),
          ),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _codeStep = false),
            child: Text('Changer de numéro', style: AppTheme.body(size: 13.5, color: kMute)),
          ),
        ],
      ]);
}

// ─────────────────────────── Préférences ───────────────────────────

enum PrefsKind { privacy, emails, ads }

typedef _Pref = (String, String, String);

class PrefsScreen extends ConsumerStatefulWidget {
  final PrefsKind kind;
  const PrefsScreen(this.kind, {super.key});
  @override
  ConsumerState<PrefsScreen> createState() => _PrefsScreenState();
}

class _PrefsScreenState extends ConsumerState<PrefsScreen> {
  Map<String, bool>? _v;
  Set<String> _locked = const {};
  bool _failed = false;

  static const _pages = <PrefsKind, (String, String, List<(String, List<_Pref>)>)>{
    PrefsKind.privacy: (
      'Confidentialité',
      'Choisissez ce que GROSHOP et les fournisseurs peuvent voir et utiliser.',
      [
        ('', [
          ('profile_visible_to_suppliers', 'Profil visible par les fournisseurs', 'Votre nom et votre ville apparaissent dans les messages.'),
          ('personalized_recommendations', 'Recommandations personnalisées', 'Utiliser vos recherches et produits vus pour vous proposer des produits.'),
          ('show_recently_viewed', "Garder l'historique de consultation", 'Retrouvez les produits vus dans « Historique ».'),
        ]),
      ]
    ),
    PrefsKind.emails: (
      'Préférences e-mail',
      'Choisissez les e-mails que vous souhaitez recevoir.',
      [
        ('Commandes et messages', [
          ('email_order_updates', 'Suivi de commande', ''),
          ('email_messages', 'Nouveaux messages des fournisseurs', ''),
          ('email_price_drops', 'Baisse de prix sur mes favoris', ''),
        ]),
        ('Offres', [
          ('email_promotions', 'Promotions et offres spéciales', ''),
          ('email_newsletter', 'Actualités GROSHOP', ''),
        ]),
      ]
    ),
    PrefsKind.ads: (
      'Préférences publicitaires',
      "Vous verrez toujours des produits sponsorisés, mais vous pouvez choisir s'ils tiennent compte de votre activité.",
      [
        ('', [
          ('personalized_ads', 'Annonces personnalisées', 'Produits sponsorisés choisis selon vos recherches et achats.'),
          ('ads_partner_sharing', 'Partage avec des partenaires', "Données anonymisées pour mesurer l'efficacité des annonces."),
        ]),
      ]
    ),
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final (v, l) = await ref.read(accountApiProvider).preferences();
      if (mounted) setState(() {
        _v = v;
        _locked = l;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _toggle(String k, bool on) async {
    setState(() => _v = {...?_v, k: on});
    try {
      final (v, _) = await ref.read(accountApiProvider).setPreference(k, on);
      if (mounted && v.isNotEmpty) setState(() => _v = v);
    } catch (e) {
      if (!mounted) return;
      setState(() => _v = {...?_v, k: !on});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e, "Impossible d'enregistrer"))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, intro, groups) = _pages[widget.kind]!;
    return Scaffold(
      backgroundColor: kPage,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          PageBar(title),
          Expanded(
            child: ListView(children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Text(intro, style: AppTheme.body(size: 13.5, color: kMute))),
              if (_failed)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(children: [
                    Text('Impossible de charger vos préférences.', style: AppTheme.body(size: 14, color: kInk)),
                    const SizedBox(height: 12),
                    PillButton('Réessayer', onTap: _load),
                  ]),
                )
              else
                for (final (name, items) in groups)
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    color: Colors.white,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (name.isNotEmpty)
                        Padding(padding: const EdgeInsets.only(top: 8), child: Text(name, style: AppTheme.body(size: 13, color: kMute))),
                      for (final (k, label, hint) in items)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          activeTrackColor: kOrange,
                          activeColor: Colors.white,
                          title: Text(label, style: AppTheme.body(size: 15, color: kInk)),
                          subtitle: _locked.contains(k)
                              ? Text('Toujours activé : informations importantes sur vos commandes.', style: AppTheme.body(size: 12.5, color: kMute))
                              : hint.isEmpty
                                  ? null
                                  : Text(hint, style: AppTheme.body(size: 12.5, color: kMute)),
                          value: _v?[k] ?? false,
                          onChanged: _v == null || _locked.contains(k) ? null : (on) => _toggle(k, on),
                        ),
                    ]),
                  ),
            ]),
          ),
        ]),
      ),
    );
  }
}
