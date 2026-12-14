"""GROSHOP mobile v91 :
  1) fiche produit : « Ajouter au panier » ouvre une fenêtre (variantes + quantité) comme sur le site ;
  2) résultats de recherche : la liste s'arrête au-dessus de la barre de navigation du téléphone.
Depuis la racine du projet : python patch_fenetre_panier.py"""
from pathlib import Path

# ───────────── 1) fenêtre d'achat ─────────────
p = Path('lib/features/product/product_screen.dart')
s = p.read_text(encoding='utf-8')

SHEET = r'''  // ── Fenêtre « Ajouter au panier » : choix des variantes + quantité (comme sur le site) ──
  bool _hasChoices(ProductDetail p) => p.choiceGroups.any((g) => g.variants.isNotEmpty);

  void _onAddTap() {
    final p = _p;
    if (p == null) return;
    if (_hasChoices(p)) {
      _openBuySheet(p);
    } else {
      _addToCart();
    }
  }

  void _openBuySheet(ProductDetail p) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        void both(VoidCallback fn) {
          setState(fn);
          setSheet(() {});
        }

        final tiers = _tiers;
        final thumb = _imgOverride ?? (p.images.isNotEmpty ? p.images.first : null);
        final bottom = MediaQuery.viewPaddingOf(ctx).bottom;
        final groups = p.choiceGroups.where((g) => g.variants.isNotEmpty).toList();

        Widget tierView(PriceTier t) {
          final on = t == _activeTier;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text.rich(TextSpan(
                text: _fmt(t.price),
                style: AppTheme.body(size: 20, weight: FontWeight.w800, color: on ? _orange : _ink),
                children: [TextSpan(text: ' TND', style: AppTheme.body(size: 12, weight: FontWeight.w700, color: on ? _orange : _ink))])),
            Text(_tierLabel(p, t), style: AppTheme.body(size: 13, color: on ? _orange : _mute)),
          ]);
        }

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(4))),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: thumb != null ? _img(thumb) : const ColoredBox(color: _chipBg),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: tiers.isEmpty
                            ? Text('${_fmt(p.basePrice)} TND',
                                style: AppTheme.body(size: 20, weight: FontWeight.w800, color: _orange))
                            : Wrap(spacing: 18, runSpacing: 8, children: tiers.map(tierView).toList()),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, color: _ink),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ]),
                  for (final g in groups) ...[
                    const SizedBox(height: 18),
                    Text.rich(
                      TextSpan(
                          text: '${g.name} : ',
                          style: AppTheme.body(size: 15, weight: FontWeight.w700, color: _ink),
                          children: [TextSpan(text: _selected[g.id]?.name ?? '', style: AppTheme.body(size: 15, color: _sub))]),
                    ),
                    const SizedBox(height: 10),
                    Wrap(spacing: 10, runSpacing: 10, children: g.variants.map((v) {
                      final on = _selected[g.id]?.id == v.id;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _trackEvent('select_variant');
                          both(() {
                            _selected[g.id] = v;
                            if (v.imageUrl != null) _imgOverride = v.imageUrl;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                          decoration: BoxDecoration(
                            color: on ? _orangeTint : _chipBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: on ? _orange : _border, width: on ? 1.6 : 1),
                          ),
                          child: Text(v.name,
                              style: AppTheme.body(size: 15, weight: on ? FontWeight.w700 : FontWeight.w500,
                                  color: on ? _orange : _sub)),
                        ),
                      );
                    }).toList()),
                  ],
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                    decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(14)),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Quantité', style: AppTheme.body(size: 16, weight: FontWeight.w600, color: _ink)),
                          Text('MOQ $_moq ${_u(p, _moq)}', style: AppTheme.body(size: 13, color: _mute)),
                        ]),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: _border),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          _stepBtn(Icons.remove_rounded,
                              enabled: _qty > _moq,
                              onTap: () => both(() => _qty = (_qty - 1).clamp(_moq, 1 << 30))),
                          SizedBox(
                            width: 44,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('$_qty',
                                  textAlign: TextAlign.center,
                                  style: AppTheme.body(size: 16, weight: FontWeight.w700, color: _ink)),
                            ),
                          ),
                          _stepBtn(Icons.add_rounded, enabled: true, onTap: () => both(() => _qty += 1)),
                        ]),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
            Container(
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEAEAE6)))),
              padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + bottom),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(
                    child: Text('Total · $_qty ${_u(p, _qty)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(size: 15, color: _mute)),
                  ),
                  const SizedBox(width: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('${_fmt(_qty * _unitPrice)} TND',
                        style: AppTheme.body(size: 21, weight: FontWeight.w800, color: _ink)),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  _contactIcon(),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _mainBtn(
                      'Ajouter au panier',
                      Icons.shopping_cart_outlined,
                      () {
                        Navigator.of(ctx).pop();
                        _addToCart();
                      },
                      enabled: p.inStock && _qtyValid && !_busy,
                    ),
                  ),
                ]),
              ]),
            ),
          ]),
        );
      }),
    );
  }

'''

if '_openBuySheet' in s:
    print('1) déjà appliqué')
else:
    A1 = "  Future<void> _addToCart() async {\n"
    A2 = "        Icons.shopping_cart_outlined,\n        _addToCart,\n"
    if s.count(A1) != 1 or s.count(A2) != 1:
        raise SystemExit("ERREUR : ancrage introuvable dans product_screen.dart (rien modifié)")
    s = s.replace(A1, SHEET + A1, 1)
    s = s.replace(A2, "        Icons.shopping_cart_outlined,\n        _onAddTap,\n", 1)
    p.write_text(s, encoding='utf-8')
    print('1) OK : fenêtre « Ajouter au panier » (product_screen.dart)')

# ───────────── 2) liste de recherche au-dessus de la barre du téléphone ─────────────
q = Path('lib/features/search/search_screen.dart')
t = q.read_text(encoding='utf-8')
OLD = """        Expanded(
          child: SearchResultsView(
            categoryId: widget.categoryId,
            query: widget.query,
            onScrolled: (s) {
              if (s != _scrolled && mounted) setState(() => _scrolled = s);
            },
          ),
        ),"""
NEW = """        Expanded(
          // La liste s'arrête au-dessus de la barre de navigation du téléphone (comme le reste de l'app).
          child: SafeArea(
            top: false,
            left: false,
            right: false,
            child: SearchResultsView(
              categoryId: widget.categoryId,
              query: widget.query,
              onScrolled: (s) {
                if (s != _scrolled && mounted) setState(() => _scrolled = s);
              },
            ),
          ),
        ),"""
if 'La liste s\'arrête au-dessus' in t:
    print('2) déjà appliqué')
elif OLD not in t:
    raise SystemExit("ERREUR : ancrage introuvable dans search_screen.dart (product_screen déjà modifié, relance après correction)")
else:
    q.write_text(t.replace(OLD, NEW, 1), encoding='utf-8')
    print('2) OK : search_screen.dart modifié')
