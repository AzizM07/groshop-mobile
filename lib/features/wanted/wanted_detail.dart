import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/after_login.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/links.dart';
import '../../data/api/api_client.dart';
import '../../data/api/requests_api.dart';
import '../../state/auth_provider.dart';
import '../messages/open_shop_chat.dart';
import 'wanted_parts.dart';

const _delays = [('stock', 'En stock'), ('days3', '3 jours'), ('week', '1 semaine')];
String _delayOf(dynamic k) => _delays.where((d) => d.$1 == k).firstOrNull?.$2 ?? '';
String _sellerOf(dynamic k) => switch (k) {
      'verified' => 'Boutique vérifiée',
      'shop' => 'Boutique GROSHOP',
      _ => 'Nouveau fournisseur',
    };
String _hasOf(int have, int need) => have >= need ? 'Toute la quantité' : '${thousands(have)} pièces sur ${thousands(need)}';

/// Une demande : le fournisseur envoie son prix, l'acheteur lit ses réponses.
/// Se ferme avec true quand on veut voir d'autres demandes.
class WantedDetail extends ConsumerStatefulWidget {
  final String id;
  final Json? seed;
  const WantedDetail({super.key, required this.id, this.seed});
  @override
  ConsumerState<WantedDetail> createState() => _WantedDetailState();
}

class _WantedDetailState extends ConsumerState<WantedDetail> {
  late Json? _r = widget.seed;
  String? _error;
  Json? _sent; // prix envoyé à l'instant
  bool _answeredHere = false;
  Json? _pick; // réponse que l'acheteur accepte
  Timer? _poll;

  RequestsApi get _api => ref.read(requestsApiProvider);

  @override
  void initState() {
    super.initState();
    _load(first: true);
    WantedStore.offers().then((l) {
      if (mounted && l.any((o) => o.$2 == widget.id)) setState(() => _answeredHere = true);
    });
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_r?['mine'] == true && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) _load();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool first = false}) async {
    try {
      final r = await _api.get(widget.id);
      if (!mounted) return;
      setState(() {
        _r = r;
        _error = null;
      });
      if (first && r['mine'] != true) _api.track('open_request', widget.id);
    } catch (e) {
      if (!mounted) return;
      if (e is WantedError && e.status == 404) {
        setState(() {
          _r = null;
          _error = "Cette demande n'est plus disponible.";
        });
      } else if (_r == null) {
        setState(() => _error = "Ça n'a pas marché. Vérifiez votre connexion et réessayez.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final h = MediaQuery.sizeOf(context).height;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(children: [
          if (r == null)
            Center(
              child: _error == null
                  ? const CircularProgressIndicator(color: wOrange)
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, textAlign: TextAlign.center, style: wText(17, h: 1.5)),
                        const SizedBox(height: 14),
                        WButton("Voir d'autres demandes", wide: false, onTap: () => Navigator.pop(context, true)),
                      ]),
                    ),
            )
          else
            CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Stack(clipBehavior: Clip.none, children: [
                    WPhoto(url: r['image_url']?.toString(), height: (h * .34).clamp(200.0, 330.0)),
                    Positioned(
                      left: 0, right: 0, bottom: -1,
                      child: Container(
                        height: 27,
                        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
                      ),
                    ),
                  ]),
                ),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.paddingOf(context).bottom),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text.raw('${r['name'] ?? ''}', style: wText(24, w: FontWeight.w600, h: 1.2, ls: -.6)),
                      const SizedBox(height: 4),
                      Text.raw(
                          '${tr('${thousands(wInt(r['quantity']))} pièces')}. ${tr(r['mine'] == true ? 'Votre demande, livraison à ${r['city']}' : 'Un acheteur à ${r['city']}')}',
                          style: wText(15, c: wSub)),
                      const SizedBox(height: 14),
                      Expanded(child: _content(r)),
                    ]),
                  ),
                ),
              ],
            ),
          PositionedDirectional(
            start: 14,
            top: MediaQuery.paddingOf(context).top + 10,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              elevation: 1,
              shadowColor: const Color(0x55000000),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => _pick != null ? setState(() => _pick = null) : Navigator.pop(context),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 11, 18, 11),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(GsIcons.chevronLeft, size: 18, color: wInk),
                    const SizedBox(width: 2),
                    Text('Retour', style: wText(15, w: FontWeight.w500, h: 1.3)),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _content(Json r) {
    if (r['mine'] == true) {
      if (_pick != null) {
        return _Confirm(
          r: r,
          offer: _pick!,
          onBack: () => setState(() => _pick = null),
          onDone: () {
            setState(() => _pick = null);
            _load();
          },
        );
      }
      if (r['offers'] is! List) return const Align(alignment: Alignment.topCenter, child: LinearProgressIndicator(color: wOrange));
      return _Offers(r: r, refresh: _load, onPick: _accept);
    }
    if (_sent != null || r['answered'] == true || _answeredHere) {
      return _Sent(r: r, sent: _sent, onNext: () => Navigator.pop(context, true));
    }
    if (r['status'] != 'open' || wInt(r['offers_count']) >= max(1, wInt(r['max_offers']))) {
      return Text('Cette demande a déjà toutes ses réponses.', style: wText(16, c: wSub, h: 1.5));
    }
    return _Answer(
      r: r,
      onSent: (s) {
        setState(() => _sent = s);
        _load();
      },
    );
  }

  Future<void> _accept(Json offer) async {
    if (!(ref.read(authProvider).valueOrNull?.isAuthenticated ?? false)) {
      final who = await showConnectSheet(context,
          title: 'Pour commander',
          text: 'Connectez-vous pour suivre la commande et parler au fournisseur.',
          guest: false,
          back: '/je-cherche?d=${widget.id}');
      if (who != 'account' || !mounted) return;
    }
    await _api.claimAll(supplier: false); // demande publiée avec un numéro : elle passe d'abord sur le compte
    if (mounted) setState(() => _pick = offer);
  }
}

