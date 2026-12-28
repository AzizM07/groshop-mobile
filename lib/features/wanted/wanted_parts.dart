import 'dart:typed_data';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/after_login.dart';
import '../../core/theme.dart';
import '../../core/tn_phone.dart';
import '../../data/api/requests_api.dart';
import '../../state/auth_provider.dart';
import '../auth/auth_widgets.dart' show GoogleLogo, runSocialAuth;

const wOrange = Color(0xFFFF8A00);
const wInk = Color(0xFF2A2D34);
const wSub = Color(0xFF5C616A);
const wRed = Color(0xFFC81E3A);
const wPlum = Color(0xFFA427C2);
const wGreen = Color(0xFF15803D);
const wBrand = LinearGradient(colors: [Color(0xFFFF9A2E), Color(0xFFFF6F5E), Color(0xFFD94BE0)], stops: [0, .48, 1]);
const wPale = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF3E6), Color(0xFFFFEFF1), Color(0xFFF7EBFC)], stops: [0, .55, 1]);
const wTint = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF1E0), Color(0xFFFFEAF0)]);

TextStyle wText(double size, {FontWeight w = FontWeight.w400, Color c = wInk, double h = 1.35, double ls = 0}) =>
    AppTheme.body(size: size, weight: w, color: c).copyWith(height: h, letterSpacing: ls);

int wInt(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
double wNum(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

/// Ce qui attend pendant que la personne se connecte : sa demande, ou le prix d'un fournisseur.
class WantedDraft {
  static ({Json fields, Uint8List? photo})? request;
  static ({String requestId, Json fields, Uint8List? photo})? offer;
}

/// Message clair pour chaque refus du serveur.
String wantedMessage(Object e) {
  if (e is! WantedError) return "Ça n'a pas marché. Vérifiez votre connexion et réessayez.";
  const known = {
    'contact': "Pas de numéro, d'e-mail ou de lien dans la demande : vos coordonnées restent cachées.",
    'limit': 'Vous avez déjà plusieurs demandes ouvertes. Fermez-en une pour continuer.',
    'already': 'Vous avez déjà répondu à cette demande.',
    'full': 'Cette demande a déjà toutes ses réponses.',
    'closed': "Cette demande n'est plus ouverte.",
    'filled': 'Vous avez déjà toute la quantité demandée.',
    'address_required': 'Ajoutez votre adresse de livraison.',
    'own': "C'est votre propre demande.",
    'cooldown': 'Attendez une minute avant de demander un autre code.',
    'sms_failed': "Le SMS n'est pas parti. Vérifiez le numéro et réessayez.",
    'wrong_code': 'Code incorrect.',
    'expired': 'Ce code a expiré. Demandez-en un autre.',
    'too_many': "Trop d'essais. Demandez un autre code.",
    'email': 'E-mail invalide. Exemple : nom@gmail.com',
    'phone': 'Numéro invalide : 8 chiffres, ex. 22 123 456.',
    'quantity': 'Indiquez la quantité.',
    'city': 'Indiquez votre ville.',
    'price': 'Indiquez votre prix.',
    'photo': 'Photo illisible. Essayez une autre image.',
  };
  if (known[e.code] != null) return known[e.code]!;
  if (e.status == 429) return "Trop d'essais. Réessayez un peu plus tard.";
  return e.message.isNotEmpty ? e.message : "Ça n'a pas marché. Vérifiez votre connexion et réessayez.";
}

class WProblem extends StatelessWidget {
  final String text;
  const WProblem(this.text, {super.key});
  @override
  Widget build(BuildContext context) => text.isEmpty
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 10), child: Text(text, style: wText(15, c: wRed, h: 1.4)));
}

/// Gros bouton orange (ou doux, crème).
class WButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool soft, wide;
  final IconData? icon;
  const WButton(this.label, {super.key, this.onTap, this.soft = false, this.wide = true, this.icon});
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .55 : 1,
        child: Material(
          color: soft ? const Color(0xFFFFF1E3) : wOrange,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: wide ? double.infinity : null,
              constraints: BoxConstraints(minHeight: soft ? 50 : 54),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (icon != null) ...[Icon(icon, size: 18, color: soft ? wInk : Colors.white), const SizedBox(width: 8)],
                Flexible(
                  child: Text(label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: wText(soft ? 16 : 17.5, w: soft ? FontWeight.w500 : FontWeight.w600, c: soft ? wInk : Colors.white, h: 1.2)),
                ),
              ]),
            ),
          ),
        ),
      );
}

class WLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color color;
  const WLink(this.label, this.onTap, {super.key, this.color = wPlum});
  @override
  Widget build(BuildContext context) => TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 42)),
      child: Text(label, style: wText(15, w: FontWeight.w600, c: color)));
}

/// Champ blanc arrondi avec son nom au-dessus.
class WField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboard;
  final bool plain, ltr;
  final int max;
  final Iterable<String>? autofill;
  final ValueChanged<String>? onChanged;
  final TextCapitalization caps;
  const WField(this.label, this.controller,
      {super.key, this.hint, this.keyboard, this.plain = false, this.ltr = false, this.max = 120, this.autofill, this.onChanged, this.caps = TextCapitalization.sentences});

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder b(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(plain ? 18 : 16), borderSide: BorderSide(color: c, width: w));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: wText(15, w: FontWeight.w500)),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        keyboardType: keyboard,
        onChanged: onChanged,
        autofillHints: autofill,
        textCapitalization: keyboard == null ? caps : TextCapitalization.none,
        textDirection: ltr ? TextDirection.ltr : null,
        inputFormatters: [
          LengthLimitingTextInputFormatter(max),
          if (keyboard == TextInputType.number) FilteringTextInputFormatter.digitsOnly,
        ],
        style: wText(17, h: 1.2),
        decoration: InputDecoration(
          hintText: hint == null ? null : tr(hint!),
          hintStyle: wText(16, c: const Color(0xFF6B7078), h: 1.2),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          enabledBorder: b(plain ? Colors.transparent : const Color(0xFFD9C3CC)),
          focusedBorder: b(const Color(0xFFC23BE0), 1.6),
        ),
      ),
    ]);
  }
}

class WPhoto extends StatelessWidget {
  final String? url;
  final Uint8List? bytes;
  final double height, radius;
  final double? width;
  const WPhoto({super.key, this.url, this.bytes, required this.height, this.width, this.radius = 0});
  @override
  Widget build(BuildContext context) {
    const none = Center(child: Icon(GsIcons.camera, size: 36, color: Color(0xFFC9793C)));
    final px = ((width ?? MediaQuery.sizeOf(context).width) * MediaQuery.devicePixelRatioOf(context)).round().clamp(80, 1200);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        height: height,
        width: width ?? double.infinity,
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFFFE3CB), Color(0xFFFFD9E4)])),
        child: bytes != null
            ? Image.memory(bytes!, fit: BoxFit.cover, cacheWidth: px, gaplessPlayback: true)
            : (url ?? '').isEmpty
                ? none
                : CachedNetworkImage(
                    cacheManager: AppImageCache.instance, imageUrl: url!, fit: BoxFit.cover, memCacheWidth: px,
                    placeholder: (_, __) => const SizedBox.shrink(), errorWidget: (_, __, ___) => none),
      ),
    );
  }
}

/// Galerie ou appareil photo → photo réduite (1400 px), prête à envoyer.
Future<Uint8List?> pickWantedPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 6),
        ListTile(leading: const Icon(GsIcons.camera), title: const Text('Prendre une photo'), onTap: () => Navigator.pop(c, ImageSource.camera)),
        ListTile(leading: const Icon(GsIcons.images), title: const Text('Choisir dans la galerie'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        const SizedBox(height: 6),
      ]),
    ),
  );
  if (source == null) return null;
  final x = await ImagePicker().pickImage(source: source, imageQuality: 84, maxWidth: 1400, maxHeight: 1400);
  return x?.readAsBytes();
}

/// E-mail et numéro, tous les deux obligatoires sans compte.
class WGuest {
  final email = TextEditingController(), phone = TextEditingController();
  String get problem => !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(email.text.trim())
      ? 'E-mail invalide. Exemple : nom@gmail.com'
      : !isValidTnPhone(phone.text)
          ? 'Numéro invalide : 8 chiffres, ex. 22 123 456.'
          : '';
  Json get fields => {'email': email.text.trim(), 'phone': phone.text.trim()};
  void dispose() {
    email.dispose();
    phone.dispose();
  }

