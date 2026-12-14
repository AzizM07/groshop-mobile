"""GROSHOP mobile v82 : checkout sur UNE page (comme le site), confirmation comme le site, logo du login.
À lancer UNE fois depuis la racine du projet : python patch_ui_web.py
Chaque étape cherche son code précis ; si elle ne le trouve pas, elle n'écrit RIEN pour ce fichier."""
from pathlib import Path

root = Path('.')


def region(text, start, end, new):
    i = text.find(start)
    if i < 0:
        return None
    j = text.find(end, i + len(start))
    if j < 0:
        return None
    return text[:i] + new + text[j:]


def load(rel):
    p = root / rel
    if not p.exists():
        print(f'  ! {rel} introuvable, ignoré')
        return None, p
    return p.read_text(encoding='utf-8'), p


def save(p, t, label):
    p.write_text(t, encoding='utf-8', newline='\n')
    print(f'  + {label}')


# ───────────────────────── 1) LOGIN : même logo que le site ─────────────────────────
t, p = load('lib/features/auth/login_screen.dart')
if t is not None:
    if "'assets/images/groshop_logo1.png'" in t:
        print('  = logo du login (déjà fait)')
    elif "'assets/images/groshop_logo.png'" in t:
        save(p, t.replace("'assets/images/groshop_logo.png'", "'assets/images/groshop_logo1.png'"), 'logo du login = logo du site')
    else:
        print('  ! logo du login : ligne introuvable')

# ───────────────────────── 2) CHECKOUT : une seule page ─────────────────────────
NEW_BUILD = r'''  // ── UI ──
  @override
  Widget build(BuildContext context) {
    // Articles commandés = lignes du panier sélectionnées (via cart_item_id).
    final cart = ref.watch(cartProvider);
    final ids = widget.lines.map((l) => l.cartItemId).toSet();
    final items = cart.items.where((it) => ids.contains(it.id)).toList();

    double subtotal = 0;
    for (final it in items) {
      subtotal += it.lineTotal;
    }
    final grandTotal = subtotal + (_shipping?.price ?? 0);
    final addr = _selected;
    final addrOk = addr != null && isValidTnPhone(addr.phone);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.chevron_left_rounded, size: 30, color: _ink),
            onPressed: () => context.pop(),
          ),
          title: Text('Finaliser', style: AppTheme.body(size: 17, weight: FontWeight.w800, color: _ink)),
          actions: const [
            Padding(
              padding: EdgeInsetsDirectional.only(end: 14),
              child: Icon(Icons.lock_outline_rounded, size: 19, color: _mute),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            // ── 1 · Adresse ──
            _NumCard(
              step: 1,
              title: 'Adresse de livraison',
              icon: Icons.location_on_outlined,
              done: addrOk,
              child: _addressContent(),
            ),
            if (addr != null && !isValidTnPhone(addr.phone)) ...[
              const SizedBox(height: 12),
              _phoneWarning(addr),
            ],
            const SizedBox(height: 12),
            // ── 2 · Options de livraison ──
            _NumCard(
              step: 2,
              title: 'Options de livraison',
              icon: Icons.local_shipping_outlined,
              done: true,
              child: _shippingContent(),
            ),
            const SizedBox(height: 12),
            // ── 3 · Note ──
            _NumCard(
              step: 3,
              title: 'Note (optionnel)',
              icon: Icons.sticky_note_2_outlined,
              done: false,
              child: _Input(
                controller: _notes,
                hint: 'Instructions de livraison, horaires…',
                maxLines: 3,
              ),
            ),
            const SizedBox(height: 12),
            // ── Récapitulatif ──
            _SectionCard(
              icon: Icons.receipt_long_outlined,
              title: 'Récapitulatif',
              trailing: items.isEmpty
                  ? null
                  : Text('${items.length} ${items.length > 1 ? 'articles' : 'article'}',
                      style: AppTheme.body(size: 12, color: _mute)),
              child: _summaryContent(items),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _error == null
                  ? const SizedBox.shrink()
                  : Padding(
                      key: ValueKey(_error),
                      padding: const EdgeInsets.only(top: 12),
                      child: _ErrorBanner(message: _error!),
                    ),
            ),
          ],
        ),
        // UN SEUL bouton, toujours visible en bas.
        bottomNavigationBar: _BottomBar(
          loading: _submitting,
          label: 'Valider la commande · ${_fmtMoney(grandTotal)} TND',
          info: 'Vous payez à la livraison. Aucun prélèvement maintenant.',
          onTap: _goToPayment,
        ),
      ),
    );
  }

'''

