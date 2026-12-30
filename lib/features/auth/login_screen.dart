// lib/features/auth/login_screen.dart
//
// Connexion « email d'abord » — même parcours que la version web-mobile
// (LoginPage.jsx → MobileLoginPage) :
//   étape 1     : email → Continuer
//   étape 2     : mot de passe (compte existant)
//   étape 2 bis : aucun compte → proposer l'inscription

import 'package:groshop/core/gs_icons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/after_login.dart';
import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/api/api_client.dart' show cookieStoreProvider;
import '../../data/api/auth_api.dart';
import '../../data/storage/cookie_store.dart';
import '../../state/accounts_provider.dart';
import '../account/account_switcher.dart';
import '../../state/auth_provider.dart';
import '../settings/settings_screen.dart' show pickAppLanguage;
import 'auth_widgets.dart';
import 'package:groshop/core/i18n/i18n.dart';

/// Vérifie si un compte existe pour cet email.
/// true / false, ou null si l'endpoint n'existe pas ou échoue
/// → on passe alors simplement à l'étape mot de passe (comme le web).
Future<bool?> checkEmailExists(String email) async {
  try {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
    ));
    final res = await dio.post(
      '${AppConfig.apiBaseUrl}/auth/check-email/',
      data: {'email': email},
    );
    final data = res.data;
    if (data is Map && data['exists'] is bool) return data['exists'] as bool;
    return null;
  } catch (_) {
    return null;
  }
}

/// « Mot de passe oublié » : aussi ouvert depuis ask_login.dart.
Future<void> showForgotSheet(BuildContext context, String email) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _ForgotSheet(initialEmail: email),
    );

enum _Step { email, password, newAccount }

class LoginScreen extends ConsumerStatefulWidget {
  /// Ajouter un compte : celui qui est ouvert reste connecté.
  final bool adding;
  final String email;
  const LoginScreen({super.key, this.adding = false, this.email = ''});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _emailFocus = FocusNode();
  final _passFocus = FocusNode();
  late final _signupTap = TapGestureRecognizer()
    ..onTap = () => context.go(_signup);
  String get _signup => widget.adding ? '/signup?ajout=1' : '/signup';
  late final CookieStore _store = ref.read(cookieStoreProvider);
  String? _slot;

  _Step _step = _Step.email;
  bool _obscure = true;
  bool _loading = false;
  bool _checking = false;
  bool _socialBusy = false;
  String? _error; // erreur générale (étape email) ou du mot de passe
  String? _emailError;

  @override
  void initState() {
    super.initState();
    if (widget.adding) _slot = _store.beginAdd();
    _email.text = widget.email;
    if (widget.email.isNotEmpty) {
      _step = _Step.password; // compte connu, session expirée : juste le mot de passe
      _focusAfter(_passFocus);
    } else if (widget.adding || ref.read(accountsProvider).isEmpty) {
      _focusAfter(_emailFocus);
    }
  }

  @override
  void dispose() {
    if (_slot != null) _store.cancelAdd(_slot!);
    _email.dispose();
    _pass.dispose();
    _emailFocus.dispose();
    _passFocus.dispose();
    _signupTap.dispose();
    super.dispose();
  }

  // ─────────────── Navigation ───────────────

  /// Léger délai : laisse l'animation démarrer avant d'ouvrir le clavier.
  void _focusAfter(FocusNode node) {
    Future.delayed(const Duration(milliseconds: 250), () {
      if (mounted) node.requestFocus();
    });
  }

  void _goStep(_Step s) {
    setState(() => _step = s);
    switch (s) {
      case _Step.email:
        _focusAfter(_emailFocus);
      case _Step.password:
        _focusAfter(_passFocus);
      case _Step.newAccount:
        FocusScope.of(context).unfocus();
    }
  }

  void _backToEmail() {
    _pass.clear();
    setState(() {
      _error = null;
      _obscure = true;
    });
    _goStep(_Step.email);
  }