// ═════════════ Fournisseur : répondre ═════════════

class _Answer extends ConsumerStatefulWidget {
  final Json r;
  final ValueChanged<Json> onSent;
  const _Answer({required this.r, required this.onSent});
  @override
  ConsumerState<_Answer> createState() => _AnswerState();
}

class _AnswerState extends ConsumerState<_Answer> {
  final _price = TextEditingController(), _name = TextEditingController(), _code = TextEditingController();
  late final _have = TextEditingController(text: '${wInt(widget.r['quantity'])}');
  final _guest = WGuest();
  String _delay = 'stock', _error = '', _token = '';
  Uint8List? _photo;
  int _step = 1;
  bool _busy = false;

  RequestsApi get _api => ref.read(requestsApiProvider);
  String get _id => '${widget.r['id']}';
  int get _need => wInt(widget.r['quantity']);
  double get _value => double.tryParse(_price.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.')) ?? 0;
  int get _qty => int.tryParse(_have.text) ?? 0;
  bool get _logged => ref.read(authProvider).valueOrNull?.isAuthenticated ?? false;

  @override
  void initState() {
    super.initState();
    final d = WantedDraft.offer;
    if (d != null && d.requestId == _id) {
      // Il s'est connecté à la dernière étape : son prix part tout seul
      WantedDraft.offer = null;
      _price.text = '${d.fields['price']}'.replaceAll('.', ',');
      _have.text = '${d.fields['quantity']}';
      _delay = '${d.fields['delay']}';
      _photo = d.photo;
      if (_logged) WidgetsBinding.instance.addPostFrameCallback((_) => _send());
    }
  }

  @override
  void dispose() {
    for (final c in [_price, _name, _code, _have]) {
      c.dispose();
    }
    _guest.dispose();
    super.dispose();
  }

  void _clear() => setState(() => _error = '');

  void _bump(int dir) {
    final p = dir < 0 ? _value - .01 : _value;
    final step = p < 5 ? .1 : p < 50 ? .5 : p < 200 ? 1.0 : 5.0;
    final next = max(0, ((_value + dir * step) * 100).round() / 100);
    _price.text = next > 0 ? next.toStringAsFixed(2).replaceAll('.', ',') : '';
    _clear();
  }

  Json get _fields => {'price': _value, 'quantity': _have.text, 'delay': _delay};

  Json _summary(String seller, [String? name]) =>
      {'price': _value, 'delay': _delay, 'have': _qty, 'photo': _photo, 'seller': seller, if (name != null) 'name': name};

  Future<void> _send([Json me = const {}]) async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final d = await _api.answer(_id, {..._fields, ...me}, photo: _photo);
      if (d['status'] == 'code') {
        _token = '${d['token']}';
        if (mounted) setState(() => _step = 3);
      } else {
        if (me.isNotEmpty) await WantedStore.rememberOffer('${d['token']}', _id);
        if (mounted) return widget.onSent(_summary('${d['seller']}', me['name'] as String?));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = wantedMessage(e);
          if (me.isEmpty) _step = 1;
        });
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  void _next() {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (_value <= 0) return setState(() => _error = 'Indiquez votre prix.');
    if (_qty < 1) return setState(() => _error = 'Indiquez la quantité que vous avez.');
    _api.track('price_done', _id);
    if (_logged) {
      _send();
    } else {
      setState(() {
        _error = '';
        _step = 2;
      });
    }
  }