NEW_SUMMARY = r'''  // ── Récapitulatif : articles + totaux (livraison incluse) ──
  Widget _summaryContent(List<CartItem> items) {
    if (items.isEmpty) {
      return Text('Les articles sélectionnés ne sont plus dans votre panier.',
          style: AppTheme.body(size: 13, color: _mute));
    }

    double subtotal = 0, savings = 0;
    int units = 0;
    for (final it in items) {
      subtotal += it.lineTotal;
      savings += it.lineSavings;
      units += it.quantity;
    }
    final double? sp = _shippingLoading ? null : _shipping?.price;
    final shipValue = sp == null ? 'Calculée à la commande' : (sp <= 0 ? 'Offerte' : '${_fmtMoney(sp)} TND');
    final shipColor = (sp != null && sp <= 0) ? _green : _ink;
    final total = subtotal + (sp ?? 0);

    final shown = (_showAllItems || items.length <= _recapPreview) ? items : items.take(_recapPreview).toList();
    final hidden = items.length - _recapPreview;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) Container(height: 1, color: _line, margin: const EdgeInsets.symmetric(vertical: 10)),
          _RecapItem(item: shown[i], onTap: () => context.push('/produit/${shown[i].productId}')),
        ],
        if (items.length > _recapPreview)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() => _showAllItems = !_showAllItems),
              style: TextButton.styleFrom(
                foregroundColor: _orange,
                padding: const EdgeInsets.only(top: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                _showAllItems ? 'Réduire' : 'Voir ${hidden > 1 ? 'les $hidden autres articles' : "l'autre article"}',
                style: AppTheme.body(size: 12.5, weight: FontWeight.w700, color: _orange),
              ),
            ),
          ),
        Container(height: 1, color: _line, margin: const EdgeInsets.only(top: 14, bottom: 12)),
        _sumLine('Sous-total ($units ${units > 1 ? 'unités' : 'unité'})', '${_fmtMoney(subtotal)} TND'),
        if (savings > 0) _sumLine('Économies', '− ${_fmtMoney(savings)} TND', color: _orange),
        _sumLine('Livraison', shipValue, color: shipColor),
        Container(height: 1, color: _line, margin: const EdgeInsets.symmetric(vertical: 10)),
        Row(children: [
          Expanded(
            child: Text('Total à payer', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 16, weight: FontWeight.w800, color: _ink)),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text('${_fmtMoney(total)} TND', maxLines: 1,
                  style: AppTheme.body(size: 19, weight: FontWeight.w800, color: _ink)),
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Text('Paiement à la livraison', style: AppTheme.body(size: 12, color: _faint)),
      ],
    );
  }

'''

NEW_NUMCARD = r'''/// Carte numérotée (comme le site) : pastille 1 / 2 / 3 (✓ vert quand l'étape est prête).
class _NumCard extends StatelessWidget {
  final int step;
  final String title;
  final IconData icon;
  final bool done;
  final Widget child;
  const _NumCard({required this.step, required this.title, required this.icon, required this.done, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
        boxShadow: const [BoxShadow(color: Color(0x0A101828), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: done ? _green : _ink),
              child: done
                  ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                  : Text('$step', style: AppTheme.body(size: 13, weight: FontWeight.w800, color: Colors.white)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 16, weight: FontWeight.w800, color: _ink)),
            ),
            const SizedBox(width: 8),
            Icon(icon, size: 18, color: _faint),
          ]),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

'''

