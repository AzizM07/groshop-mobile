import 'dart:typed_data';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/format.dart';
import '../../core/links.dart';
import '../../data/api/requests_api.dart';
import '../../state/auth_provider.dart';
import '../../widgets/neutral_refresh.dart';
import '../../widgets/page_tracker.dart';
import 'wanted_detail.dart';
import 'wanted_parts.dart';

/// « Je cherche » : un acheteur publie le produit qu'il cherche, les fournisseurs
/// (avec ou sans boutique) envoient leur prix. Même page que groshop.tn/je-cherche.
class WantedScreen extends ConsumerStatefulWidget {
  final String open, offerToken, requestToken, name;
  final bool writing;
  const WantedScreen({super.key, this.open = '', this.offerToken = '', this.requestToken = '', this.name = '', this.writing = false});
  @override
  ConsumerState<WantedScreen> createState() => _WantedScreenState();
}

class _WantedScreenState extends ConsumerState<WantedScreen> {
  final _scroll = ScrollController();
  List<Json>? _rows;
  int _total = 0, _gen = 0;
  bool _mine = false, _loading = false, _failed = false;
  Json? _follow;

  RequestsApi get _api => ref.read(requestsApiProvider);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) _more();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    _load();
    final auth = ref.read(authProvider).valueOrNull;
    if (auth?.isAuthenticated ?? false) {
      _api.claimAll(supplier: auth!.supplier != null).then((_) {
        if (mounted && _mine) _load();
      }, onError: (_) {});
      // Retour de la connexion : la demande commencée avant part toute seule
      final d = WantedDraft.request;
      if (d != null) {
        WantedDraft.request = null;
        try {
          final r = await _api.publish(d.fields, photo: d.photo);
          if (mounted) _published(r);
        } catch (e) {
          if (mounted) _write(draft: d, error: wantedMessage(e));
        }
        return;
      }
    }
    if (!mounted) return;
    if (widget.offerToken.isNotEmpty) {
      _api.follow(widget.offerToken).then((o) {
        final req = o['request'];
        if (req is Map) WantedStore.rememberOffer(widget.offerToken, '${req['id']}');
        if (mounted) setState(() => _follow = o);
      }, onError: (_) {});
    }
    if (widget.requestToken.isNotEmpty) {
      try {
        final id = await _api.byLink(widget.requestToken);
        await WantedStore.rememberRequest(widget.requestToken);
        if (mounted) _open({'id': id});
      } catch (_) {}
    } else if (widget.open.isNotEmpty) {
      _open({'id': widget.open});
    } else if (widget.writing) {
      _write();
    }
  }

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final r = await _api.feed(mine: _mine);
      if (!mounted || gen != _gen) return;
      setState(() {
        _rows = r.rows;
        _total = r.total;
        _loading = false;
      });
    } catch (_) {
      if (mounted && gen == _gen) {
        setState(() {
          _loading = false;
          _failed = (_rows ?? const []).isEmpty;
        });
      }
    }
  }

  Future<void> _more() async {
    final rows = _rows;
    if (_loading || rows == null || rows.length >= _total) return;
    final gen = _gen;
    _loading = true;
    try {
      final r = await _api.feed(mine: _mine, offset: rows.length);
      if (!mounted || gen != _gen) return;
      final seen = {for (final x in rows) x['id']};
      setState(() {
        _rows = [...rows, ...r.rows.where((x) => seen.add(x['id']))];
        if (r.rows.isEmpty) _total = _rows!.length;
      });
    } catch (_) {
    } finally {
      if (gen == _gen) _loading = false;
    }
  }

  void _tab(bool mine) {
    if (mine == _mine) return;
    setState(() {
      _mine = mine;
      _rows = null;
    });
    _load();
  }

  Future<void> _open(Json r) async {
    final next = await Navigator.of(context, rootNavigator: true)
        .push<bool>(MaterialPageRoute(builder: (_) => WantedDetail(id: '${r['id']}', seed: r.length > 1 ? r : null)));
    if (!mounted) return;
    if (next == true) _scroll.jumpTo(0);
    _load();
  }

  void _published(Json r) {
    setState(() => _mine = true);
    _open(r);
  }

  Future<void> _write({({Json fields, Uint8List? photo})? draft, String error = '', bool camera = false}) async {
    _api.track('form_open');
    final r = await Navigator.of(context, rootNavigator: true).push<Json>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _Composer(name: widget.name, draft: draft, error: error, camera: camera)));
    if (r != null && mounted) _published(r);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return PageTracker(
      pageType: 'je_cherche',
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          body: DecoratedBox(
            decoration: const BoxDecoration(gradient: wPale),
            child: Column(children: [
              _top(),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Row(children: [
                  for (final (mine, label) in const [(false, 'Ils cherchent'), (true, 'Mes demandes')])
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _tab(mine),
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              color: _mine == mine ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(22)),
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: wText(16, w: FontWeight.w600, c: _mine == mine ? const Color(0xFFB84600) : wSub)),
                        ),
                      ),
                    ),
                ]),
              ),
              Expanded(
                child: NeutralRefresh(
                  onRefresh: _load,
                  child: ListView.builder(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 20),
                    itemCount: 1 + (rows == null ? (_failed ? 1 : 2) : rows.isEmpty ? 1 : rows.length),
                    itemBuilder: (_, i) {
                      if (i == 0) return _follow == null ? const SizedBox.shrink() : _Follow(_follow!);
                      if (rows == null && !_failed) {
                        return Container(
                            height: 316,
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)));
                      }
                      if (rows == null || rows.isEmpty) return _empty();
                      final r = rows[i - 1];
                      return Padding(
                          padding: const EdgeInsets.only(bottom: 14), child: _Card(r, key: ValueKey(r['id']), onTap: () => _open(r)));
                    },
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Bande aux couleurs de « Je cherche » : retour + « Quel produit cherchez-vous ? »
  Widget _top() => Container(
        decoration: const BoxDecoration(gradient: wBrand, borderRadius: BorderRadius.vertical(bottom: Radius.circular(26))),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 10, 12, 12),
            child: Row(children: [
              IconButton(
                tooltip: tr('Retour'),
                onPressed: () => context.canPop() ? context.pop() : context.go('/'),
                icon: const Icon(GsIcons.chevronLeft, size: 26, color: Colors.white),
              ),
              Expanded(
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(27),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(27),
                    onTap: _write,
                    child: SizedBox(
                      height: 52,
                      child: Row(children: [
                        const SizedBox(width: 18),
                        Expanded(
                          child: Text('Quel produit cherchez-vous ?',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: wText(16.5, c: wSub)),
                        ),
                        Semantics(
                          button: true,
                          label: tr('Ajouter une photo'),
                          child: GestureDetector(
                            onTap: () => _write(camera: true),
                            child: Container(
                              width: 42,
                              height: 42,
                              margin: const EdgeInsetsDirectional.only(end: 5),
                              decoration: const BoxDecoration(color: wOrange, shape: BoxShape.circle),
                              child: const Icon(GsIcons.camera, size: 20, color: Colors.white),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );

  Widget _empty() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 34),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)),
        child: Column(children: [
          Text(
              _failed
                  ? 'Impossible de charger les demandes'
                  : _mine
                      ? "Vous n'avez rien demandé"
                      : 'Aucune demande pour le moment',
              textAlign: TextAlign.center,
              style: wText(23, w: FontWeight.w600, h: 1.2, ls: -.4)),
          if (!_failed) ...[
            const SizedBox(height: 8),
            Text("Dites quel produit vous cherchez. Jusqu'à 5 fournisseurs vous envoient leur prix.",
                textAlign: TextAlign.center, style: wText(16, c: wSub, h: 1.5)),
          ],
          const SizedBox(height: 18),
          WButton(_failed ? 'Réessayer' : 'Demander un produit', wide: false, onTap: _failed ? _load : _write),
        ]),
      );
}

class _Card extends StatelessWidget {
  final Json r;
  final VoidCallback onTap;
  const _Card(this.r, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tag = wantedTag(r);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(26),
            boxShadow: const [BoxShadow(color: Color(0x17C45096), blurRadius: 18, offset: Offset(0, 6))]),
        child: Column(children: [
          Stack(children: [
            WPhoto(url: r['image_url']?.toString(), height: (MediaQuery.sizeOf(context).width * .68).clamp(180.0, 300.0), radius: 20),
            if (tag != null)
              PositionedDirectional(
                start: 10,
                top: 10,
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: Text(tag.$1, style: wText(14, w: FontWeight.w600, c: tag.$2, h: 1.1)),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 10, 5, 5),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.raw('${r['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: wText(19, w: FontWeight.w600, h: 1.25, ls: -.2)),
                  const SizedBox(height: 3),
                  Text.raw('${tr('${thousands(wInt(r['quantity']))} pièces')}, ${r['city']}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: wText(15, c: wSub)),
                ]),
              ),
              const SizedBox(width: 10),
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 17),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: wOrange, borderRadius: BorderRadius.circular(22)),
                child: Text(
                    r['mine'] == true
                        ? 'Voir les prix'
                        : r['answered'] == true || r['status'] != 'open'
                            ? 'Voir'
                            : 'Répondre',
                    style: wText(16, w: FontWeight.w600, c: Colors.white, h: 1.1)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Lien reçu par SMS : le fournisseur sans compte voit où en est son prix.
class _Follow extends ConsumerWidget {
  final Json o;
  const _Follow(this.o);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final req = (o['request'] as Map?) ?? const {};
    final waiting = o['status'] == 'waiting_shop';
    final shop = o['has_shop'] == true;
    final n = wInt(o['accepted_qty']) > 0 ? wInt(o['accepted_qty']) : wInt(o['quantity']);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          WPhoto(url: req['image_url']?.toString(), height: 88, width: 88, radius: 16),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  switch (o['status']) {
                    'waiting_shop' => 'Votre prix est accepté !',
                    'accepted' => 'La commande est dans votre espace',
                    'cancelled' => "L'acheteur n'attend plus cette réponse",
                    _ => "L'acheteur a reçu votre prix",
                  },
                  style: wText(19, w: FontWeight.w600, h: 1.25)),
              const SizedBox(height: 4),
              Text.raw('${req['name'] ?? ''} · ${tr('${thousands(n)} pièces à ${money(wNum(o['price_tnd']))} TND')}', style: wText(15, c: wSub, h: 1.45)),
              if (waiting)
                Text(shop ? 'La commande arrive dès que votre boutique est validée.' : 'Ouvrez votre boutique pour recevoir la commande.',
                    style: wText(15, c: wSub, h: 1.45)),
            ]),
          ),
        ]),
        if (waiting && !shop) ...[
          const SizedBox(height: 12),
          WButton('Ouvrir ma boutique', onTap: () => openExternal(context, '/devenir-fournisseur/inscription')),
        ],
      ]),
    );
  }
}

