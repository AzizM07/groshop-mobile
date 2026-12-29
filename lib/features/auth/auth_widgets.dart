// lib/features/auth/auth_widgets.dart
//
// Widgets + helpers partagés par login_screen.dart et signup_screen.dart.
// Reproduit le design de la version web-mobile (LoginPage.jsx / SignupPage.jsx).
// Remplace l'ancienne classe LoginScreenWidgets.

import 'package:groshop/core/gs_icons.dart';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/after_login.dart';
import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/api/google_auth_helper.dart';
import '../../state/auth_provider.dart';
import 'package:groshop/core/i18n/i18n.dart';

// ═══════════════ Palette (identique au web : const UI) ═══════════════

class AuthUI {
  AuthUI._();
  static const text = Color(0xFF111827);
  static const sub = Color(0xFF6B7280);
  static const muted = Color(0xFF9CA3AF);
  static const border = Color(0xFFD1D5DB);
  static const divider = Color(0xFFE5E7EB);
  static const red = Color(0xFFEF4444);
  static const redSoft = Color(0xFFFEF2F2);
  static const primarySoft = Color(0xFFFFF1EB);
  static const disabled = Color(0xFFFFB394);

  /// Site web (CGU, confidentialité, devenir fournisseur).
  static const webBase = 'https://groshop.tn';
}

final authEmailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

TextStyle authText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = AuthUI.text,
  double? height,
  double? letterSpacing,
  TextDecoration? decoration,
}) =>
    AppTheme.body(size: size, weight: weight, color: color).copyWith(
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      decorationColor: color,
    );

// ═══════════════ Helpers ═══════════════

/// Ouvre une page du site (CGU, confidentialité…) dans le navigateur.
Future<void> openWebPage(String path) async {
  final uri = Uri.parse('${AuthUI.webBase}$path');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('openWebPage $uri >>> $e');
  }
}

/// Connexion sociale (Google natif / Facebook via navigateur in-app).
/// Retourne null si OK ou annulé par l'utilisateur, sinon un message d'erreur.
///
/// - On récupère le ProviderContainer AVANT les await : après un login réussi
///   le router redirige et l'écran est détruit → `ref` n'est plus utilisable.
/// - Si le notifier utilise AsyncValue.guard, l'erreur est avalée dans l'état :
///   on la relit pour pouvoir l'afficher.
/// Lance une connexion. Le routeur quitte la page de connexion tout seul ; quand on ajoute un compte
/// (déjà connecté à un autre), c'est ici qu'on ouvre l'accueil du nouveau.
Future<bool> enterAccount(BuildContext context, Future<bool> Function(AuthNotifier auth) signIn, {bool adding = false}) async {
  final router = GoRouter.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final done = await signIn(container.read(authProvider.notifier));
  if (done && adding) {
    router.go(AfterLogin.home(AfterLogin.take(), container.read(authProvider).valueOrNull?.isSupplier ?? false));
  }
  return done;
}

Future<String?> runSocialAuth(BuildContext context, String provider, {bool adding = false}) async {
  final p = provider.toLowerCase();
  try {
    if (p == 'google') {
      final idToken = await signInWithGoogleNative(choose: adding);
      if (idToken == null) return null; // annulé
      if (!context.mounted) return null;
      await enterAccount(context, (a) => a.signInWithGoogle(idToken), adding: adding);
    } else {
      final result = await FlutterWebAuth2.authenticate(
        url: '${AppConfig.apiBaseUrl}/auth/$p/start/?platform=mobile',
        callbackUrlScheme: 'groshop',
      );
      final code = Uri.parse(result).queryParameters['code'];
      if (code == null) throw Exception('code manquant');
      if (!context.mounted) return null;
      await enterAccount(context, (a) => a.exchangeSocialCode(code), adding: adding);
    }
    return null;
  } on PlatformException catch (e) {
    if (e.code == 'CANCELED') return null; // fenêtre fermée par l'utilisateur
    debugPrint('SOCIAL $p ERR >>> $e');
    return _socialFail(p);
  } catch (e) {
    debugPrint('SOCIAL $p ERR >>> $e');
    return _socialFail(p);
  }
}

String _socialFail(String p) => p == 'google'
    ? 'Connexion Google impossible. Réessayez.'
    : 'Connexion Facebook impossible. Réessayez.';

// ═══════════════ Champ de saisie (bordure + halo au focus) ═══════════════