t, p = load('lib/features/checkout/checkout_screen.dart')
if t is not None:
    if '_summaryContent(' in t:
        print('  = checkout une page (déjà fait)')
    else:
        orig = t
        steps = [
            ('retrait de _step', lambda s: s.replace("  int _step = 0; // 0 = Checkout · 1 = Livraison (2 = Paiement, écran suivant)\n", '') if "  int _step = 0;" in s else None),
            ('retrait de _goToDelivery/_backToCheckout', lambda s: region(s, '  void _goToDelivery(List<CartItem> items) {', '  /// Erreur toujours visible', '')),
            ('nouveau build()', lambda s: region(s, '  // ── UI ──\n  @override\n  Widget build(BuildContext context) {', '  /// Avertissement (sans case à cocher)', NEW_BUILD)),
            ('récapitulatif', lambda s: region(s, '  // ── Étape 1 · Checkout : articles + totaux ──', '  Widget _sumLine(', NEW_SUMMARY)),
            ('cartes numérotées', lambda s: region(s, '/// Étapes Checkout → Livraison → Paiement.\nclass _Stepper', '/// Carte de section avec pastille icône.', NEW_NUMCARD)),
            ('bouton ✓', lambda s: s.replace("const Icon(Icons.arrow_forward_rounded, size: 19, color: Colors.white)", "const Icon(Icons.check_rounded, size: 21, color: Colors.white)") if "const Icon(Icons.arrow_forward_rounded, size: 19, color: Colors.white)" in s else None),
        ]
        ok = True
        for name, fn in steps:
            r = fn(t)
            if r is None:
                print(f'  ! checkout : « {name} » introuvable → checkout NON modifié')
                ok = False
                break
            t = r
        if ok:
            save(p, t, 'checkout en UNE page, comme le site')
        else:
            t = orig

