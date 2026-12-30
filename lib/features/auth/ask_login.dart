// « Il faut un compte pour ça » : la connexion s'ouvre par-dessus la page (comme le site, components/LoginDialog.jsx),
// puis l'action demandée se fait. La personne ne quitte pas ce qu'elle regardait.
//
//   if (!await askLogin(context, reason: 'fav', image: url)) return;   // fermé : rien ne change

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';

import '../../data/api/auth_api.dart';
import '../../state/auth_provider.dart';
import 'auth_widgets.dart';
import 'login_screen.dart' show checkEmailExists, showForgotSheet;

const _orange = Color(0xFFFF8A00);
const _ink = Color(0xFF2A2D34);
const _sub = Color(0xFF69707C);

/// Vrai dès que la personne est connectée (tout de suite si elle l'était déjà), faux si elle ferme.
/// [expired] : le serveur vient de refuser la session alors que l'app se croyait connectée.
Future<bool> askLogin(BuildContext context, {String reason = 'stay', String? image, bool expired = false}) async {
  final auth = ProviderScope.containerOf(context, listen: false).read(authProvider).valueOrNull;
  if (!expired && (auth?.isAuthenticated ?? false)) return true;
  FocusManager.instance.primaryFocus?.unfocus();
  final done = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    constraints: const BoxConstraints(maxWidth: 520),
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (_) => _AskLoginSheet(reason: reason, image: image),
  );
  return done ?? false;
}

/// Petit message en bas (« Ajouté à vos favoris »).
void saySaved(ScaffoldMessengerState? messenger, String text) => messenger
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

enum _Step { email, password, create }

class _AskLoginSheet extends ConsumerStatefulWidget {
  final String reason;
  final String? image;
  const _AskLoginSheet({required this.reason, this.image});
  @override
  ConsumerState<_AskLoginSheet> createState() => _AskLoginSheetState();
}