  void _sendAsGuest() {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final p = _name.text.trim().length < 2 ? 'Indiquez votre nom ou celui du magasin.' : _guest.problem;
    if (p.isNotEmpty) return setState(() => _error = p);
    _send({..._guest.fields, 'name': _name.text.trim()});
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await _api.confirm(_token, code: _code.text.trim());
      await WantedStore.rememberOffer(_token, _id);
      if (mounted) return widget.onSent(_summary('new', _name.text.trim()));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = wantedMessage(e);
        });
      }
    }
  }

  Future<void> _resend() async {
    setState(() => _error = '');
    try {
      await _api.confirm(_token);
    } catch (e) {
      if (mounted) setState(() => _error = wantedMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) => switch (_step) { 3 => _codeStep(), 2 => _whoStep(), _ => _priceStep() };

  Widget _codeStep() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Entrez le code reçu par SMS', style: wText(17, w: FontWeight.w600)),
        const SizedBox(height: 4),
        Text.raw(_guest.phone.text, textDirection: TextDirection.ltr, style: wText(15, c: wSub)),
        const SizedBox(height: 14),
        TextField(
          controller: _code,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          onChanged: (_) => _clear(),
          style: wText(28, w: FontWeight.w600, ls: 8),
          decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(16))),
        ),
        Align(alignment: AlignmentDirectional.centerStart, child: WLink('Renvoyer le code', _resend)),
        WProblem(_error),
        const Spacer(),
        const SizedBox(height: 14),
        WButton('Confirmer', onTap: _busy || _code.text.length < 6 ? null : _confirm),
      ]);

  Widget _whoStep() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Pas de boutique ? Répondez quand même.', style: wText(17, w: FontWeight.w600)),
        const SizedBox(height: 4),
        Text("Pour vous contacter, l'acheteur voit votre nom, votre e-mail et votre numéro.", style: wText(15, c: wSub, h: 1.45)),
        const SizedBox(height: 12),
        WGoogle(onDone: _send),
        const WOr(),
        WField('Votre nom ou celui du magasin', _name, autofill: const [AutofillHints.organizationName], onChanged: (_) => _clear()),
        const SizedBox(height: 10),
        ..._guest.inputs(_clear),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: WLink("J'ai un compte avec e-mail", () {
            WantedDraft.offer = (requestId: _id, fields: _fields, photo: _photo);
            AfterLogin.open(context, '/je-cherche?d=$_id');
          }),
        ),
        WProblem(_error),
        const Spacer(),
        const SizedBox(height: 12),
        Row(children: [
          WButton('Retour', soft: true, wide: false, onTap: () => setState(() => (_step = 1, _error = ''))),
          const SizedBox(width: 8),
          Expanded(child: WButton(_busy ? 'Envoi…' : 'Envoyer ${money(_value)} TND', onTap: _busy ? null : _sendAsGuest)),
        ]),
      ]);

  Widget _priceStep() {
    Widget round(IconData i, int dir, String label) => Semantics(
          button: true,
          label: tr(label),
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _bump(dir),
                child: SizedBox(width: 50, height: 50, child: Icon(i, size: 22, color: const Color(0xFFD95F00)))),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(gradient: wTint, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          Text('Votre prix par pièce, livraison comprise', textAlign: TextAlign.center, style: wText(15, w: FontWeight.w500)),
          const SizedBox(height: 4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(children: [
              round(GsIcons.minus, -1, 'Baisser le prix'),
              Expanded(
                child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Flexible(
                    child: IntrinsicWidth(
                      child: TextField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.center,
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')), LengthLimitingTextInputFormatter(9)],
                        onChanged: (_) => _clear(),
                        style: wText(36, w: FontWeight.w600, h: 1.15, ls: -1.2),
                        decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            hintText: '0,00',
                            hintStyle: wText(36, w: FontWeight.w600, c: const Color(0xFFBDA9A9), h: 1.15, ls: -1.2)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text.raw('TND', style: wText(16, w: FontWeight.w500)),
                ]),
              ),
              round(GsIcons.plus, 1, 'Augmenter le prix'),
            ]),
          ),
          const SizedBox(height: 4),
          Text('Total ${money(_value * min(_qty, _need))} TND', style: wText(14, c: wSub)),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        for (final (i, d) in _delays.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _delay = d.$1),
              child: Container(
                height: 46,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(23),
                    border: Border.all(color: _delay == d.$1 ? wOrange : const Color(0xFFF1DFE4), width: 2)),
                child: Text(d.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: wText(15, w: FontWeight.w500, h: 1.1)),
              ),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 12),
      Row(children: [
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 72),
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFF1DFE4), width: 2)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text("Quantité que j'ai", maxLines: 1, overflow: TextOverflow.ellipsis, style: wText(14, c: wSub, h: 1.2)),
                TextField(
                  controller: _have,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
                  onChanged: (_) => _clear(),
                  style: wText(22, w: FontWeight.w600, h: 1.2),
                  decoration: const InputDecoration(
                      isDense: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.only(top: 3)),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () async {
                try {
                  final b = await pickWantedPhoto(context);
                  if (b != null && mounted) setState(() => _photo = b);
                } catch (_) {
                  if (mounted) setState(() => _error = 'Photo illisible. Essayez une autre image.');
                }
              },
              child: _photo != null
                  ? WPhoto(bytes: _photo, height: 72, radius: 20)
                  : Container(
                      constraints: const BoxConstraints(minHeight: 72),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                          color: const Color(0xFFFFF9F4),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFF3BE93), width: 1.5)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(GsIcons.camera, size: 22, color: Color(0xFFD95F00)),
                        const SizedBox(width: 9),
                        Flexible(
                            child: Text('Photo de votre produit', maxLines: 2, overflow: TextOverflow.ellipsis, style: wText(15, w: FontWeight.w500, h: 1.25))),
                      ]),
                    ),
            ),
          ),
        ]),
      if (_qty > 0 && _qty < _need)
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: Text("Vous proposez ${thousands(_qty)} pièces sur ${thousands(_need)}. L'acheteur peut compléter ailleurs.",
              style: wText(14, c: const Color(0xFFA84300), h: 1.4)),
        ),
      WProblem(_error),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        child: Row(children: [
          const Icon(GsIcons.lock, size: 20, color: Color(0xFFC23BE0)),
          const SizedBox(width: 10),
          Expanded(child: Text("Seul l'acheteur voit votre prix, votre nom et vos coordonnées.", style: wText(15, c: wSub, h: 1.4))),
        ]),
      ),
      const Spacer(),
      WButton(_busy ? 'Envoi…' : _logged ? 'Envoyer mon prix' : 'Continuer', onTap: _busy ? null : _next),
    ]);
  }
}