# ───────────────────────── 3) CONFIRMATION : comme le site ─────────────────────────
NEW_CONFIRM = r'''// ─── Contenu ─────────────────────────────────────────────────────
const _tint = Color(0xFFFFF4EA);

BoxDecoration _cardDeco() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFEEEEF0)),
    );

String _fmtDay(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// Date estimée : champ backend s'il existe, sinon commande + 3 à 5 jours (comme le site).
String _estimated(Map<String, dynamic> o) {
  final est = DateTime.tryParse('${o['estimated_delivery'] ?? ''}')?.toLocal();
  if (est != null) return 'le ${_fmtDay(est)}';
  final base = DateTime.tryParse('${o['created_at'] ?? ''}')?.toLocal() ?? DateTime.now();
  return 'entre le ${_fmtDay(base.add(const Duration(days: 3)))} et le ${_fmtDay(base.add(const Duration(days: 5)))}';
}

class _Content extends StatelessWidget {
  final Map<String, dynamic> order;
  final String firstName;
  final String email;
  const _Content({required this.order, required this.firstName, required this.email});

  @override
  Widget build(BuildContext context) {
    final status = '${order['status'] ?? 'pending'}';
    final cancelled = status == 'cancelled';

    final subOrders = <Map<String, dynamic>>[];
    for (final so in (order['sub_orders'] as List? ?? const [])) {
      final m = Map<String, dynamic>.from(so as Map);
      if ((m['items'] as List? ?? const []).isNotEmpty) subOrders.add(m);
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          _FadeUp(delay: 0, child: _Hero(order: order, firstName: firstName, cancelled: cancelled)),
          if (!cancelled) ...[
            const SizedBox(height: 12),
            _FadeUp(delay: 60, child: _Tracking(order: order, status: status)),
          ],
          const SizedBox(height: 12),
          _FadeUp(delay: 120, child: _Items(subOrders: subOrders)),
          const SizedBox(height: 12),
          _FadeUp(delay: 160, child: _Summary(order: order)),
          const SizedBox(height: 12),
          _FadeUp(delay: 200, child: _Details(order: order, email: email)),
        ],
      ),
    );
  }
}

// ─── Bandeau « merci » ───────────────────────────────────────────
class _Hero extends StatelessWidget {
  final Map<String, dynamic> order;
  final String firstName;
  final bool cancelled;
  const _Hero({required this.order, required this.firstName, required this.cancelled});

  @override
  Widget build(BuildContext context) {
    final placed = _fmtDate(order['created_at']);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
      decoration: _cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: cancelled
              ? Container(
                  width: 64,
                  height: 64,
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFFFF0EF)),
                  child: const Icon(Icons.close_rounded, size: 30, color: Color(0xFFFF3B30)),
                )
              : SizedBox(
                  width: 200,
                  height: 100,
                  child: Lottie.asset(
                    'assets/lottie/orderconfirmed.json',
                    repeat: false,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: _orange),
                        child: const Icon(Icons.check_rounded, size: 34, color: Colors.white),
                      ),
                    ),
                  ),
                ),
        ),
        Container(height: 1, color: const Color(0xFFEEEEF0), margin: const EdgeInsets.fromLTRB(0, 8, 0, 16)),
        Text(
          cancelled
              ? 'Cette commande a été annulée'
              : 'Merci${firstName.isEmpty ? '' : ' $firstName'}, votre commande est confirmée',
          textAlign: TextAlign.center,
          style: AppTheme.body(size: 21, weight: FontWeight.w600, color: _ink).copyWith(height: 1.3),
        ),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            text: 'Commande ',
            style: AppTheme.body(size: 14, color: _mute),
            children: [
              TextSpan(
                  text: '#${_shortRef(order)}',
                  style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _orange)),
              if (placed.isNotEmpty) TextSpan(text: ' · passée le $placed'),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: () => context.go('/commandes'),
            style: FilledButton.styleFrom(
              backgroundColor: _orange,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                child: Text('Voir ma commande', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: Colors.white)),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: OutlinedButton(
            onPressed: () => context.go('/'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _orange,
              side: const BorderSide(color: _orange, width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('Continuer mes achats', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 14.5, weight: FontWeight.w500, color: _orange)),
          ),
        ),
      ]),
    );
  }
}

// ─── Suivi en 4 étapes ───────────────────────────────────────────
class _Tracking extends StatelessWidget {
  final Map<String, dynamic> order;
  final String status;
  const _Tracking({required this.order, required this.status});

  @override
  Widget build(BuildContext context) {
    final idx = _stepIndex(status);
    const lineOff = Color(0xFFEEEEF0);
    final cols = <Widget>[];
    for (var i = 0; i < _steps.length; i++) {
      final done = i < idx, active = i == idx, on = done || active;
      cols.add(Expanded(
        child: Column(children: [
          Row(children: [
            Expanded(
              child: i == 0
                  ? const SizedBox(height: 3)
                  : Container(height: 3, color: i <= idx ? _orange : lineOff),
            ),
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? _orange : Colors.white,
                border: on ? null : Border.all(color: lineOff, width: 2),
                boxShadow: active ? [BoxShadow(color: _orange.withOpacity(.28), spreadRadius: 5)] : null,
              ),
              child: done
                  ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                  : Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: active ? Colors.white : lineOff),
                    ),
            ),
            Expanded(
              child: i == _steps.length - 1
                  ? const SizedBox(height: 3)
                  : Container(height: 3, color: i < idx ? _orange : lineOff),
            ),
          ]),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_steps[i],
                maxLines: 1,
                style: AppTheme.body(size: 12, weight: on ? FontWeight.w600 : FontWeight.w500, color: on ? _orange : _faint)),
          ),
        ]),
      ));
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 18, 8, 16),
      decoration: _cardDeco(),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: cols),
        if (status != 'delivered') ...[
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.local_shipping_outlined, size: 17, color: _orange),
              const SizedBox(width: 7),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    text: 'Livraison estimée ',
                    style: AppTheme.body(size: 13.5, color: _mute),
                    children: [
                      TextSpan(
                          text: _estimated(order),
                          style: AppTheme.body(size: 13.5, weight: FontWeight.w600, color: _ink)),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}

// ─── Articles groupés par fournisseur ────────────────────────────
class _Items extends StatelessWidget {
  final List<Map<String, dynamic>> subOrders;
  const _Items({required this.subOrders});

  @override
  Widget build(BuildContext context) {
    var count = 0;
    for (final so in subOrders) {
      count += (so['items'] as List).length;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      decoration: _cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Articles ($count)', style: AppTheme.body(size: 17, weight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 6),
        for (var k = 0; k < subOrders.length; k++) ...[
          if (k > 0) Container(height: 1, color: const Color(0xFFEEEEF0), margin: const EdgeInsets.only(top: 6, bottom: 4)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(color: _tint, borderRadius: BorderRadius.circular(7)),
                child: const Icon(Icons.storefront_outlined, size: 14, color: _orange),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  '${subOrders[k]['supplier_name'] ?? 'Fournisseur'} · colis ${k + 1}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 12.5, weight: FontWeight.w500, color: _orange),
                ),
              ),
            ]),
          ),
          for (final it in (subOrders[k]['items'] as List)) _ItemRow(item: Map<String, dynamic>.from(it as Map)),
        ],
      ]),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final Map<String, dynamic> item;
  const _ItemRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final img = '${item['product_image'] ?? ''}';
    final cat = '${item['product_category'] ?? ''}';
    final variant = '${item['variant_label'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 60,
            height: 60,
            child: img.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: img,
                    fit: BoxFit.cover,
                    memCacheWidth: 180,
                    errorWidget: (_, __, ___) => const _ImgFallback(),
                  )
                : const _ImgFallback(),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${item['product_name'] ?? ''}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 14, weight: FontWeight.w500, color: _ink).copyWith(height: 1.35)),
            if (variant.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(variant,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 12.5, weight: FontWeight.w500, color: _ink)),
            ],
            const SizedBox(height: 3),
            Text('${item['quantity'] ?? ''} × ${_fmt(item['unit_price_tnd'])}${cat.isEmpty ? '' : ' · $cat'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 12.5, color: _mute)),
          ]),
        ),
        const SizedBox(width: 10),
        Text(_fmt(item['total_tnd']), style: AppTheme.body(size: 14.5, weight: FontWeight.w600, color: _ink)),
      ]),
    );
  }
}

class _ImgFallback extends StatelessWidget {
  const _ImgFallback();
  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: Color(0xFFF6F6F8),
        child: Center(child: Icon(Icons.inventory_2_outlined, color: _faint)),
      );
}

// ─── Récapitulatif ───────────────────────────────────────────────
class _Summary extends StatelessWidget {
  final Map<String, dynamic> order;
  const _Summary({required this.order});

  @override
  Widget build(BuildContext context) {
    final total = _num(order['total_tnd']);
    final discount = _num(order['discount_tnd']);
    final pm = '${order['payment_method'] ?? ''}';
    final isCod = pm == 'cod';
    Widget row(String l, String v, {Color color = _ink, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(l, style: AppTheme.body(size: 14, color: _mute))),
            const SizedBox(width: 8),
            Text(v, style: AppTheme.body(size: 14, weight: bold ? FontWeight.w600 : FontWeight.w400, color: color)),
          ]),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Récapitulatif', style: AppTheme.body(size: 17, weight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 8),
        row('Sous-total', _fmt(total + discount)),
        if (discount > 0) row('Remise', '− ${_fmt(discount)}', color: _orange, bold: true),
        row('Livraison', 'Gratuite', color: const Color(0xFF12B84F), bold: true),
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.only(top: 12),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEEEF0)))),
          child: Row(children: [
            Expanded(child: Text('Total', style: AppTheme.body(size: 16, weight: FontWeight.w600, color: _ink))),
            const SizedBox(width: 8),
            Text(_fmt(total), style: AppTheme.body(size: 20, weight: FontWeight.w600, color: _ink)),
          ]),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: _tint, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            Icon(isCod ? Icons.payments_outlined : Icons.credit_card_outlined, size: 18, color: _orange),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isCod ? 'À payer à la livraison' : 'Payé via ${_paymentLabels[pm] ?? pm}',
                style: AppTheme.body(size: 13.5, weight: FontWeight.w500, color: _orange),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ─── Adresse + support ───────────────────────────────────────────
class _Details extends StatelessWidget {
  final Map<String, dynamic> order;
  final String email;
  const _Details({required this.order, required this.email});

  @override
  Widget build(BuildContext context) {
    Widget dot(IconData i) => Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: _tint, borderRadius: BorderRadius.circular(10)),
          child: Icon(i, size: 17, color: _orange),
        );
    final addr = '${order['shipping_address'] ?? ''}'.trim();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: _cardDeco(),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            dot(Icons.location_on_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Adresse de livraison', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink)),
                const SizedBox(height: 2),
                Text(addr.isEmpty ? '—' : addr, style: AppTheme.body(size: 13, color: _mute).copyWith(height: 1.5)),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(email, style: AppTheme.body(size: 13, color: _mute)),
                ],
              ]),
            ),
          ]),
        ),
        Container(height: 1, color: const Color(0xFFEEEEF0)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            dot(Icons.headset_mic_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Une question ?', style: AppTheme.body(size: 14, weight: FontWeight.w600, color: _ink)),
                const SizedBox(height: 2),
                GestureDetector(
                  onTap: () => context.push('/assistance'),
                  child: Text('Contacter le support →',
                      style: AppTheme.body(size: 13.5, weight: FontWeight.w500, color: _orange)),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

'''