  List<Widget> inputs(VoidCallback changed) => [
        WField('Votre e-mail', email, hint: 'nom@gmail.com', keyboard: TextInputType.emailAddress, ltr: true, max: 254,
            autofill: const [AutofillHints.email], onChanged: (_) => changed()),
        const SizedBox(height: 10),
        WField('Votre téléphone', phone, hint: '22 123 456', keyboard: TextInputType.phone, ltr: true, max: 16,
            autofill: const [AutofillHints.telephoneNumber], onChanged: (_) => changed()),
      ];
}

class WOr extends StatelessWidget {
  const WOr({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          const Expanded(child: Divider(height: 1, color: Color(0xFFE9DDE2))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('ou', style: wText(15, c: wSub))),
          const Expanded(child: Divider(height: 1, color: Color(0xFFE9DDE2))),
        ]),
      );
}

class WGoogle extends ConsumerStatefulWidget {
  /// Appelé une fois le compte connecté.
  final VoidCallback onDone;
  const WGoogle({super.key, required this.onDone});
  @override
  ConsumerState<WGoogle> createState() => _WGoogleState();
}

class _WGoogleState extends ConsumerState<WGoogle> {
  bool _busy = false;
  String _error = '';
  Future<void> _go() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await runSocialAuth(context, 'google');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err ?? '';
    });
    if (err == null && (ref.read(authProvider).valueOrNull?.isAuthenticated ?? false)) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton(
          onPressed: _busy ? null : _go,
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              side: const BorderSide(color: Color(0xFFD5D9DF)),
              backgroundColor: Colors.white,
              shape: const StadiumBorder()),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const GoogleLogo(size: 20),
            const SizedBox(width: 10),
            Flexible(child: Text('Continuer avec Google', maxLines: 1, overflow: TextOverflow.ellipsis, style: wText(16.5, w: FontWeight.w500))),
          ]),
        ),
        WProblem(_error),
      ]);
}

/// « Dernière étape » : Google, ou e-mail + numéro ([guest]), ou compte existant.
/// Renvoie 'account' (connecté), les coordonnées (sans compte), ou null (fermé).
Future<Object?> showConnectSheet(BuildContext context,
        {required String title, required String text, required bool guest, required String back, VoidCallback? beforeLogin}) =>
    showModalBottomSheet<Object>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _ConnectSheet(title: title, text: text, guest: guest, back: back, beforeLogin: beforeLogin),
    );

class _ConnectSheet extends StatefulWidget {
  final String title, text, back;
  final bool guest;
  final VoidCallback? beforeLogin;
  const _ConnectSheet({required this.title, required this.text, required this.guest, required this.back, this.beforeLogin});
  @override
  State<_ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends State<_ConnectSheet> {
  final _guest = WGuest();
  String _error = '';

  @override
  void dispose() {
    _guest.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(widget.title, style: wText(24, w: FontWeight.w600, h: 1.2, ls: -.6))),
                TextButton(onPressed: () => Navigator.pop(context), child: Text('Annuler', style: wText(15, w: FontWeight.w500, c: wSub))),
              ]),
              Text(widget.text, style: wText(16, c: wSub, h: 1.45)),
              const SizedBox(height: 16),
              WGoogle(onDone: () => Navigator.pop(context, 'account')),
              if (widget.guest) ...[
                const WOr(),
                ..._guest.inputs(() => setState(() => _error = '')),
                WProblem(_error),
                const SizedBox(height: 14),
                WButton('Publier ma demande', onTap: () {
                  final p = _guest.problem;
                  p.isEmpty ? Navigator.pop(context, _guest.fields) : setState(() => _error = p);
                }),
              ],
              const SizedBox(height: 4),
              Center(
                child: WLink("J'ai un compte avec e-mail", () {
                  final host = Navigator.of(context, rootNavigator: true).context;
                  widget.beforeLogin?.call();
                  Navigator.pop(context);
                  AfterLogin.open(host, widget.back);
                }),
              ),
            ]),
          ),
        ),
      );
}

/// Étiquette de l'état d'une demande.
(String, Color)? wantedTag(Json r) {
  if (r['status'] == 'expired') return ('Terminée', wSub);
  if (r['status'] == 'filled') return ('Quantité trouvée', wGreen);
  if (r['mine'] == true) return ('Ma demande', wPlum);
  if (r['answered'] == true) return ('Vous avez répondu', wGreen);
  if (r['urgent'] == true) return ('Urgent', wRed);
  if (wInt(r['offers_count']) == 0) return ('Soyez le premier', const Color(0xFFB84600));
  return null;
}