class _Sent extends ConsumerWidget {
  final Json r;
  final Json? sent;
  final VoidCallback onNext;
  const _Sent({required this.r, required this.sent, required this.onNext});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider).valueOrNull;
    final s = sent;
    final sup = auth?.supplier;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s != null ? "C'est envoyé. L'acheteur voit ceci :" : 'Vous avez déjà envoyé votre prix.', style: wText(17, w: FontWeight.w600)),
      if (s != null)
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(gradient: wTint, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            WPhoto(bytes: s['photo'] as Uint8List?, height: 78, width: 78, radius: 14),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Price(wNum(s['price']), 25),
                _OfferLines(
                    name: '${s['name'] ?? sup?.companyName ?? auth?.user?.fullName ?? ''}',
                    seller: s['seller'], delay: s['delay'], have: wInt(s['have']), need: wInt(r['quantity'])),
              ]),
            ),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text(
            sup?.isApproved ?? false
                ? "S'il accepte, la commande arrive dans votre espace fournisseur."
                : "S'il accepte, vous ouvrez votre boutique et la commande y arrive.",
            style: wText(16, c: wSub, h: 1.5)),
      ),
      if (sup == null) ...[
        WButton('Ouvrir ma boutique', soft: true, onTap: () => openExternal(context, '/devenir-fournisseur/inscription')),
        const SizedBox(height: 8),
      ],
      const Spacer(),
      WButton("Voir d'autres demandes", onTap: onNext),
    ]);
  }
}