  /// Bouton X : écran précédent s'il existe, sinon accueil.
  void _close() {
    AfterLogin.forget();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  /// Retour Android : revient d'abord à l'étape email, puis ferme.
  void _handleBack() {
    if (_step != _Step.email) {
      _backToEmail();
    } else {
      _close();
    }
  }

  // ─────────────── Erreurs ───────────────

  String _mapError(Object e) {
    if (e is DioException) {
      return 'Pas de connexion au serveur. Vérifiez votre internet.';
    }
    final raw = e is AuthException
        ? e.message
        : e.toString().replaceFirst('Exception: ', '');
    final status = e is AuthException ? e.statusCode : null;
    final m = raw.toLowerCase();

    if (status == 429 ||
        m.contains('too many') ||
        m.contains('throttl') ||
        m.contains('limit')) {
      return 'Trop de tentatives. Réessayez dans quelques minutes.';
    }
    if (m.contains('incorrect') || m.contains('invalid')) {
      return 'Email ou mot de passe incorrect.';
    }
    if (m.contains('désactivé') || m.contains('disabled')) {
      return 'Ce compte a été désactivé.';
    }
    if (m.contains('obligatoire')) {
      return 'Saisissez votre e-mail et votre mot de passe.';
    }
    return raw.isEmpty ? 'Connexion impossible.' : raw;
  }

  // ─────────────── Actions ───────────────

  Future<void> _continue() async {
    if (_checking) return;
    final value = _email.text.trim().toLowerCase();
    if (!authEmailRe.hasMatch(value)) {
      setState(() => _emailError = 'Entrez une adresse email valide.');
      return;
    }
    _email.text = value;
    setState(() {
      _emailError = null;
      _error = null;
      _checking = true;
    });
    final exists = await checkEmailExists(value);
    if (!mounted) return;
    setState(() => _checking = false);
    _goStep(exists == false ? _Step.newAccount : _Step.password);
  }

  Future<void> _submit() async {
    if (_loading || _pass.text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final email = _email.text.trim(), pass = _pass.text;
      final done = await enterAccount(context, (auth) => auth.signIn((api) async {
            final user = await api.login(email, pass);
            TextInput.finishAutofillContext(); // propose d'enregistrer le mot de passe
            return user;
          }), adding: widget.adding);
      if (!done) return;
    } catch (e) {
      if (mounted) setState(() => _error = _mapError(e));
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

  void _openForgot() {
    FocusScope.of(context).unfocus();
    showForgotSheet(context, _email.text.trim());
  }

  // ─────────────── UI ───────────────

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark
          .copyWith(statusBarColor: Colors.transparent),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleBack();
        },
        child: Scaffold(
          backgroundColor: Colors.white,
          resizeToAvoidBottomInset: true,
          body: SafeArea(
            bottom: false,
            // Scroll + hauteur mini = écran → plus d'overflow avec le clavier,
            // et les mentions légales restent en bas quand il y a la place.
            child: LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _header(),
                          Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(22, 20, 22, 0),
                                child: AutofillGroup(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 220),
                                    switchInCurve: Curves.easeOut,
                                    switchOutCurve: Curves.easeIn,
                                    layoutBuilder: (current, previous) => Stack(
                                      alignment: Alignment.topCenter,
                                      children: [
                                        ...previous,
                                        if (current != null) current,
                                      ],
                                    ),
                                    transitionBuilder: (child, anim) =>
                                        FadeTransition(
                                      opacity: anim,
                                      child: SlideTransition(
                                        position: Tween<Offset>(
                                          begin: const Offset(0.04, 0),
                                          end: Offset.zero,
                                        ).animate(anim),
                                        child: child,
                                      ),
                                    ),
                                    child: KeyedSubtree(
                                      key: ValueKey(_step),
                                      child: switch (_step) {
                                        _Step.email => _emailStep(),
                                        _Step.password => _passwordStep(),
                                        _Step.newAccount => _newAccountStep(),
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const AuthLegalFooter(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Barre du haut : fermer + logo.
  Widget _header() {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 16, 6),
      child: Row(
        children: [
          IconButton(
            onPressed: _close,
            tooltip: tr('Fermer'),
            icon: const Icon(GsIcons.x, size: 24, color: AuthUI.sub),
          ),
          const SizedBox(width: 2),
          Flexible(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Image.asset(
                'assets/images/groshop_logo1.png',
                height: 34,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Text('GROSHOP',
                    style: authText(20,
                        weight: FontWeight.w800, color: AppColors.primary)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          AuthLangPill(onTap: () => pickAppLanguage(context, ref)),
        ],
      ),
    );
  }

  TextStyle get _titleStyle =>
      authText(26, weight: FontWeight.w600, height: 1.2, letterSpacing: -0.5);

  // ═══ Étape 1 : email ═══
  Widget _emailStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.adding ? 'Ajouter un compte' : 'Connectez-vous à votre compte', style: _titleStyle),
        const SizedBox(height: 10),
        Text(
            widget.adding
                ? 'Votre compte actuel reste connecté. Vous passerez de l’un à l’autre en un appui.'
                : 'Achetez en gros directement auprès de fournisseurs tunisiens vérifiés.',
            style: authText(14, color: AuthUI.sub, height: 1.5)),
        const SizedBox(height: 26),
        if (!widget.adding && ref.watch(accountsProvider).isNotEmpty) ...[
          Text('Comptes de ce téléphone', style: authText(13, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14)),
            foregroundDecoration: BoxDecoration(border: Border.all(color: AuthUI.border), borderRadius: BorderRadius.circular(14)),
            child: const Material(color: Colors.white, child: AccountList()),
          ),
          const SizedBox(height: 22),
        ],
        if (_error != null) AuthErrorBox(_error!),
        AuthTextField(
          controller: _email,
          focusNode: _emailFocus,
          label: 'E-mail',
          hint: 'votre@email.com',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.go,
          autofillHints: const [AutofillHints.email, AutofillHints.username],
          invalid: _emailError != null,
          onChanged: (_) {
            if (_emailError != null) setState(() => _emailError = null);
          },
          onSubmitted: (_) => _continue(),
        ),
        if (_emailError != null) AuthFieldError(_emailError!),
        const SizedBox(height: 14),
        AuthPrimaryButton(
          label: 'Continuer',
          loading: _checking,
          onPressed: _continue,
        ),
        const AuthOrDivider(),
        AuthOutlineButton(
          icon: const GoogleLogo(),
          label: 'Continuer avec Google',
          onPressed: _socialBusy ? null : () => _social('google'),
        ),
        const SizedBox(height: 10),
        AuthOutlineButton(
          icon: const FacebookLogo(),
          label: 'Continuer avec Facebook',
          onPressed: _socialBusy ? null : () => _social('facebook'),
        ),
        const SizedBox(height: 24),
        Text.rich(
          TextSpan(
            text: 'Nouveau sur GROSHOP ? ',
            style: authText(14, color: AuthUI.sub),
            children: [
              TextSpan(
                text: 'Créer un compte',
                style: authText(14,
                    weight: FontWeight.w700, color: AppColors.primary),
                recognizer: _signupTap,
              ),
            ],
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  // ═══ Étape 2 : mot de passe ═══
  Widget _passwordStep() {
    final wrong = _error != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Entrez votre mot de passe', style: _titleStyle),
        const SizedBox(height: 18),
        AuthEmailChip(email: _email.text, onEdit: _backToEmail),
        AuthTextField(
          controller: _pass,
          focusNode: _passFocus,
          label: 'Mot de passe',
          hint: 'Mot de passe',
          obscure: _obscure,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          invalid: wrong,
          // setState aussi pour (dés)activer le bouton
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _submit(),
          suffix: AuthEyeToggle(
            shown: !_obscure,
            onTap: () => setState(() => _obscure = !_obscure),
          ),
        ),
        if (wrong) AuthFieldError(_error!),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 10),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: _openForgot,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 4),
              ),
              child: Text('Mot de passe oublié ?',
                  style: authText(13.5,
                      weight: FontWeight.w700, color: AppColors.primary)),
            ),
          ),
        ),
        AuthPrimaryButton(
          label: 'Se connecter',
          loading: _loading,
          onPressed: _pass.text.isEmpty ? null : _submit,
        ),
      ],
    );
  }

