// Publicités du fournisseur — reprend la page « Publicité » du site (SupplierAdsPage.jsx) :
// KPI des 30 derniers jours, campagnes par onglet, paiement D17 d'une campagne réservée,
// annulation, et bouton « Créer une campagne » (assistant /supplier/ads/new).
import 'package:groshop/core/gs_icons.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/widgets/page_kit.dart';
import 'package:flutter/services.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../data/api/ads_api.dart';
import '../../data/api/subscriptions_api.dart';
import '../../widgets/neutral_refresh.dart';

const _bg = Colors.white;
const _ink = Color(0xFF141414);
const _mute = Color(0xFF6B7785);
const _faint = Color(0xFF9AA3AE);
const _line = Color(0xFFE8EAEF);
const _orange = Color(0xFFFF8A00);
const _orangeSoft = Color(0xFFFFF3EC);
const _green = Color(0xFF16A34A);
const _greenSoft = Color(0xFFECFDF3);
const _blue = Color(0xFF3B82F6);
const _blueSoft = Color(0xFFEFF6FF);
const _amber = Color(0xFFD97706);
const _amberSoft = Color(0xFFFFF7E6);
const _red = Color(0xFFDC2626);
const _redSoft = Color(0xFFFEF2F2);
const _grey = Color(0xFFF1F2F5);

// statut → (libellé, fond, texte, onglet)
const _status = <String, (String, Color, Color, String)>{
  'active': ('En cours', _greenSoft, _green, 'active'),
  'scheduled': ('Programmée', _blueSoft, _blue, 'scheduled'),
  'awaiting_payment': ('En attente de paiement', _orangeSoft, _orange, 'pending'),
  'payment_submitted': ('Paiement en vérification', _amberSoft, _amber, 'pending'),
  'ended': ('Terminée', _grey, _mute, 'ended'),
  'expired': ('Expirée', _grey, _mute, 'ended'),
  'cancelled': ('Annulée', _grey, _mute, 'ended'),
  'rejected': ('Refusée', _redSoft, _red, 'ended'),
};

const _tabs = [
  ('active', 'Actives'),
  ('scheduled', 'Programmées'),
  ('pending', 'En attente'),
  ('ended', 'Terminées'),
];

String _fmtInt(int v) {
  final s = v.abs().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return b.toString();
}

String _fmtTnd(double v) => v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

String _fmtDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class SupplierAdsScreen extends ConsumerStatefulWidget {
  const SupplierAdsScreen({super.key});
  @override
  ConsumerState<SupplierAdsScreen> createState() => _SupplierAdsScreenState();
}

class _SupplierAdsScreenState extends ConsumerState<SupplierAdsScreen> {
  String _tab = 'active';
  bool _tabPicked = false;