class _Price extends StatelessWidget {
  final double value, size;
  const _Price(this.value, this.size);
  @override
  Widget build(BuildContext context) => Text.rich(
      TextSpan(text: money(value), children: [TextSpan(text: ' TND', style: wText(14, w: FontWeight.w600))]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: wText(size, w: FontWeight.w600, h: 1.15, ls: -.6));
}

class _OfferLines extends StatelessWidget {
  final String name;
  final dynamic seller, delay;
  final int have, need;
  const _OfferLines({required this.name, required this.seller, required this.delay, required this.have, required this.need});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          name.isNotEmpty ? Text.raw(name, style: wText(14, c: wSub)) : Text(_sellerOf(seller), style: wText(14, c: wSub)),
          Text(_delayOf(delay), style: wText(14, c: wSub)),
          Text(_hasOf(have, need), style: wText(14, w: FontWeight.w600)),
        ]),
      );
}

// ═════════════ Acheteur : réponses ═════════════

class _Offers extends ConsumerStatefulWidget {
  final Json r;
  final Future<void> Function() refresh;
  final Future<void> Function(Json) onPick;
  const _Offers({required this.r, required this.refresh, required this.onPick});
  @override
  ConsumerState<_Offers> createState() => _OffersState();
}

class _OffersState extends ConsumerState<_Offers> {
  bool _closing = false;
  String _error = '';

