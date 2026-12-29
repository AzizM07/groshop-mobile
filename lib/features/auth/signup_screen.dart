// lib/features/auth/signup_screen.dart
//
// Inscription — même design que la version web-mobile
// (SignupPage.jsx → MobileSignupPage) : panneau orange en haut,
// carte blanche arrondie avec le formulaire, force du mot de passe,
// CGU, connexion sociale et encart « devenir fournisseur ».

import 'package:groshop/core/gs_icons.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../data/api/api_client.dart' show cookieStoreProvider;
import '../../data/api/auth_api.dart';
import '../../data/storage/cookie_store.dart';
import '../settings/settings_screen.dart' show pickAppLanguage;
import '../../state/auth_provider.dart';
import 'auth_widgets.dart';
import 'package:groshop/core/i18n/i18n.dart';

class SignupScreen extends ConsumerStatefulWidget {
  /// Ajouter un compte : celui qui est ouvert reste connecté.
  final bool adding;
  const SignupScreen({super.key, this.adding = false});
  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pass = TextEditingController();

  late final _loginTap = TapGestureRecognizer()
    ..onTap = () => context.go(_login);
  String get _login => widget.adding ? '/login?ajout=1' : '/login';
  late final CookieStore _store = ref.read(cookieStoreProvider);
  String? _slot;
  late final _cguTap = TapGestureRecognizer()..onTap = () => openWebPage('/cgu');
  late final _privacyTap = TapGestureRecognizer()
    ..onTap = () => openWebPage('/confidentialite');