  Future<void> _refresh() async {
    ref.invalidate(adsSummaryProvider);
    ref.invalidate(adCreditsProvider);
    ref.invalidate(adsCampaignsProvider);
    try {
      await ref.read(adsCampaignsProvider.future);
    } catch (_) {}
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _create() async {
    final created = await context.push<bool>('/supplier/ads/new');
    if (created == true && mounted) {
      setState(() {
        _tab = 'pending';
        _tabPicked = true;
      });
      _refresh();
    }
  }

  Future<void> _useCredit() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const _CreditSheet(),
    );
    if (ok == true && mounted) {
      setState(() {
        _tab = 'active';
        _tabPicked = true;
      });
      _snack('Votre produit est mis en avant pour 7 jours.');
      _refresh();
    }
  }

  Future<void> _pay(AdCampaign c) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => AdPaySheet(campaign: c),
    );
    if (ok == true && mounted) {
      _snack('Paiement envoyé. La campagne démarre dès sa vérification.');
      _refresh();
    }
  }

  Future<void> _cancel(AdCampaign c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Annuler cette campagne ?'),
        content: const Text('La place réservée sera libérée.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Retour')),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Annuler la campagne', style: TextStyle(color: _red)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(adsApiProvider).cancel(c.id);
      _snack('Campagne annulée.');
      _refresh();
    } catch (e) {
      _snack(e is AdsError ? e.message : tr('Annulation impossible.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sumAsync = ref.watch(adsSummaryProvider);
    final campAsync = ref.watch(adsCampaignsProvider);
    final sum = sumAsync.valueOrNull;
    final list = campAsync.valueOrNull ?? const <AdCampaign>[];

    final counts = <String, int>{};
    for (final c in list) {
      final t = (_status[c.status] ?? _status['ended']!).$4;
      counts[t] = (counts[t] ?? 0) + 1;
    }
    // Premier affichage : onglet « En attente » s'il y a une campagne à payer.
    var tab = _tab;
    if (!_tabPicked && (counts['active'] ?? 0) == 0 && (counts['pending'] ?? 0) > 0) tab = 'pending';
    final shown = list.where((c) => (_status[c.status] ?? _status['ended']!).$4 == tab).toList();

    return Scaffold(
      backgroundColor: _bg,
      appBar: const PageAppBar('Publicité'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        backgroundColor: _orange,
        foregroundColor: Colors.white,
        icon: const Icon(GsIcons.plus),
        label: Text('Créer une campagne', style: AppTheme.body(size: 14, weight: FontWeight.w700, color: Colors.white)),
      ),
      body: NeutralRefresh(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 100) + EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
          children: [
            Text('Mettez vos produits en avant dans la recherche, les fiches et l’accueil.',
                style: AppTheme.body(size: 13, color: _mute)),
            const SizedBox(height: 14),
            if ((ref.watch(adCreditsProvider).valueOrNull?.total ?? 0) > 0) ...[
              _Credits(ref.watch(adCreditsProvider).requireValue, onChoose: _useCredit),
              const SizedBox(height: 14),
            ],
            // KPI 2×2
            Row(children: [
              Expanded(child: _Kpi('Impressions', sum == null ? '—' : _fmtInt(sum.impressions), '30 derniers jours')),
              const SizedBox(width: 10),
              Expanded(child: _Kpi('Clics', sum == null ? '—' : _fmtInt(sum.clicks), '30 derniers jours')),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: _Kpi('Taux de clic', sum == null ? '—' : '${sum.ctr.toStringAsFixed(1)} %',
                    sum == null ? '' : '${tr('Moyenne GROSHOP')} ${sum.platformCtr.toStringAsFixed(1)} %'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Kpi('Dépensé ce mois', sum == null ? '—' : '${_fmtTnd(sum.spentMonth)} TND',
                    sum == null ? '' : '${sum.paidCount} ${tr('campagne(s) payée(s)')}'),
              ),
            ]),
            const SizedBox(height: 18),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final t in _tabs)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text.raw('${tr(t.$2)} ${counts[t.$1] ?? 0}'),
                      selected: tab == t.$1,
                      onSelected: (_) => setState(() {
                        _tab = t.$1;
                        _tabPicked = true;
                      }),
                      selectedColor: _orangeSoft,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: tab == t.$1 ? _orange : _line),
                      labelStyle: AppTheme.body(
                          size: 13, weight: FontWeight.w600, color: tab == t.$1 ? _orange : _mute),
                      showCheckmark: false,
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            if (campAsync.isLoading && !campAsync.hasValue)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator(color: _orange)),
              )
            else if (campAsync.hasError && !campAsync.hasValue)
              _Empty(
                icon: GsIcons.circleAlert,
                title: 'Impossible de charger vos campagnes',
                text: 'Tirez vers le bas pour réessayer.',
              )
            else if (shown.isEmpty)
              _Empty(
                icon: GsIcons.megaphone,
                title: list.isEmpty ? 'Aucune annonce en ligne' : 'Rien dans cet onglet',
                text: list.isEmpty
                    ? 'Sponsorisez un produit ou une bannière pour attirer plus d’acheteurs.'
                    : 'Vos autres campagnes sont dans les autres onglets.',
                action: null,
              )
            else
              for (final c in shown)
                _CampaignCard(
                  c: c,
                  onPay: c.status == 'awaiting_payment' ? () => _pay(c) : null,
                  onCancel: (c.status == 'awaiting_payment' || c.status == 'scheduled') ? () => _cancel(c) : null,
                ),
          ],
        ),
      ),
    );
  }
}