  Future<void> _run(Future<void> Function() job, VoidCallback after) async {
    setState(() => _error = '');
    try {
      await job();
      after();
    } catch (e) {
      if (mounted) setState(() => _error = wantedMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final api = ref.read(requestsApiProvider);
    final offers = (r['offers'] as List).whereType<Map>().map((o) => o.cast<String, dynamic>()).toList();
    final need = wInt(r['quantity']), left = wInt(r['remaining']);
    final open = offers.where((o) => o['status'] == 'sent').map((o) => wNum(o['price_tnd']));
    final best = open.isEmpty ? 0.0 : open.reduce(min);
    final taken = offers.any((o) => o['status'] != 'sent');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (taken && left > 0)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('Il vous manque encore ${thousands(left)} pièces.', style: wText(15, w: FontWeight.w600, c: const Color(0xFFA84300))),
        ),
      for (final o in offers) _row(o, need, left, best, api),
      if (offers.isEmpty)
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
          decoration: BoxDecoration(gradient: wTint, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                r['status'] == 'expired'
                    ? 'Cette demande est terminée, sans réponse. Publiez-la à nouveau.'
                    : 'Votre demande est en ligne. On vous prévient dès la première réponse.',
                style: wText(16, h: 1.5)),
            WLink('Voir les produits proches', () => context.push('/search?q=${Uri.encodeQueryComponent('${r['name']}')}')),
          ]),
        ),
      WProblem(_error),
      const Spacer(),
      const SizedBox(height: 10),
      if (!taken) Text("Votre nom et votre numéro restent cachés tant que vous n'avez rien accepté.", style: wText(15, c: wSub, h: 1.45)),
      Row(children: [
        if (_closing) ...[
          WLink('Oui, fermer', () => _run(() => api.close('${r['id']}'), () => Navigator.pop(context)), color: wRed),
          const SizedBox(width: 18),
          WLink('Garder', () => setState(() => _closing = false)),
        ] else
          WLink('Fermer cette demande', () => setState(() => _closing = true)),
      ]),
    ]);
  }

  Widget _row(Json o, int need, int left, double best, RequestsApi api) {
    final status = '${o['status']}';
    final hot = status != 'sent' || (left > 0 && wNum(o['price_tnd']) == best);
    final contact = o['contact'] is Map ? o['contact'] as Map : null;
    final shop = o['shop'] is Map ? o['shop'] as Map : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          color: const Color(0xFFFFF8F4),
          gradient: hot ? const LinearGradient(colors: [Color(0xFFFFE9CF), Color(0xFFFFDDE6)]) : null,
          borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(o),
              child: Row(children: [
                WPhoto(url: o['image_url']?.toString(), height: 72, width: 72, radius: 14),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _Price(wNum(o['price_tnd']), 23),
                    _OfferLines(name: '${contact?['name'] ?? ''}', seller: o['seller'], delay: o['delay'], have: wInt(o['quantity']), need: need),
                    const SizedBox(height: 2),
                    Text('Voir les détails', style: wText(14, w: FontWeight.w600, c: wPlum)),
                  ]),
                ),
              ]),
            ),
          ),
          if (status == 'sent' && left > 0) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => widget.onPick(o),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: wOrange, borderRadius: BorderRadius.circular(22)),
                child: Text('Accepter', style: wText(16, w: FontWeight.w600, c: Colors.white, h: 1.1)),
              ),
            ),
          ],
        ]),
        if (status == 'accepted')
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.raw('${tr('Commande créée : ${thousands(wInt(o['accepted_qty']))} pièces')}${shop == null ? '' : ' · ${shop['name']}'}',
                  style: wText(15, w: FontWeight.w600, c: wGreen, h: 1.4)),
              Wrap(spacing: 18, children: [
                WLink('Voir la commande', () => context.push('/commandes')),
                if (shop != null) WLink('Écrire au fournisseur', () => openShopChat(context, ref, '${shop['slug']}', name: '${shop['name']}')),
              ]),
            ]),
          ),
        if (status == 'waiting_shop')
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Accepté. Le fournisseur ouvre sa boutique, puis la commande se crée.', style: wText(15, h: 1.4)),
              WLink('Ne plus attendre', () => _run(() => api.cancelOffer('${o['id']}'), widget.refresh)),
            ]),
          ),
      ]),
    );
  }

  Future<void> _open(Json o) async {
    final ok = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => _OfferPage(r: widget.r, o: o)));
    if (ok == true && mounted) widget.onPick(o);
  }
}

/// Une réponse en entier : la photo exacte, ce que le fournisseur propose, et comment le joindre.
class _OfferPage extends ConsumerWidget {
  final Json r, o;
  const _OfferPage({required this.r, required this.o});