  // ═══ Étape 2 bis : aucun compte ═══
  Widget _newAccountStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
                color: AuthUI.primarySoft, shape: BoxShape.circle),
            child: const Icon(GsIcons.userPlus,
                size: 22, color: AppColors.primary),
          ),
        ),
        const SizedBox(height: 16),
        Text('Créons votre compte',
            style: authText(26,
                weight: FontWeight.w800, height: 1.2, letterSpacing: -0.5)),
        const SizedBox(height: 10),
        Text(
          "Aucun compte GROSHOP n'est associé à cet email. "
          "Créez-en un en moins d'une minute.",
          style: authText(14, color: AuthUI.sub, height: 1.5),
        ),
        const SizedBox(height: 22),
        AuthEmailChip(email: _email.text, onEdit: _backToEmail),
        AuthPrimaryButton(
          label: 'Créer un compte',
          // l'email est pré-rempli dans l'inscription
          onPressed: () => context.go(_signup, extra: _email.text),
        ),
        const SizedBox(height: 10),
        AuthOutlineButton(
          label: 'Utiliser un autre email',
          onPressed: _backToEmail,
        ),
      ],
    );
  }
}

// ═══════════════ Mot de passe oublié ═══════════════

/// Envoie le lien de réinitialisation (même flux que le site : le mail mène à
/// la page web /reset-password, puis l'utilisateur revient se connecter ici).
class _ForgotSheet extends ConsumerStatefulWidget {
  const _ForgotSheet({required this.initialEmail});
  final String initialEmail;
  @override
  ConsumerState<_ForgotSheet> createState() => _ForgotSheetState();
}

