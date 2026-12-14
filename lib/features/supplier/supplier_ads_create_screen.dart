// Assistant « Créer une campagne » — mêmes 4 étapes que le site (SupplierAdsCreatePage.jsx) :
//   1. Format (produit sponsorisé ou bannière)   2. Contenu (produit — ou image + lien)
//   3. Durée et date (disponibilité vérifiée en direct)   4. Paiement (D17 ou espèces)
// La place est réservée 48 h ; le site choisit lui-même où afficher la publicité.
import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../data/api/ads_api.dart';
import 'supplier_ads_screen.dart' show AdPaySheet;

const _bg = Color(0xFFF7F8FA);
const _ink = Color(0xFF0A0A2A);
const _mute = Color(0xFF5B6075);
const _faint = Color(0xFF9AA3AE);
const _line = Color(0xFFECEEF2);
const _orange = Color(0xFFFF5E00);
const _orangeSoft = Color(0xFFFFF1E8);
const _green = Color(0xFF127A45);
const _greenSoft = Color(0xFFE8F7EE);
const _red = Color(0xFFB42318);
const _redSoft = Color(0xFFFDECEC);

const _durations = [7, 14, 30];
const _maxAhead = 60;
const _maxUploadMb = 5;

String _fmtTnd(double v) => v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _fr(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class SupplierAdsCreateScreen extends ConsumerStatefulWidget {
  const SupplierAdsCreateScreen({super.key});
  @override
  ConsumerState<SupplierAdsCreateScreen> createState() => _SupplierAdsCreateScreenState();
}

class _SupplierAdsCreateScreenState extends ConsumerState<SupplierAdsCreateScreen> {
  int _step = 1;
  bool _loading = true;
  String _loadError = '';
  AdPlacement? _productOffer;
  AdPlacement? _bannerOffer;
  List<AdProduct> _products = const [];

  String _type = 'product';
  String? _productId;
  // bannière
  String _bannerUrl = '';
  String _bannerName = '';
  bool _uploading = false;
  String _bannerError = '';
  String _linkTo = 'shop';
  String? _linkProductId;
  // durée / date
  int _days = 7;
  String? _startMode; // 'asap' | 'date'
  DateTime? _start;
  AdAvailability? _avail;
  String _availError = '';
  bool _checking = false;
  Timer? _debounce;
  // paiement
  String _method = 'd17';
  bool _submitting = false;
  String _submitError = '';
  AdCampaign? _booked;

  AdPlacement? get _offer => _type == 'banner' ? _bannerOffer : _productOffer;
  AdProduct? _byId(String? id) {
    for (final p in _products) {
      if (p.id == id) return p;
    }
    return null;
  }

  AdProduct? get _targetProduct => _type == 'banner' ? (_linkTo == 'product' ? _byId(_linkProductId) : null) : _byId(_productId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final api = ref.read(adsApiProvider);
    try {
      final res = await Future.wait([api.placements(), api.myProducts()]);
      final offers = res[0] as List<AdPlacement>;
      final prods = res[1] as List<AdProduct>;
      if (!mounted) return;
      setState(() {
        for (final o in offers) {
          if (o.format == 'product' && _productOffer == null) _productOffer = o;
          if (o.format == 'banner' && _bannerOffer == null) _bannerOffer = o;
        }
        _products = prods;
        if (_productOffer == null && _bannerOffer != null) _type = 'banner';
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e is AdsError ? e.message : tr('Erreur serveur');
          _loading = false;
        });
      }
    }
  }

  void _invalidateAvail() {
    _avail = null;
    _availError = '';
  }

  void _checkAvailability() {
    final offer = _offer;
    if (offer == null || _startMode == null || (_startMode == 'date' && _start == null)) return;
    _debounce?.cancel();
    setState(() {
      _checking = true;
      _avail = null;
      _availError = '';
    });
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final a = await ref.read(adsApiProvider).availability(
              placement: offer.code,
              days: _days,
              start: _startMode == 'date' ? _iso(_start!) : null,
              productId: _targetProduct?.id,
            );
        if (mounted) setState(() => _avail = a);
      } catch (e) {
        if (mounted) setState(() => _availError = e is AdsError ? e.message : tr('Disponibilité introuvable.'));
      } finally {
        if (mounted) setState(() => _checking = false);
      }
    });
  }

  Future<void> _pickBanner() async {
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null || !mounted) return;
    setState(() {
      _bannerError = '';
      _uploading = true;
    });
    try {
      final bytes = await f.readAsBytes();
      if (bytes.length > _maxUploadMb * 1024 * 1024) {
        throw AdsError('${tr('Image trop lourde :')} $_maxUploadMb Mo maximum.');
      }
      final url = await ref.read(adsApiProvider).uploadBanner(bytes, f.name);
      if (mounted) {
        setState(() {
          _bannerUrl = url;
          _bannerName = f.name;
          _invalidateAvail();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _bannerError = e is AdsError ? e.message : tr('Envoi impossible. Réessayez.'));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    final d = await showDatePicker(
      context: context,
      initialDate: _start ?? first,
      firstDate: first,
      lastDate: first.add(const Duration(days: _maxAhead)),
    );
    if (d == null || !mounted) return;
    setState(() {
      _start = d;
      _startMode = 'date';
    });
    _checkAvailability();
  }

  bool get _contentReady => _type == 'banner'
      ? _bannerUrl.isNotEmpty && (_linkTo == 'shop' || _byId(_linkProductId) != null)
      : _byId(_productId) != null;

  bool get _canNext => switch (_step) {
        1 => _offer != null,
        2 => _contentReady,
        3 => _startMode != null && _avail?.available == true && !_checking,
        _ => !_submitting,
      };

  Future<void> _reserve() async {
    final offer = _offer!;
    setState(() {
      _submitting = true;
      _submitError = '';
    });
    final payload = <String, dynamic>{
      'placement': offer.code,
      'duration_days': _days,
      if (_type == 'banner') 'image_url': _bannerUrl,
      'product': _type == 'banner' ? (_linkTo == 'product' ? _linkProductId : null) : _productId,
      if (_startMode == 'date' && _start != null) 'start_date': _iso(_start!),
    };
    try {
      final c = await ref.read(adsApiProvider).create(payload);
      if (mounted) setState(() => _booked = c);
    } catch (e) {
      if (mounted) setState(() => _submitError = e is AdsError ? e.message : tr('Réservation impossible. Réessayez.'));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _next() {
    if (_step < 4) {
      setState(() => _step++);
      if (_step == 3 && _startMode != null && _avail == null) _checkAvailability();
    } else {
      _reserve();
    }
  }

  void _back() {
    if (_step > 1) {
      setState(() => _step--);
    } else {
      context.pop(false);
    }
  }

  // ─────────────────────────── UI ───────────────────────────

  Widget _choice({
    required bool selected,
    required VoidCallback? onTap,
    required Widget leading,
    required String title,
    String? sub,
    Widget? trailing,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selected ? _orangeSoft : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? _orange : _line, width: selected ? 1.5 : 1),
            ),
            child: Row(children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.raw(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink)),
                  if (sub != null && sub.isNotEmpty)
                    Text.raw(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: _mute)),
                ]),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing],
              const SizedBox(width: 6),
              Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: selected ? _orange : _faint),
            ]),
          ),
        ),
      );

  Widget _thumb(String url, {double w = 46, double h = 46}) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: w,
          height: h,
          child: url.isEmpty
              ? Container(color: _line, child: const Icon(Icons.inventory_2_outlined, color: _faint, size: 20))
              : Image.network(url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      Container(color: _line, child: const Icon(Icons.inventory_2_outlined, color: _faint, size: 20))),
        ),
      );

  Widget _iconBox(IconData i) => Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
        child: Icon(i, color: _orange),
      );

  Widget _productList(String? selected, ValueChanged<String> onPick) {
    if (_products.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
        child: Text('Aucun produit approuvé pour le moment. Ajoutez un produit et attendez sa validation.',
            style: AppTheme.body(size: 13, color: _mute)),
      );
    }
    return Column(children: [
      for (final p in _products)
        _choice(
          selected: selected == p.id,
          onTap: () => onPick(p.id),
          leading: _thumb(p.image),
          title: p.name,
          sub: '${_fmtTnd(p.price)} TND${p.categoryName.isNotEmpty ? ' · ${p.categoryName}' : ''}${p.inStock ? '' : ' · ${tr('Épuisé')}'}',
        ),
    ]);
  }

  Widget _stepFormat() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Que voulez-vous mettre en avant ?', style: AppTheme.body(size: 16, weight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 12),
        if (_productOffer != null)
          _choice(
            selected: _type == 'product',
            onTap: () => setState(() {
              _type = 'product';
              _invalidateAvail();
            }),
            leading: _iconBox(Icons.sell_outlined),
            title: tr('Produit sponsorisé'),
            sub: tr('Votre produit apparaît en tête de la recherche, sur les fiches et sur l’accueil.'),
            trailing: Text.raw('${tr('dès')} ${_fmtTnd(_productOffer!.prices[7] ?? 0)} TND',
                style: AppTheme.body(size: 12, weight: FontWeight.w700, color: _orange)),
          ),
        if (_bannerOffer != null)
          _choice(
            selected: _type == 'banner',
            onTap: () => setState(() {
              _type = 'banner';
              _invalidateAvail();
            }),
            leading: _iconBox(Icons.image_outlined),
            title: tr('Bannière'),
            sub: tr('Une grande image en haut de votre catégorie.'),
            trailing: Text.raw('${tr('dès')} ${_fmtTnd(_bannerOffer!.prices[7] ?? 0)} TND',
                style: AppTheme.body(size: 12, weight: FontWeight.w700, color: _orange)),
          ),
        if (_productOffer == null && _bannerOffer == null)
          Text('Aucune offre publicitaire ouverte pour le moment.', style: AppTheme.body(size: 13, color: _mute)),
      ]);

  Widget _stepContent() {
    if (_type == 'product') {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Quel produit sponsoriser ?', style: AppTheme.body(size: 16, weight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 12),
        _productList(_productId, (id) => setState(() {
              _productId = id;
              _invalidateAvail();
            })),
      ]);
    }
    final o = _bannerOffer!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Votre bannière', style: AppTheme.body(size: 16, weight: FontWeight.w800, color: _ink)),
      const SizedBox(height: 4),
      Text.raw('${tr('Format conseillé')} : ${o.bannerWidth} × ${o.bannerHeight} px · JPG, PNG ${tr('ou')} WebP · $_maxUploadMb Mo max.',
          style: AppTheme.body(size: 12, color: _mute)),
      const SizedBox(height: 12),
      InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _uploading ? null : _pickBanner,
        child: Container(
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
          clipBehavior: Clip.antiAlias,
          child: AspectRatio(
            aspectRatio: o.bannerWidth / o.bannerHeight,
            child: _uploading
                ? const Center(child: CircularProgressIndicator(color: _orange))
                : _bannerUrl.isEmpty
                    ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.add_photo_alternate_outlined, color: _orange, size: 28),
                        const SizedBox(height: 4),
                        Text('Choisir une image', style: AppTheme.body(size: 13, weight: FontWeight.w700, color: _orange)),
                      ])
                    : Image.network(_bannerUrl, fit: BoxFit.cover),
          ),
        ),
      ),
      if (_bannerName.isNotEmpty && !_uploading)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text.raw('$_bannerName · ${tr('Appuyez pour changer')}', style: AppTheme.body(size: 12, color: _faint)),
        ),
      if (_bannerError.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text.raw(_bannerError, style: AppTheme.body(size: 12.5, color: _red)),
        ),
      const SizedBox(height: 16),
      Text('Où mène la bannière ?', style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink)),
      const SizedBox(height: 8),
      _choice(
        selected: _linkTo == 'shop',
        onTap: () => setState(() {
          _linkTo = 'shop';
          _invalidateAvail();
        }),
        leading: _iconBox(Icons.storefront_outlined),
        title: tr('Ma boutique'),
      ),
      _choice(
        selected: _linkTo == 'product',
        onTap: () => setState(() {
          _linkTo = 'product';
          _invalidateAvail();
        }),
        leading: _iconBox(Icons.sell_outlined),
        title: tr('Un produit'),
      ),
      if (_linkTo == 'product') ...[
        const SizedBox(height: 4),
        _productList(_linkProductId, (id) => setState(() {
              _linkProductId = id;
              _invalidateAvail();
            })),
      ],
    ]);
  }

  Widget _stepWhen() {
    final o = _offer!;
    final a = _avail;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Durée', style: AppTheme.body(size: 16, weight: FontWeight.w800, color: _ink)),
      const SizedBox(height: 10),
      Row(children: [
        for (final d in _durations)
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: d == _durations.last ? 0 : 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  setState(() => _days = d);
                  _checkAvailability();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                  decoration: BoxDecoration(
                    color: _days == d ? _orangeSoft : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _days == d ? _orange : _line, width: _days == d ? 1.5 : 1),
                  ),
                  child: Column(children: [
                    Text.raw('$d ${tr('jours')}', style: AppTheme.body(size: 13.5, weight: FontWeight.w700, color: _ink)),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.raw('${_fmtTnd(o.prices[d] ?? 0)} TND',
                          style: AppTheme.body(size: 12, weight: FontWeight.w600, color: _orange)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 18),
      Text('Début', style: AppTheme.body(size: 16, weight: FontWeight.w800, color: _ink)),
      const SizedBox(height: 10),
      _choice(
        selected: _startMode == 'asap',
        onTap: () {
          setState(() => _startMode = 'asap');
          _checkAvailability();
        },
        leading: _iconBox(Icons.flash_on_rounded),
        title: tr('Dès la validation du paiement'),
      ),
      _choice(
        selected: _startMode == 'date',
        onTap: _pickDate,
        leading: _iconBox(Icons.event_outlined),
        title: _start == null ? tr('À une date précise') : '${tr('Le')} ${_fr(_iso(_start!))}',
        sub: tr('Jusqu’à 60 jours à l’avance.'),
      ),
      const SizedBox(height: 6),
      if (_checking)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: _orange))),
        )
      else if (_availError.isNotEmpty)
        _notice(_availError, ok: false)
      else if (a != null)
        _notice(
          a.available
              ? '${tr('Place disponible')} : ${_fr(a.startDate)} → ${_fr(a.endDate)} · ${a.slotsLeft} ${tr('place(s) restante(s)')}${a.categoryName.isNotEmpty ? ' · ${a.categoryName}' : ''}'
              : tr('Plus de place sur cette période. Choisissez une autre date ou une autre durée.'),
          ok: a.available,
        ),
    ]);
  }

  Widget _notice(String t, {required bool ok}) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: ok ? _greenSoft : _redSoft, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, size: 18, color: ok ? _green : _red),
          const SizedBox(width: 8),
          Expanded(child: Text.raw(t, style: AppTheme.body(size: 13, color: ok ? _green : _red))),
        ]),
      );

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(k, style: AppTheme.body(size: 13, color: _mute))),
          const SizedBox(width: 12),
          Flexible(
            child: Text.raw(v,
                textAlign: TextAlign.end, style: AppTheme.body(size: 13, weight: FontWeight.w700, color: _ink)),
          ),
        ]),
      );

  Widget _stepPay() {
    final o = _offer!;
    final price = o.prices[_days] ?? 0;
    final a = _avail;
    final target = _targetProduct;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
        child: Column(children: [
          _row('Format', tr(_type == 'banner' ? 'Bannière' : 'Produit sponsorisé')),
          if (_type == 'product' && target != null) _row('Produit', target.name),
          if (_type == 'banner') _row('Lien', _linkTo == 'shop' ? tr('Ma boutique') : (target?.name ?? tr('Un produit'))),
          _row('Période',
              _startMode == 'asap' ? '$_days ${tr('jours dès la validation')}' : '${_fr(a?.startDate ?? '')} → ${_fr(a?.endDate ?? '')}'),
          const Divider(height: 18),
          _row('Total', '${_fmtTnd(price)} TND'),
        ]),
      ),
      const SizedBox(height: 16),
      Text('Paiement', style: AppTheme.body(size: 16, weight: FontWeight.w800, color: _ink)),
      const SizedBox(height: 10),
      _choice(
        selected: _method == 'd17',
        onTap: () => setState(() => _method = 'd17'),
        leading: _iconBox(Icons.phone_iphone_rounded),
        title: 'D17',
        sub: tr("Payez depuis l'application D17 puis indiquez la référence."),
      ),
      _choice(
        selected: _method == 'cash',
        onTap: () => setState(() => _method = 'cash'),
        leading: _iconBox(Icons.payments_outlined),
        title: tr('Espèces'),
        sub: tr('Remettez le montant à l’équipe GROSHOP en citant la référence.'),
      ),
      const SizedBox(height: 4),
      Text('Votre place est réservée 48 h en attendant le paiement.', style: AppTheme.body(size: 12, color: _faint)),
      if (_submitError.isNotEmpty) ...[const SizedBox(height: 10), _notice(_submitError, ok: false)],
    ]);
  }

  Widget _done(AdCampaign c) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32) + EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
        children: [
          const Icon(Icons.check_circle_rounded, color: _green, size: 56),
          const SizedBox(height: 12),
          Text('Place réservée !', textAlign: TextAlign.center, style: AppTheme.body(size: 20, weight: FontWeight.w800, color: _ink)),
          const SizedBox(height: 6),
          Text.raw(
            _method == 'd17'
                ? tr('Payez maintenant par D17 pour lancer votre campagne. La place reste réservée 48 h.')
                : '${tr('Remettez')} ${_fmtTnd(c.priceTnd)} TND ${tr('à l’équipe GROSHOP en citant la référence')} ${c.paymentRef}. ${tr('La place reste réservée 48 h.')}',
            textAlign: TextAlign.center,
            style: AppTheme.body(size: 13.5, color: _mute),
          ),
          if (c.paymentRef.isNotEmpty) ...[
            const SizedBox(height: 14),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(color: _orangeSoft, borderRadius: BorderRadius.circular(12)),
                child: Text.raw(c.paymentRef, style: AppTheme.body(size: 18, weight: FontWeight.w800, color: _orange)),
              ),
            ),
          ],
          const SizedBox(height: 24),
          if (_method == 'd17')
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: () async {
                  final ok = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: Colors.white,
                    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                    builder: (_) => AdPaySheet(campaign: c),
                  );
                  if (ok == true && mounted) context.pop(true);
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: _orange, foregroundColor: Colors.white, elevation: 0, shape: const StadiumBorder()),
                child: Text('Payer par D17', style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: () => context.pop(true),
              style: OutlinedButton.styleFrom(foregroundColor: _ink, side: const BorderSide(color: _line), shape: const StadiumBorder()),
              child: const Text('Voir mes campagnes'),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final labels = [
      'Format',
      _type == 'banner' ? 'Bannière' : 'Produit',
      'Durée et date',
      'Paiement',
    ];
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator(color: _orange));
    } else if (_loadError.isNotEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text.raw(_loadError, textAlign: TextAlign.center, style: AppTheme.body(size: 14, color: _mute)),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _loading = true;
                  _loadError = '';
                });
                _load();
              },
              child: const Text('Réessayer'),
            ),
          ]),
        ),
      );
    } else if (_booked != null) {
      body = _done(_booked!);
    } else {
      body = Column(children: [
        // Progression
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: [
            for (var i = 1; i <= 4; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(end: i == 4 ? 0 : 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                          color: i <= _step ? _orange : _line, borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(height: 4),
                    Text(labels[i - 1],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(
                            size: 11, weight: i == _step ? FontWeight.w700 : FontWeight.w500, color: i == _step ? _ink : _faint)),
                  ]),
                ),
              ),
          ]),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24) + EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
            children: [
              switch (_step) {
                1 => _stepFormat(),
                2 => _stepContent(),
                3 => _stepWhen(),
                _ => _stepPay(),
              },
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              height: 50,
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _canNext ? _next : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _orange,
                  disabledBackgroundColor: const Color(0xFFFFC9A6),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                child: _submitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(_step < 4 ? 'Continuer' : 'Réserver ma place',
                        style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ),
        ),
      ]);
    }

    return PopScope(
      canPop: _booked != null || _step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_submitting) _back();
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          surfaceTintColor: _bg,
          elevation: 0,
          foregroundColor: _ink,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _booked != null ? () => context.pop(true) : _back,
          ),
          title: Text('Créer une campagne', style: AppTheme.body(size: 17, weight: FontWeight.w800, color: _ink)),
        ),
        body: body,
      ),
    );
  }
}