  Future<void> _launch(BuildContext context, WidgetRef ref, String url) async {
    ref.read(requestsApiProvider).track('contact', '${r['id']}');
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Impossible d'ouvrir la page.")));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = o['contact'] is Map ? o['contact'] as Map : null;
    final shop = o['shop'] is Map ? o['shop'] as Map : null;
    final tel = '${c?['phone'] ?? ''}'.replaceAll(RegExp(r'[^\d+]'), '');
    final local = normalizeTnPhone8(tel);
    final need = wInt(r['quantity']), have = wInt(o['quantity']);
    final img = '${o['image_url'] ?? ''}';
    final name = '${c?['name'] ?? ''}', mail = '${c?['email'] ?? ''}';
    final at = DateTime.tryParse('${o['created_at'] ?? ''}')?.toLocal();
    final can = o['status'] == 'sent' && wInt(r['remaining']) > 0;
    String two(int n) => n.toString().padLeft(2, '0');
    Widget row(String label, Widget value) => Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF4E6EA)))),
          child: Row(children: [
            Expanded(flex: 3, child: Text(label, style: wText(16, c: wSub))),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: Align(alignment: AlignmentDirectional.centerEnd, child: value)),
          ]),
        );
    Text price(double v) => Text.raw('${money(v)} TND', textDirection: TextDirection.ltr, style: wText(16, w: FontWeight.w500));
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(GsIcons.chevronLeft, size: 20, color: wInk),
              label: Text('Retour', style: wText(16, w: FontWeight.w500)),
            ),
          ),
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              if (img.isNotEmpty)
                ColoredBox(
                  color: const Color(0xFFFFF8F4),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: 200, maxHeight: MediaQuery.sizeOf(context).height * .55),
                    child: InteractiveViewer(
                      maxScale: 4,
                      child: CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: img, fit: BoxFit.contain,
                          errorWidget: (_, __, ___) => const SizedBox(height: 200)),
                    ),
                  ),
                )
              else
                Container(
                  height: 180,
                  decoration: const BoxDecoration(gradient: wTint),
                  alignment: Alignment.center,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(GsIcons.camera, size: 34, color: Color(0xFFC9793C)),
                    const SizedBox(height: 10),
                    Text("Ce fournisseur n'a pas envoyé de photo.", style: wText(16, c: wSub)),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  name.isEmpty
                      ? Text(_sellerOf(o['seller']), style: wText(24, w: FontWeight.w600, h: 1.2, ls: -.6))
                      : Text.raw(name, style: wText(24, w: FontWeight.w600, h: 1.2, ls: -.6)),
                  if (name.isNotEmpty) Text(_sellerOf(o['seller']), style: wText(15, c: wSub)),
                  if (c != null) ...[
                    if (tel.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text.raw(local.isEmpty ? '${c['phone']}' : '${local.substring(0, 2)} ${local.substring(2, 5)} ${local.substring(5)}',
                            textDirection: TextDirection.ltr, style: wText(22, w: FontWeight.w600)),
                      ),
                    ],
                    if (mail.isNotEmpty)
                      Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text.raw(mail, textDirection: TextDirection.ltr, style: wText(16, c: wSub))),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (tel.isNotEmpty) ...[
                        WButton('Appeler', soft: true, wide: false, icon: GsIcons.phone, onTap: () => _launch(context, ref, 'tel:$tel')),
                        WButton('WhatsApp', soft: true, wide: false, icon: GsIcons.messageCircle, onTap: () {
                          final text = tr('Bonjour, vous avez répondu à ma demande « ${r['name']} » sur GROSHOP.');
                          _launch(context, ref,
                              'https://wa.me/${local.isEmpty ? tel.replaceAll('+', '') : '216$local'}?text=${Uri.encodeComponent(text)}');
                        }),
                      ] else if (mail.isNotEmpty)
                        WButton('Écrire un e-mail', soft: true, wide: false, icon: GsIcons.mail, onTap: () => _launch(context, ref, 'mailto:$mail')),
                      if (shop != null)
                        WButton('Voir sa boutique', soft: true, wide: false, icon: GsIcons.store, onTap: () => context.push('/fournisseur/${shop['slug']}')),
                    ]),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text("Cette réponse date d'avant : ce fournisseur n'avait pas partagé ses coordonnées.", style: wText(15, c: wSub, h: 1.45)),
                    ),
                  const SizedBox(height: 16),
                  row('Prix par pièce, livraison comprise', price(wNum(o['price_tnd']))),
                  row('Quantité', Text(_hasOf(have, need), textAlign: TextAlign.end, style: wText(16, w: FontWeight.w500))),
                  row('Total', price(min(have, need) * wNum(o['price_tnd']))),
                  row('Délai', Text(_delayOf(o['delay']), style: wText(16, w: FontWeight.w500))),
                  if (at != null)
                    row('Reçu le', Text.raw('${shortDate(at)}, ${two(at.hour)}:${two(at.minute)}', style: wText(16, w: FontWeight.w500))),
                ]),
              ),
            ]),
          ),
          if (can)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: WButton('Accepter à ${money(wNum(o['price_tnd']))} TND', onTap: () => Navigator.pop(context, true)),
            ),
        ]),
      ),
    );
  }
}