// Produits « Sponsorisé » compris dans la formule (Pro : 1 par mois, Premium : 3)
class _Credits extends StatelessWidget {
  final AdCredits c;
  final VoidCallback onChoose;
  const _Credits(this.c, {required this.onChoose});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Offert avec votre formule', style: AppTheme.body(size: 15, weight: FontWeight.w600, color: _ink)),
          const SizedBox(height: 4),
          Text.raw(
              c.left > 0
                  ? '${tr('Produits à sponsoriser gratuitement ce mois-ci :')} ${c.left} / ${c.total}'
                  : '${tr('Vous avez utilisé tous vos sponsorings offerts. Prochain à partir du')} ${_fmtDate(c.nextAt)}',
              style: AppTheme.body(size: 13, color: _mute)),
          if (c.left > 0) ...[
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: onChoose,
              style: ElevatedButton.styleFrom(
                  backgroundColor: _orange, foregroundColor: Colors.white, elevation: 0, minimumSize: const Size.fromHeight(44), shape: const StadiumBorder()),
              child: const Text('Choisir un produit'),
            ),
          ],
        ]),
      );
}

class _CreditSheet extends ConsumerStatefulWidget {
  const _CreditSheet();
  @override
  ConsumerState<_CreditSheet> createState() => _CreditSheetState();
}

class _CreditSheetState extends ConsumerState<_CreditSheet> {
  List<AdProduct>? _list;
  String _q = '', _sel = '', _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await ref.read(adsApiProvider).myProducts();
      if (mounted) setState(() => _list = l);
    } catch (e) {
      if (mounted) {
        setState(() {
          _list = const [];
          _error = e is AdsError ? e.message : tr('Envoi impossible. Réessayez.');
        });
      }
    }
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await ref.read(adsApiProvider).usePlanCredit(_sel);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is AdsError ? e.message : tr('Envoi impossible. Réessayez.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = (_list ?? const <AdProduct>[]).where((p) => p.name.toLowerCase().contains(_q.trim().toLowerCase())).toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 16 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.viewPaddingOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Choisir un produit', style: AppTheme.body(size: 18, weight: FontWeight.w600, color: _ink)),
          const SizedBox(height: 4),
          Text('Il sera mis en avant 7 jours dès maintenant, dans la recherche, sa catégorie et l’accueil. Rien à payer.',
              style: AppTheme.body(size: 13, color: _mute)),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
                hintText: tr('Chercher dans mes produits'), isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: _list == null
                ? const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: _orange)))
                : shown.isEmpty
                    ? Padding(padding: const EdgeInsets.all(20), child: Text('Aucun produit en ligne ici.', textAlign: TextAlign.center, style: AppTheme.body(size: 13.5, color: _mute)))
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: shown.length,
                        itemBuilder: (_, i) {
                          final p = shown[i], on = p.id == _sel;
                          return Opacity(
                            opacity: p.inStock ? 1 : .5,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: p.inStock && !_busy
                                  ? () => setState(() {
                                        _sel = p.id;
                                        _error = '';
                                      })
                                  : null,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 7),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                    color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? _orange : _line, width: 1.5)),
                                child: Row(children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: p.image.isEmpty
                                          ? Container(color: _grey)
                                          : Image.network(p.image, fit: BoxFit.cover, cacheWidth: 150, errorBuilder: (_, __, ___) => Container(color: _grey)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text.raw(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 13.5, color: _ink)),
                                      if (!p.inStock) Text('Hors stock', style: AppTheme.body(size: 12, color: _mute)),
                                    ]),
                                  ),
                                ]),
                              ),
                            ),
                          );
                        }),
          ),
          if (_error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text.raw(_error, style: AppTheme.body(size: 13, color: _red))),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _sel.isEmpty || _busy ? null : _go,
            style: ElevatedButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFFFD9AC),
                disabledForegroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder()),
            child: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Mettre en avant 7 jours'),
          ),
        ]),
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  final String label, value, sub;
  const _Kpi(this.label, this.value, this.sub);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12.5, color: _mute)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text.raw(value, style: AppTheme.body(size: 22, weight: FontWeight.w800, color: _ink)),
          ),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 11, color: _faint)),
          ],
        ]),
      );
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String title, text;
  final VoidCallback? action;
  const _Empty({required this.icon, required this.title, required this.text, this.action});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
        child: Column(children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(color: _orangeSoft, shape: BoxShape.circle),
            child: Icon(icon, color: _orange, size: 26),
          ),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: AppTheme.body(size: 12.5, color: _mute)),
          if (action != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: action,
              style: OutlinedButton.styleFrom(
                  foregroundColor: _orange, side: const BorderSide(color: _orange), shape: const StadiumBorder()),
              child: const Text('Créer une campagne'),
            ),
          ],
        ]),
      );
}