class _AskLoginSheetState extends ConsumerState<_AskLoginSheet> {
  final _email = TextEditingController(), _pass = TextEditingController();
  final _name = TextEditingController(), _phone = TextEditingController();
  final _first = FocusNode();
  late final _terms = TapGestureRecognizer()..onTap = () => openWebPage('/cgu');
  late final _privacy = TapGestureRecognizer()..onTap = () => openWebPage('/confidentialite');
  _Step _step = _Step.email;
  bool _busy = false, _obscure = true, _unsure = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_email, _pass, _name, _phone]) {
      c.dispose();
    }
    _first.dispose();
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  void _go(_Step s) {
    setState(() {
      _step = s;
      _error = null;
    });
    if (s != _Step.email) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _first.requestFocus();
      });
    }
  }

  String _problem(Object e) {
    if (e is! AuthException) return 'Pas de connexion au serveur. Réessayez.';
    if (e.statusCode == 429) return 'Trop de tentatives. Réessayez dans quelques minutes.';
    String? of(String k) {
      final v = e.fields[k];
      return v is List && v.isNotEmpty ? '${v.first}' : (v is String ? v : null);
    }
    final taken = RegExp('exist|déjà|deja|unique', caseSensitive: false);
    final mail = of('email'), phone = of('phone');
    if (mail != null) return taken.hasMatch(mail) ? 'Cet email est déjà utilisé.' : 'Adresse email invalide.';
    if (phone != null) return taken.hasMatch(phone) ? 'Ce numéro est déjà utilisé.' : 'Numéro de téléphone invalide.';
    final m = of('password') ?? e.message;
    if (m.toLowerCase().contains('incorrect')) return 'Email ou mot de passe incorrect.';
    if (m.toLowerCase().contains('désactivé')) return 'Ce compte a été désactivé.';
    return m.isEmpty ? 'Connexion impossible.' : m;
  }

  /// Ferme la feuille si la connexion a réussi ; sinon montre pourquoi.
  Future<void> _enter(Future<bool> Function() connect) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (await connect() && mounted) {
        Navigator.pop(context, true);
        return;
      }
    } catch (e) {
      if (mounted) _error = _problem(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _submit() async {
    if (_busy) return;
    final mail = _email.text.trim().toLowerCase();
    if (_step == _Step.email) {
      if (!authEmailRe.hasMatch(mail)) {
        setState(() => _error = 'Entrez une adresse email valide.');
        return;
      }
      setState(() => _busy = true);
      final known = await checkEmailExists(mail);
      if (!mounted) return;
      _email.text = mail;
      _busy = false;
      _unsure = known == null;
      _go(known == false ? _Step.create : _Step.password);
      return;
    }
    final pass = _pass.text;
    final create = _step == _Step.create;
    final bad = create
        ? (_name.text.trim().length < 2
            ? 'Entrez votre nom complet.'
            : _phone.text.length != 8
                ? 'Le numéro doit faire 8 chiffres.'
                : pass.length < 8
                    ? 'Mot de passe : 8 caractères minimum.'
                    : null)
        : (pass.isEmpty ? 'Saisissez votre e-mail et votre mot de passe.' : null);
    if (bad != null) {
      setState(() => _error = bad);
      return;
    }
    FocusScope.of(context).unfocus();
    final name = _name.text.trim(), phone = '+216${_phone.text}';
    await _enter(() => ref.read(authProvider.notifier).signIn((api) async {
          final user = create
              ? await api.registerBuyer(fullName: name, email: mail, phone: phone, password: pass)
              : await api.login(mail, pass);
          TextInput.finishAutofillContext();
          return user;
        }));
  }

  Future<void> _social(String provider) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final before = ref.read(authProvider).valueOrNull?.user;
    final err = await runSocialAuth(context, provider);
    if (!mounted) return;
    final now = ref.read(authProvider).valueOrNull?.user;
    if (err == null && now != null && !identical(now, before)) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final why = switch (widget.reason) {
      'fav' => 'et ce produit rejoint vos favoris.',
      'follow' => 'et vous suivez cette boutique.',
      'contact' => 'et la discussion avec le fournisseur s’ouvre.',
      'quote' => 'et continuez votre personnalisation.',
      'order' => 'et terminez votre commande.',
      'pro' => 'et vérifiez votre compte pro.',
      'messages' => 'et retrouvez vos messages.',
      _ => 'et continuez sur cette page.',
    };
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 14),
          child: AutofillGroup(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Stack(alignment: Alignment.topCenter, children: [
                Padding(padding: const EdgeInsets.only(top: 8, bottom: 8), child: _picture()),
                PositionedDirectional(
                  end: 0,
                  top: 0,
                  child: IconButton(
                    onPressed: () => Navigator.pop(context, false),
                    tooltip: tr('Fermer'),
                    style: IconButton.styleFrom(backgroundColor: const Color(0xFFF4F5F7), foregroundColor: _sub),
                    icon: const Icon(GsIcons.x, size: 19),
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              Text(_step == _Step.create ? 'Créons votre compte' : 'Connectez-vous ou créez un compte',
                  textAlign: TextAlign.center,
                  style: authText(22, weight: FontWeight.w600, color: _ink, height: 1.22, letterSpacing: -.4)),
              const SizedBox(height: 5),
              Text(why, textAlign: TextAlign.center, style: authText(15.5, color: _sub, height: 1.4)),
              const SizedBox(height: 14),
              ..._fields(),
              if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: authText(14, color: const Color(0xFFD92D20), height: 1.4))),
              if (_step == _Step.password)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: _link('Mot de passe oublié ?', () => showForgotSheet(context, _email.text)),
                )
              else
                const SizedBox(height: 14),
              _button(),
              if (_step == _Step.password && _unsure) _link('Créer un compte', () => _go(_Step.create)),
              if (_step == _Step.email) ...[
                const SizedBox(height: 14),
                Row(children: [
                  const Expanded(child: Divider(height: 1, color: Color(0xFFE8EAEE))),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('ou', style: authText(14, color: _sub))),
                  const Expanded(child: Divider(height: 1, color: Color(0xFFE8EAEE))),
                ]),
                const SizedBox(height: 12),
                _alt(const GoogleLogo(size: 19), 'Continuer avec Google', 'google'),
                const SizedBox(height: 10),
                _alt(const FacebookLogo(size: 19), 'Continuer avec Facebook', 'facebook'),
              ],
              if (_step != _Step.password) ...[const SizedBox(height: 14), _law()],
            ]),
          ),
        ),
      ),
    );
  }

  Widget _picture() {
    final icon = switch (widget.reason) {
      'fav' => Icons.favorite_rounded,
      'follow' => GsIcons.store,
      'order' || 'cart' => GsIcons.shoppingCart,
      'contact' || 'question' || 'messages' || 'quote' => GsIcons.messageCircle,
      _ => GsIcons.user,
    };
    final url = widget.image ?? '';
    if (url.isEmpty) {
      return Container(
          width: 62,
          height: 62,
          decoration: const BoxDecoration(color: Color(0xFFFFF1DE), shape: BoxShape.circle),
          child: Icon(icon, size: 27, color: _orange));
    }
    return Stack(clipBehavior: Clip.none, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: CachedNetworkImage(
            imageUrl: url,
            width: 74,
            height: 74,
            memCacheWidth: 240,
            fit: BoxFit.cover,
            placeholder: (_, __) => const ColoredBox(color: Color(0xFFF4F5F7)),
            errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFFF4F5F7))),
      ),
      PositionedDirectional(
        end: -9,
        bottom: -7,
        child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: _orange, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
            child: Icon(icon, size: 16, color: Colors.white)),
      ),
    ]);
  }

  List<Widget> _fields() {
    void clear(String _) {
      if (_error != null) setState(() => _error = null);
    }

    if (_step == _Step.email) {
      return [
        AuthTextField(
            key: const ValueKey('mail'),
            controller: _email,
            label: 'E-mail',
            hint: 'vous@exemple.com',
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.go,
            autofillHints: const [AutofillHints.email, AutofillHints.username],
            invalid: _error != null,
            onChanged: clear,
            onSubmitted: (_) => _submit()),
      ];
    }
    final create = _step == _Step.create;
    return [
      Container(
        padding: const EdgeInsetsDirectional.only(start: 14, end: 4),
        decoration: BoxDecoration(color: const Color(0xFFF6F7F9), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(child: Text(_email.text, textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis, style: authText(15, color: _ink))),
          _link('Modifier', () {
            _pass.clear();
            _go(_Step.email);
          }),
        ]),
      ),
      const SizedBox(height: 12),
      if (create) ...[
        AuthTextField(
            key: const ValueKey('name'),
            controller: _name,
            focusNode: _first,
            label: 'Nom complet',
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            onChanged: clear),
        const SizedBox(height: 12),
        AuthTextField(
            key: const ValueKey('phone'),
            controller: _phone,
            label: 'Téléphone',
            prefixText: '+216',
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
            onChanged: clear),
        const SizedBox(height: 12),
      ],
      AuthTextField(
          key: ValueKey('pass$create'),
          controller: _pass,
          focusNode: create ? null : _first,
          label: 'Mot de passe',
          obscure: _obscure,
          textInputAction: TextInputAction.done,
          autofillHints: [create ? AutofillHints.newPassword : AutofillHints.password],
          invalid: !create && _error != null,
          onChanged: clear,
          onSubmitted: (_) => _submit(),
          suffix: AuthEyeToggle(shown: !_obscure, onTap: () => setState(() => _obscure = !_obscure))),
    ];
  }

  Widget _link(String label, VoidCallback onTap) => TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(foregroundColor: _orange, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
      child: Text(label, style: authText(14.5, weight: FontWeight.w500, color: _orange)));

  Widget _button() => FilledButton(
      onPressed: _submit,
      style: FilledButton.styleFrom(backgroundColor: _orange, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52), shape: const StadiumBorder(), elevation: 0),
      child: _busy
          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
          : Text(switch (_step) { _Step.email => 'Continuer', _Step.password => 'Se connecter', _Step.create => 'Créer mon compte' },
              maxLines: 1, overflow: TextOverflow.ellipsis, style: authText(16.5, weight: FontWeight.w600, color: Colors.white)));

  Widget _alt(Widget logo, String label, String provider) => OutlinedButton(
      onPressed: _busy ? null : () => _social(provider),
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), side: const BorderSide(color: Color(0xFFDADCE0)), backgroundColor: Colors.white, shape: const StadiumBorder()),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        logo,
        const SizedBox(width: 10),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: authText(15.5, weight: FontWeight.w500, color: _ink))),
      ]));

  Widget _law() {
    final s = authText(12, color: _sub, height: 1.5);
    final u = authText(12, color: _sub, height: 1.5, decoration: TextDecoration.underline);
    return Text.rich(
      TextSpan(text: '${tr('En continuant, vous acceptez les')} ', style: s, children: [
        TextSpan(text: tr('Conditions'), style: u, recognizer: _terms),
        const TextSpan(text: ' · '),
        TextSpan(text: tr('Confidentialité'), style: u, recognizer: _privacy),
      ]),
      textAlign: TextAlign.center,
    );
  }
}