t, p = load('lib/features/orders/order_confirmation_screen.dart')
if t is not None:
    if 'class _Tracking' in t:
        print('  = confirmation (déjà fait)')
    else:
        orig = t
        steps = [
            ('imports', lambda s: s.replace("import 'package:go_router/go_router.dart';\n", "import 'package:go_router/go_router.dart';\nimport 'package:lottie/lottie.dart';\n", 1)
                .replace("import '../../data/api/api_client.dart' show dioProvider;\n", "import '../../data/api/api_client.dart' show dioProvider;\nimport '../../state/auth_provider.dart';\n", 1)
                if "import 'package:go_router/go_router.dart';\n" in s and "import '../../data/api/api_client.dart' show dioProvider;\n" in s else None),
            ('étapes', lambda s: region(s, '/// Statuts backend : pending, call_confirmed', '// ═════', "/// Statuts backend : pending, confirmed, call_confirmed, in_production, shipped, delivered, cancelled\nint _stepIndex(String? status) => switch (status) {\n      'delivered' => 3,\n      'shipped' => 2,\n      'in_production' => 1,\n      _ => 0,\n    };\n\nconst _steps = ['Confirmée', 'Préparation', 'En transit', 'Livrée'];\n\n")),
            ('contenu', lambda s: region(s, '// ─── Contenu ─', '// ─── Introuvable ─', NEW_CONFIRM)),
            ('appel _Content', lambda s: s.replace(": _Content(order: _order!),", ": _Content(\n                      order: _order!,\n                      firstName: _firstName(),\n                      email: ref.watch(authProvider).valueOrNull?.user?.email ?? '',\n                    ),") if ": _Content(order: _order!)," in s else None),
            ('prénom', lambda s: s.replace("  @override\n  Widget build(BuildContext context) {\n    // Pas de retour vers le checkout", "  String _firstName() {\n    final n = (ref.watch(authProvider).valueOrNull?.user?.fullName ?? '').trim();\n    return n.isEmpty ? '' : n.split(RegExp(r'\\s+')).first;\n  }\n\n  @override\n  Widget build(BuildContext context) {\n    // Pas de retour vers le checkout", 1) if "    // Pas de retour vers le checkout" in s else None),
            ('barre d\'état', lambda s: s.replace('SystemUiOverlayStyle.light', 'SystemUiOverlayStyle.dark') if 'SystemUiOverlayStyle.light' in s else None),
            ('constantes inutiles', lambda s: s.replace("const _orangeText = Color(0xFFC25200);\n", '').replace("const _line = Color(0xFFE5E7EB);\n", '').replace("const _green = Color(0xFF059669);\n", '').replace("const _bannerAsset = 'assets/images/order-confirmation-banner.jpg';\n", '')),
            ('fond', lambda s: s.replace('const _bg = Color(0xFFF3F4F6);', 'const _bg = Color(0xFFF5F5F7);') if 'const _bg = Color(0xFFF3F4F6);' in s else None),
        ]
        ok = True
        for name, fn in steps:
            r = fn(t)
            if r is None:
                print(f'  ! confirmation : « {name} » introuvable → confirmation NON modifiée')
                ok = False
                break
            t = r
        if ok:
            save(p, t, 'confirmation de commande comme le site')

# ───────────────────────── 4) pubspec : animation de confirmation ─────────────────────────
t, p = load('pubspec.yaml')
if t is not None:
    if 'assets/lottie/orderconfirmed.json' in t:
        print('  = pubspec (déjà fait)')
    elif '    - assets/lottie/add_to_basket.json\n' in t:
        save(p, t.replace('    - assets/lottie/add_to_basket.json\n', '    - assets/lottie/add_to_basket.json\n    - assets/lottie/orderconfirmed.json\n', 1), 'pubspec : animation orderconfirmed.json déclarée')
    else:
        print('  ! pubspec : ligne add_to_basket.json introuvable → ajoute à la main : - assets/lottie/orderconfirmed.json')

print('Terminé.')