class _CampaignCard extends StatelessWidget {
  final AdCampaign c;
  final VoidCallback? onPay;
  final VoidCallback? onCancel;
  const _CampaignCard({required this.c, this.onPay, this.onCancel});

  @override
  Widget build(BuildContext context) {
    final st = _status[c.status] ?? _status['ended']!;
    final isBanner = c.format == 'banner';
    final dates = c.startOnApproval && (c.status == 'awaiting_payment' || c.status == 'payment_submitted')
        ? '${c.durationDays} ${tr('jours dès la validation')}'
        : '${_fmtDate(c.startDate)} → ${_fmtDate(c.endDate)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: isBanner ? 96 : 60,
              height: 60,
              child: c.imageUrl.isEmpty
                  ? Container(color: _grey, child: const Icon(GsIcons.image, color: _faint))
                  : Image.network(c.imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Container(color: _grey, child: const Icon(GsIcons.image, color: _faint))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.raw(
                c.title.isNotEmpty ? c.title : tr(isBanner ? 'Bannière' : 'Produit sponsorisé'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 14, weight: FontWeight.w700, color: _ink),
              ),
              const SizedBox(height: 3),
              Text.raw('${tr(isBanner ? 'Bannière' : 'Produit sponsorisé')} · $dates',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.body(size: 12, color: _mute)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: st.$2, borderRadius: BorderRadius.circular(999)),
                child: Text(st.$1, style: AppTheme.body(size: 11, weight: FontWeight.w700, color: st.$3)),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Text.raw('${_fmtTnd(c.priceTnd)} TND', style: AppTheme.body(size: 13.5, weight: FontWeight.w800, color: _ink)),
        ]),
        if (c.status == 'active' || c.status == 'ended' || c.status == 'expired') ...[
          const SizedBox(height: 10),
          Row(children: [
            const Icon(GsIcons.eye, size: 15, color: _faint),
            const SizedBox(width: 4),
            Text.raw('${_fmtInt(c.impressions)} ${tr('impressions')}', style: AppTheme.body(size: 12, color: _mute)),
            const SizedBox(width: 14),
            const Icon(GsIcons.mousePointerClick, size: 15, color: _faint),
            const SizedBox(width: 4),
            Text.raw('${_fmtInt(c.clicks)} ${tr('clics')}', style: AppTheme.body(size: 12, color: _mute)),
          ]),
        ],
        if (c.status == 'rejected' && c.rejectReason.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text.raw('${tr('Motif :')} ${c.rejectReason}', style: AppTheme.body(size: 12, color: _red)),
        ],
        if (c.status == 'awaiting_payment' && c.paymentRef.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text.raw(
            '${tr('Référence de paiement')} : ${c.paymentRef}${c.reservedUntil != null ? ' · ${tr('place réservée jusqu’au')} ${_fmtDate(c.reservedUntil!)}' : ''}',
            style: AppTheme.body(size: 12, color: _mute),
          ),
        ],
        if (onPay != null || onCancel != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            if (onCancel != null)
              TextButton(
                onPressed: onCancel,
                style: TextButton.styleFrom(foregroundColor: _mute),
                child: const Text('Annuler'),
              ),
            const Spacer(),
            if (onPay != null)
              ElevatedButton(
                onPressed: onPay,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _orange,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                child: const Text('Payer par D17'),
              ),
          ]),
        ],
      ]),
    );
  }
}