class AuthTextField extends StatefulWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.focusNode,
    this.invalid = false,
    this.obscure = false,
    this.suffix,
    this.prefixText,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String? label;
  final String? hint;
  final FocusNode? focusNode;
  final bool invalid;
  final bool obscure;
  final Widget? suffix;
  final String? prefixText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<AuthTextField> {
  late final FocusNode _focus;
  late final bool _ownsFocus;

  @override
  void initState() {
    super.initState();
    _ownsFocus = widget.focusNode == null;
    _focus = widget.focusNode ?? FocusNode();
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    if (_ownsFocus) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    final borderColor = widget.invalid
        ? AuthUI.red
        : focused
            ? AppColors.primary
            : AuthUI.border;
    final ring = widget.invalid
        ? AuthUI.red.withOpacity(0.14)
        : AppColors.primary.withOpacity(0.16);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Text(widget.label!,
                style: authText(13, weight: FontWeight.w600)),
          ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 50,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
            boxShadow:
                focused ? [BoxShadow(color: ring, spreadRadius: 4)] : const [],
          ),
          child: Row(
            children: [
              if (widget.prefixText != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 14),
                  child: Text(widget.prefixText!, style: authText(15)),
                ),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  obscureText: widget.obscure,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  autofillHints: widget.autofillHints,
                  inputFormatters: widget.inputFormatters,
                  textCapitalization: widget.textCapitalization,
                  autocorrect: false,
                  enableSuggestions: !widget.obscure &&
                      widget.keyboardType != TextInputType.emailAddress,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  cursorColor: AppColors.primary,
                  style: authText(16),
                  decoration: InputDecoration(
                    hintText: trn(widget.hint),
                    hintStyle: authText(15, color: AuthUI.muted),
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: EdgeInsetsDirectional.only(
                      start: widget.prefixText != null ? 8 : 14,
                      end: widget.suffix != null ? 0 : 14,
                    ),
                  ),
                ),
              ),
              if (widget.suffix != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 2),
                  child: widget.suffix,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Œil afficher / masquer le mot de passe.
class AuthEyeToggle extends StatelessWidget {
  const AuthEyeToggle({super.key, required this.shown, required this.onTap});
  final bool shown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tr(shown ? 'Masquer le mot de passe' : 'Afficher le mot de passe'),
      icon: Icon(
        shown ? GsIcons.eyeOff : GsIcons.eye,
        size: 20,
        color: AuthUI.muted,
      ),
    );
  }
}

// ═══════════════ Erreurs ═══════════════

/// Erreur sous un champ (rouge, petite icône).
class AuthFieldError extends StatelessWidget {
  const AuthFieldError(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(GsIcons.circleAlert, size: 14, color: AuthUI.red),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(message,
                style: authText(12.5,
                    weight: FontWeight.w600, color: AuthUI.red)),
          ),
        ],
      ),
    );
  }
}

/// Bandeau d'erreur général (rouge clair).
class AuthErrorBox extends StatelessWidget {
  const AuthErrorBox(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AuthUI.redSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AuthUI.red.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          const Icon(GsIcons.circleAlert, size: 16, color: AuthUI.red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style:
                    authText(13, weight: FontWeight.w600, color: AuthUI.red)),
          ),
        ],
      ),
    );
  }
}

// ═══════════════ Boutons ═══════════════

class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.radius = 10,
    this.height = 50,
    this.glow = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final double radius;
  final double height;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: glow && enabled
            ? [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: ElevatedButton(
        onPressed: enabled ? onPressed : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          disabledBackgroundColor: AuthUI.disabled,
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius)),
        ),
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : Text(label,
                style: authText(15,
                    weight: FontWeight.w700, color: Colors.white)),
      ),
    );
  }
}

class AuthOutlineButton extends StatelessWidget {
  const AuthOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AuthUI.text,
          side: const BorderSide(color: AuthUI.border),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        child: Row(
          children: [
            if (icon != null)
              SizedBox(
                  width: 22,
                  child: Align(alignment: AlignmentDirectional.centerStart, child: icon)),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: authText(14.5, weight: FontWeight.w600)),
              ),
            ),
            if (icon != null) const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }
}

class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({
    super.key,
    this.label = 'ou',
    this.margin = const EdgeInsets.symmetric(vertical: 20),
  });
  final String label;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Row(
        children: [
          Expanded(child: Container(height: 1, color: AuthUI.divider)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(label, style: authText(12.5, color: AuthUI.muted)),
          ),
          Expanded(child: Container(height: 1, color: AuthUI.divider)),
        ],
      ),
    );
  }
}

// ═══════════════ Logos ═══════════════