/// 8 chiffres tunisiens, ou vide.
String normalizeTnPhone8(String raw) {
  final d = raw.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^(00)?216(?=\d{8}$)'), '');
  return d.length == 8 ? d : '';
}

// ═════════════ Acheteur : commander ═════════════

class _Confirm extends ConsumerStatefulWidget {
  final Json r, offer;
  final VoidCallback onBack, onDone;
  const _Confirm({required this.r, required this.offer, required this.onBack, required this.onDone});
  @override
  ConsumerState<_Confirm> createState() => _ConfirmState();
}

class _ConfirmState extends ConsumerState<_Confirm> {
  List<Map>? _list;
  String _addr = '', _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = (await ref.read(dioProvider).get('/auth/addresses/')).data;
      final l = (d is List ? d : (d is Map ? d['results'] : null)) as List? ?? const [];
      final list = l.whereType<Map>().toList();
      if (!mounted) return;
      setState(() {
        _list = list;
        if (!list.any((a) => '${a['id']}' == _addr)) {
          final a = list.where((x) => x['is_default'] == true).firstOrNull ?? list.firstOrNull;
          _addr = a == null ? '' : '${a['id']}';
        }
      });
    } catch (e) {
      if (mounted) setState(() => (_list = const [], _error = wantedMessage(e)));
    }
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await ref.read(requestsApiProvider).accept('${widget.offer['id']}', _addr);
      widget.onDone();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = wantedMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.offer;
    final left = widget.r['remaining'] == null ? wInt(widget.r['quantity']) : wInt(widget.r['remaining']);
    final qty = min(wInt(o['quantity']), left);
    final price = wNum(o['price_tnd']);
    final list = _list;
    Future<void> manage() async {
      await context.push('/adresses');
      _load();
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(gradient: wTint, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${thousands(qty)} pièces à ${money(price)} TND', style: wText(16)),
          _Price(qty * price, 34),
          const SizedBox(height: 4),
          Text('Livraison comprise. Vous payez à la livraison.', style: wText(15, c: wSub)),
        ]),
      ),
      const SizedBox(height: 14),
      Text('Où livrer ?', style: wText(15, w: FontWeight.w500)),
      const SizedBox(height: 6),
      if (list == null)
        const LinearProgressIndicator(color: wOrange)
      else
        for (final a in list)
          GestureDetector(
            onTap: () => setState(() => _addr = '${a['id']}'),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _addr == '${a['id']}' ? wOrange : const Color(0xFFEBDDE2), width: _addr == '${a['id']}' ? 2 : 1)),
              child: Text.raw([a['street'], a['city'], a['region']].where((s) => '${s ?? ''}'.isNotEmpty).join(', '), style: wText(16)),
            ),
          ),
      Align(
          alignment: AlignmentDirectional.centerStart,
          child: WLink(list != null && list.isEmpty ? 'Ajouter une adresse' : 'Autre adresse', manage)),
      if (o['seller'] == 'new')
        Text("Ce fournisseur doit d'abord ouvrir sa boutique. La commande se crée dès qu'elle est validée.", style: wText(15, c: wSub, h: 1.45)),
      WProblem(_error),
      const Spacer(),
      const SizedBox(height: 14),
      Row(children: [
        WButton('Retour', soft: true, wide: false, onTap: widget.onBack),
        const SizedBox(width: 8),
        Expanded(child: WButton(_busy ? 'Envoi…' : 'Commander', onTap: _busy || _addr.isEmpty ? null : _go)),
      ]),
    ]);
  }
}