/// Paiement D17 d'une campagne réservée (même contenu que la fenêtre du site).
class AdPaySheet extends ConsumerStatefulWidget {
  final AdCampaign campaign;
  const AdPaySheet({super.key, required this.campaign});
  @override
  ConsumerState<AdPaySheet> createState() => _AdPaySheetState();
}

class _AdPaySheetState extends ConsumerState<AdPaySheet> {
  final _tx = TextEditingController();
  PayInfo? _info;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    try {
      final d = await ref.read(subscriptionsApiProvider).payInfo();
      if (mounted) setState(() => _info = d);
    } catch (_) {}
  }

  @override
  void dispose() {
    _tx.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final tx = _tx.text.trim();
    if (tx.length < 4) {
      setState(() => _error = tr('Indiquez la référence de la transaction D17.'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await ref.read(adsApiProvider).payD17(widget.campaign.id, tx);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e is AdsError ? e.message : tr('Envoi impossible. Réessayez.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    final d17 = _info?.d17Number ?? '';
    return PopScope(
      canPop: !_busy,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text('Payer par D17', style: AppTheme.body(size: 18, weight: FontWeight.w800, color: _ink)),
            const SizedBox(height: 4),
            Text.raw('${_fmtTnd(c.priceTnd)} TND · ${c.durationDays} ${tr('jours')}',
                style: AppTheme.body(size: 13, color: _mute)),
            const SizedBox(height: 16),
            Text.raw(
              '1. ${tr('Envoyez')} ${_fmtTnd(c.priceTnd)} TND ${tr("depuis l'application D17")}${d17.isNotEmpty ? tr(' au compte :') : tr(' au compte GROSHOP.')}',
              style: AppTheme.body(size: 13.5, color: _ink),
            ),
            if (d17.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB), borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
                child: Row(children: [
                  Expanded(
                    child: Text.raw('${_info?.d17Name ?? 'GROSHOP'} · $d17',
                        style: AppTheme.body(size: 14.5, weight: FontWeight.w700, color: _ink)),
                  ),
                  IconButton(
                    icon: const Icon(GsIcons.copy, size: 19, color: _orange),
                    onPressed: () => Clipboard.setData(ClipboardData(text: d17)),
                  ),
                ]),
              ),
            const SizedBox(height: 12),
            Text('2. Recopiez la référence de la transaction affichée par D17.',
                style: AppTheme.body(size: 13.5, color: _ink)),
            const SizedBox(height: 8),
            TextField(
              controller: _tx,
              keyboardType: TextInputType.number,
              maxLength: 100,
              onChanged: (_) => setState(() => _error = ''),
              decoration: InputDecoration(
                hintText: tr('Référence de la transaction'),
                counterText: '',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            if (_error.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: _redSoft, borderRadius: BorderRadius.circular(12)),
                child: Text.raw(_error, style: AppTheme.body(size: 13, color: _red)),
              ),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: _busy ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _orange,
                  disabledBackgroundColor: const Color(0xFFFFD9AC),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text("J'ai payé, envoyer",
                        style: AppTheme.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