class _ForgotSheetState extends ConsumerState<_ForgotSheet> {
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _busy = false;
  String? _error;
  String? _success;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim().toLowerCase();
    if (!authEmailRe.hasMatch(email)) {
      setState(() => _error = 'Adresse email invalide.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final msg = await ref.read(authApiProvider).requestPasswordReset(email);
      if (mounted) setState(() => _success = msg);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.statusCode == 429
          ? 'Trop de demandes. Réessayez dans un moment.'
          : e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Pas de connexion. Réessayez.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 10, 22, 22 + bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                    color: AuthUI.divider,
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                    color: AuthUI.primarySoft, shape: BoxShape.circle),
                child: const Icon(GsIcons.key,
                    size: 24, color: AppColors.primary),
              ),
            ),
            const SizedBox(height: 12),
            Text('Mot de passe oublié',
                textAlign: TextAlign.center,
                style: authText(19, weight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              _success == null
                  ? 'Saisissez l’email de votre compte : nous vous envoyons un lien pour choisir un nouveau mot de passe.'
                  : 'Ouvrez le lien reçu par email (valable 1 heure), choisissez votre nouveau mot de passe, puis revenez vous connecter ici.',
              textAlign: TextAlign.center,
              style: authText(13, color: AuthUI.muted, height: 1.45),
            ),
            const SizedBox(height: 18),
            if (_success != null) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF3),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Text(_success!,
                    style: authText(13,
                        weight: FontWeight.w600,
                        color: const Color(0xFF16A34A))),
              ),
              const SizedBox(height: 14),
              AuthPrimaryButton(
                  label: 'Fermer', onPressed: () => Navigator.pop(context)),
            ] else ...[
              AuthTextField(
                controller: _email,
                hint: 'votre@email.com',
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.send,
                autofillHints: const [AutofillHints.email],
                onSubmitted: (_) => _send(),
              ),
              const SizedBox(height: 14),
              if (_error != null) AuthErrorBox(_error!),
              AuthPrimaryButton(
                  label: 'Envoyer le lien', loading: _busy, onPressed: _send),
            ],
          ],
        ),
      ),
    );
  }
}