// ═════════════ Publier une demande (plein écran) ═════════════

class _Composer extends ConsumerStatefulWidget {
  final String name, error;
  final ({Json fields, Uint8List? photo})? draft;
  final bool camera;
  const _Composer({this.name = '', this.draft, this.error = '', this.camera = false});
  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  late final _name = TextEditingController(text: '${widget.draft?.fields['name'] ?? widget.name}');
  late final _qty = TextEditingController(text: '${widget.draft?.fields['quantity'] ?? ''}');
  late final _city = TextEditingController(text: '${widget.draft?.fields['city'] ?? ''}');
  late bool _urgent = widget.draft?.fields['urgent'] == true;
  late Uint8List? _photo = widget.draft?.photo;
  late String _error = widget.error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.camera) WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _city.dispose();
    super.dispose();
  }

  Json get _fields => {'name': _name.text.trim(), 'quantity': _qty.text, 'city': _city.text.trim(), 'urgent': _urgent};

  Future<void> _pick() async {
    try {
      final b = await pickWantedPhoto(context);
      if (b != null && mounted) setState(() => _photo = b);
    } catch (_) {
      if (mounted) setState(() => _error = 'Photo illisible. Essayez une autre image.');
    }
  }

  void _clear([String _ = '']) {
    if (_error.isNotEmpty) setState(() => _error = '');
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final e = _name.text.trim().length < 2
        ? 'Écrivez le produit que vous cherchez.'
        : (int.tryParse(_qty.text) ?? 0) < 1
            ? 'Indiquez la quantité.'
            : _city.text.trim().length < 2
                ? 'Indiquez votre ville.'
                : '';
    setState(() => _error = e);
    if (e.isNotEmpty) return;
    ref.read(requestsApiProvider).track('form_done');
    if (ref.read(authProvider).valueOrNull?.isAuthenticated ?? false) return _post();
    final who = await showConnectSheet(context,
        title: 'Dernière étape',
        text: 'Pour vous prévenir quand un fournisseur envoie son prix. Il ne voit ni votre nom ni votre numéro.',
        guest: true,
        back: '/je-cherche',
        beforeLogin: () => WantedDraft.request = (fields: _fields, photo: _photo));
    if (!mounted || who == null) return;
    _post(who is Map ? who.cast<String, dynamic>() : const {});
  }

  Future<void> _post([Json me = const {}]) async {
    setState(() => _busy = true);
    try {
      final r = await ref.read(requestsApiProvider).publish({..._fields, ...me}, photo: _photo);
      if (mounted) Navigator.pop(context, r);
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
  Widget build(BuildContext context) => Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: wPale),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (_, c) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight - 18),
                  child: IntrinsicHeight(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      WLink('Annuler', () => Navigator.pop(context), color: wInk),
                      Text('Montrez ce que vous cherchez', style: wText(27, w: FontWeight.w600, h: 1.12, ls: -.8)),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap: _pick,
                        child: _photo != null
                            ? WPhoto(bytes: _photo, height: (c.maxHeight * .3).clamp(150.0, 270.0), radius: 26)
                            : Container(
                                height: (c.maxHeight * .3).clamp(150.0, 270.0),
                                width: double.infinity,
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)),
                                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  const CircleAvatar(radius: 30, backgroundColor: wOrange, child: Icon(GsIcons.camera, size: 27, color: Colors.white)),
                                  const SizedBox(height: 10),
                                  Text('Ajouter une photo', style: wText(17, w: FontWeight.w500)),
                                ]),
                              ),
                      ),
                      const SizedBox(height: 14),
                      WField('Produit', _name, hint: 'Quel produit cherchez-vous ?', plain: true, onChanged: _clear),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: WField('Quantité', _qty, plain: true, keyboard: TextInputType.number, max: 7, onChanged: _clear)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: WField('Ville', _city, plain: true, max: 80, autofill: const [AutofillHints.addressCity], onChanged: _clear)),
                      ]),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap: () => setState(() => _urgent = !_urgent),
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          decoration: BoxDecoration(
                              color: _urgent ? const Color(0xFFFFE0E6) : const Color(0xFFFFF1E3), borderRadius: BorderRadius.circular(22)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(GsIcons.zap, size: 16, color: _urgent ? wRed : wInk),
                            const SizedBox(width: 6),
                            Text('Urgent', style: wText(16, w: _urgent ? FontWeight.w600 : FontWeight.w500, c: _urgent ? wRed : wInk)),
                          ]),
                        ),
                      ),
                      WProblem(_error),
                      const Spacer(),
                      const SizedBox(height: 14),
                      Center(
                          child: Text('Votre nom et votre numéro restent cachés.', textAlign: TextAlign.center, style: wText(15, c: wSub))),
                      const SizedBox(height: 10),
                      WButton(_busy ? 'Envoi…' : 'Publier ma demande', onTap: _busy ? null : _submit),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