/// « G » Google multicolore, dessiné (aucun asset requis).
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GooglePainter());
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.2;
    final r = (s - stroke) / 2;
    final c = Offset(s / 2, s / 2);
    final rect = Rect.fromCircle(center: c, radius: r);
    double deg(double d) => d * math.pi / 180;
    Paint arc(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    const blue = Color(0xFF4285F4);
    canvas.drawArc(rect, deg(0), deg(46), false, arc(blue));
    canvas.drawArc(rect, deg(45), deg(91), false, arc(const Color(0xFF34A853)));
    canvas.drawArc(rect, deg(135), deg(76), false, arc(const Color(0xFFFBBC05)));
    canvas.drawArc(rect, deg(210), deg(110), false, arc(const Color(0xFFEA4335)));
    canvas.drawRect(
      Rect.fromLTRB(c.dx, c.dy - stroke / 2, c.dx + r + stroke / 2, c.dy + stroke / 2),
      Paint()..color = blue,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class FacebookLogo extends StatelessWidget {
  const FacebookLogo({super.key, this.size = 20});
  final double size;

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.facebook, size: size, color: const Color(0xFF1877F2));
}

// ═══════════════ Puce « email + Modifier » ═══════════════

class AuthEmailChip extends StatelessWidget {
  const AuthEmailChip({super.key, required this.email, required this.onEdit});
  final String email;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AuthUI.divider),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
                color: AuthUI.primarySoft, shape: BoxShape.circle),
            child: const Icon(GsIcons.user,
                size: 16, color: AppColors.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: authText(14, weight: FontWeight.w500)),
          ),
          TextButton(
            onPressed: onEdit,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text('Modifier',
                style: authText(13,
                    weight: FontWeight.w700, color: AppColors.primary)),
          ),
        ],
      ),
    );
  }
}

// ═══════════════ Mentions légales (bas de l'écran de connexion) ═══════════════

class AuthLegalFooter extends StatefulWidget {
  const AuthLegalFooter({super.key});
  @override
  State<AuthLegalFooter> createState() => _AuthLegalFooterState();
}

class _AuthLegalFooterState extends State<AuthLegalFooter> {
  late final _terms = TapGestureRecognizer()..onTap = () => openWebPage('/cgu');
  late final _privacy = TapGestureRecognizer()
    ..onTap = () => openWebPage('/confidentialite');

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final link = authText(11.5,
        color: AuthUI.sub, decoration: TextDecoration.underline, height: 1.55);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          28, 24, 28, 20 + MediaQuery.viewPaddingOf(context).bottom),
      child: Text.rich(
        TextSpan(
          style: authText(11.5, color: AuthUI.muted, height: 1.55),
          children: [
            const TextSpan(text: 'En continuant, vous acceptez les '),
            TextSpan(text: 'Conditions', style: link, recognizer: _terms),
            const TextSpan(text: ' et la '),
            TextSpan(
                text: 'Politique de confidentialité',
                style: link,
                recognizer: _privacy),
            const TextSpan(text: ' de GROSHOP.'),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

// ═══════════════ Force du mot de passe (inscription) ═══════════════

class PasswordStrength extends StatelessWidget {
  const PasswordStrength({super.key, required this.password});
  final String password;

  static const _labels = ['Faible', 'Moyen', 'Bon', 'Fort'];
  static const _colors = [
    Color(0xFFEF4444),
    Color(0xFFF97316),
    Color(0xFFEAB308),
    Color(0xFF22C55E),
  ];

  int get _score {
    var s = 0;
    if (password.length >= 8) s++;
    if (RegExp(r'[a-z]').hasMatch(password) &&
        RegExp(r'[A-Z]').hasMatch(password)) s++;
    if (RegExp(r'\d').hasMatch(password)) s++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) s++;
    if (password.length < 8) s = math.min(s, 1);
    return s.clamp(1, 4);
  }

  @override
  Widget build(BuildContext context) {
    if (password.isEmpty) return const SizedBox.shrink();
    final score = _score;
    final color = _colors[score - 1];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 4,
                decoration: BoxDecoration(
                  color: i < score ? color : AuthUI.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
          const SizedBox(width: 10),
          SizedBox(
            width: 44,
            child: Text(_labels[score - 1],
                style: authText(11.5, weight: FontWeight.w600, color: color)),
          ),
        ],
      ),
    );
  }
}

/// Langue de l'app, en haut des pages de connexion et d'inscription.
class AuthLangPill extends StatelessWidget {
  const AuthLangPill({super.key, required this.onTap, this.light = false});
  final VoidCallback onTap;

  /// Sur fond orange : pastille claire transparente.
  final bool light;

  @override
  Widget build(BuildContext context) {
    final fg = light ? Colors.white : AuthUI.text;
    return Material(
      color: light ? Colors.white.withOpacity(0.18) : Colors.white,
      shape: StadiumBorder(side: BorderSide(color: light ? Colors.white.withOpacity(0.35) : AuthUI.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(GsIcons.globe, size: 16, color: fg, semanticLabel: tr('Langue')),
            const SizedBox(width: 6),
            Text.raw(I18n.lang.value.toUpperCase(), style: authText(13, weight: FontWeight.w600, color: fg)),
            const SizedBox(width: 4),
            Icon(GsIcons.chevronDown, size: 14, color: fg),
          ]),
        ),
      ),
    );
  }
}