  bool _obscure = true;
  bool _cgu = false;
  bool _loading = false;
  bool _socialBusy = false;
  bool _prefilled = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.adding) _slot = _store.beginAdd();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Email pré-rempli quand on arrive depuis « Créons votre compte »
    // (context.go('/signup', extra: email) dans login_screen.dart).
    if (_prefilled) return;
    _prefilled = true;
    try {
      final extra = GoRouterState.of(context).extra;
      if (extra is String && extra.isNotEmpty) _email.text = extra;
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_slot != null) _store.cancelAdd(_slot!);
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _pass.dispose();
    _loginTap.dispose();
    _cguTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  /// Retour : écran précédent si possible, sinon la connexion.
  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(_login);
    }
  }

  String? _validate() {
    if (_name.text.trim().length < 2) return 'Entrez votre nom complet.';
    if (!authEmailRe.hasMatch(_email.text.trim())) {
      return 'Adresse email invalide.';
    }
    if (_phone.text.length != 8) return 'Le numéro doit faire 8 chiffres.';
    if (_pass.text.length < 8) return 'Mot de passe : 8 caractères minimum.';
    if (!_cgu) return 'Acceptez les conditions d’utilisation pour continuer.';
    return null;
  }

  String _mapSignupError(AuthException e) {
    final f = e.fields;
    String? first(String key) {
      final v = f[key];
      if (v is List && v.isNotEmpty) return v.first.toString();
      if (v is String) return v;
      return null;
    }

    bool taken(String s) {
      final l = s.toLowerCase();
      return l.contains('exist') ||
          l.contains('déjà') ||
          l.contains('deja') ||
          l.contains('unique');
    }

    final email = first('email');
    if (email != null) {
      return taken(email)
          ? 'Cet email est déjà utilisé.'
          : 'Adresse email invalide.';
    }
    final phone = first('phone');
    if (phone != null) {
      return taken(phone)
          ? 'Ce numéro est déjà utilisé.'
          : 'Numéro de téléphone invalide.';
    }
    final pass = first('password');
    if (pass != null) return pass;
    if (first('full_name') != null) return 'Entrez votre nom complet.';
    if (e.statusCode == 429) {
      return 'Trop de tentatives. Réessayez dans quelques minutes.';
    }
    return e.message.isEmpty ? 'Inscription impossible.' : e.message;
  }

  Future<void> _submit() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    final v = _validate();
    if (v != null) {
      setState(() => _error = v);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final name = _name.text.trim(), email = _email.text.trim().toLowerCase(), phone = '+216${_phone.text}', pass = _pass.text;
      final done = await enterAccount(context, (auth) => auth.signIn((api) async {
            final user = await api.registerBuyer(fullName: name, email: email, phone: phone, password: pass);
            TextInput.finishAutofillContext();
            return user;
          }), adding: widget.adding);
      if (!done) return;
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = _mapSignupError(e));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Pas de connexion au serveur. Réessayez.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _social(String provider) async {
    if (_socialBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _socialBusy = true;
      _error = null;
    });
    final err = await runSocialAuth(context, provider, adding: widget.adding);
    if (!mounted) return;
    setState(() {
      _socialBusy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomSafe = MediaQuery.viewPaddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light
          .copyWith(statusBarColor: Colors.transparent),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleBack();
        },
        child: Scaffold(
          backgroundColor: Colors.white,
          resizeToAvoidBottomInset: true,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Fond : orange en haut, blanc en bas → la carte blanche
              // « continue » jusqu'en bas même si le formulaire est court.
              const Positioned.fill(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: ColoredBox(color: AppColors.primary)),
                    Expanded(child: ColoredBox(color: Colors.white)),
                  ],
                ),
              ),
              SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _topPanel(),
                    _card(bottomSafe),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Panneau haut coloré ──
  Widget _topPanel() {
    final title = authText(21, weight: FontWeight.w500, color: Colors.white, height: 1.35);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 10, 16, 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconButton(
              onPressed: _handleBack,
              tooltip: tr('Retour'),
              icon: const Icon(GsIcons.chevronLeft, size: 24, color: Colors.white),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Text('Créez votre compte et rejoignez la marketplace.', style: title),
              ),
            ),
            const SizedBox(width: 10),
            AuthLangPill(light: true, onTap: () => pickAppLanguage(context, ref)),
          ],
        ),
      ),
    );
  }

  // ── Carte blanche (formulaire) ──
  Widget _card(double bottomSafe) {
    final link = authText(12,
        weight: FontWeight.w600,
        color: AuthUI.text,
        decoration: TextDecoration.underline,
        height: 1.45);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
              color: Color(0x0F000000), blurRadius: 24, offset: Offset(0, -8)),
        ],
      ),
      padding: EdgeInsets.fromLTRB(22, 24, 22, 32 + bottomSafe),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Inscription', textAlign: TextAlign.center, style: authText(21, weight: FontWeight.w500)),
                const SizedBox(height: 6),
                Text.rich(
                  TextSpan(
                    text: 'Déjà un compte ? ',
                    style: authText(14, color: AuthUI.sub),
                    children: [
                      TextSpan(
                        text: 'Se connecter',
                        style: authText(14, weight: FontWeight.w600, color: AppColors.primary),
                        recognizer: _loginTap,
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),

                if (_error != null) _SignupErrorBox(_error!),

                LayoutBuilder(builder: (_, box) {
                  final name = AuthTextField(
                    controller: _name,
                    label: 'Nom complet',
                    hint: 'Nom complet',
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                  );
                  final phone = AuthTextField(
                    controller: _phone,
                    label: 'Téléphone',
                    hint: 'XX XXX XXX',
                    prefixText: '+216',
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.telephoneNumberNational],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(8),
                    ],
                  );
                  // Côte à côte comme le site ; l'un sous l'autre sur un petit écran ou en grand texte.
                  final wide = box.maxWidth >= 330 && MediaQuery.textScalerOf(context).scale(10) <= 11.5;
                  return wide
                      ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: name),
                          const SizedBox(width: 10),
                          Expanded(child: phone),
                        ])
                      : Column(children: [name, const SizedBox(height: 12), phone]);
                }),
                const SizedBox(height: 12),
                AuthTextField(
                  controller: _email,
                  label: 'E-mail',
                  hint: 'votre@email.com',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                ),
                const SizedBox(height: 12),
                AuthTextField(
                  controller: _pass,
                  label: 'Mot de passe',
                  hint: 'Mot de passe (min. 8 caractères)',
                  obscure: _obscure,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.newPassword],
                  onChanged: (_) => setState(() {}), // force du mot de passe
                  onSubmitted: (_) => _submit(),
                  suffix: AuthEyeToggle(
                    shown: !_obscure,
                    onTap: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                PasswordStrength(password: _pass.text),
                const SizedBox(height: 12),

                // Case CGU (toute la ligne est cliquable, sauf les liens)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _cgu = !_cgu),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: Checkbox(
                          value: _cgu,
                          onChanged: (v) => setState(() => _cgu = v ?? false),
                          activeColor: AppColors.primary,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            style: authText(12,
                                color: AuthUI.sub, height: 1.45),
                            children: [
                              const TextSpan(text: "J'accepte les "),
                              TextSpan(
                                  text: 'CGU',
                                  style: link,
                                  recognizer: _cguTap),
                              const TextSpan(text: ' et la '),
                              TextSpan(
                                  text: 'politique de confidentialité',
                                  style: link,
                                  recognizer: _privacyTap),
                              const TextSpan(text: '.'),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                AuthPrimaryButton(
                  label: 'Créer mon compte',
                  loading: _loading,
                  onPressed: _submit,
                ),

                const AuthOrDivider(
                    margin: EdgeInsets.only(top: 18, bottom: 14)),

                IgnorePointer(
                  ignoring: _socialBusy,
                  child: Row(children: [
                    Expanded(child: AuthOutlineButton(icon: const GoogleLogo(), label: 'Google', onPressed: () => _social('google'))),
                    const SizedBox(width: 10),
                    Expanded(child: AuthOutlineButton(icon: const FacebookLogo(), label: 'Facebook', onPressed: () => _social('facebook'))),
                  ]),
                ),

                const SizedBox(height: 16),
                _SupplierCta(onTap: () => openWebPage('/devenir-fournisseur')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bandeau d'erreur orange (comme la carte d'inscription web).
class _SignupErrorBox extends StatelessWidget {
  const _SignupErrorBox(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.primary.withOpacity(0.35)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.only(top: 1), child: Icon(GsIcons.circleAlert, size: 16, color: AppColors.primary)),
        const SizedBox(width: 8),
        Expanded(child: Text(message, style: authText(13, height: 1.4))),
      ]),
    );
  }
}

/// Encart « Vous êtes fournisseur ? »
class _SupplierCta extends StatelessWidget {
  const _SupplierCta({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFAFAFA),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xFFF3F4F6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: AuthUI.primarySoft, borderRadius: BorderRadius.circular(8)),
                child: const Icon(GsIcons.store, size: 18, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Vous êtes fournisseur ?',
                        style: authText(14, weight: FontWeight.w600)),
                    const SizedBox(height: 1),
                    Text('Vendez vos produits en gros sur GROSHOP', style: authText(12.5, color: AuthUI.sub)),
                  ],
                ),
              ),
              const Icon(GsIcons.chevronRight, size: 18, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}