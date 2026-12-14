"""GROSHOP mobile v92 : barre de recherche de la fiche produit = celle du web
(retour · pastille à bordure dégradée avec loupe + appareil photo · panier avec pastille).
Depuis la racine du projet : python patch_barre_produit.py"""
from pathlib import Path

p = Path('lib/features/product/product_screen.dart')
s = p.read_text(encoding='utf-8')
if '_searchPill' in s:
    raise SystemExit('déjà appliqué')

def need(x):
    if s.count(x) != 1:
        raise SystemExit('ERREUR : ancrage introuvable (rien modifié) :\n' + x[:80])

# 1) import
A = "import 'package:go_router/go_router.dart';\n"
need(A)
s = s.replace(A, A + "import 'package:image_picker/image_picker.dart';\n", 1)

# 2) barre flottante au-dessus de la photo
B = """                const Spacer(),
                _glassCircle(Icons.search_rounded, 21, () => context.push('/recherche')),
                const SizedBox(width: 8),
                _glassCircle(Icons.share_outlined, 20, _share),
"""
need(B)
s = s.replace(B, """                const SizedBox(width: 8),
                Expanded(child: _searchPill(context)),
                const SizedBox(width: 8),
                _cartGlass(context),
""", 1)

# 3) bouton partager déplacé en bas à droite, à côté du cœur
C = """                const SizedBox(width: 10),
                _glassCircle(
                  _wishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,"""
need(C)
s = s.replace(C, """                const SizedBox(width: 10),
                _glassCircle(Icons.share_outlined, 20, _share),
                const SizedBox(width: 8),
                _glassCircle(
                  _wishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,""", 1)

# 4) barre « repliée » = barre du web
i = s.index("  Widget _collapsedBar(BuildContext context, ProductDetail p) => Padding(")
j = s.index("  // ═══════════════════ ZONE SOUS L'IMAGE")
NEW = r'''  Widget _collapsedBar(BuildContext context, ProductDetail p) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 14, 8),
        child: Row(children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded, color: _ink, size: 28),
            onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          Expanded(child: _searchPill(context)),
          const SizedBox(width: 12),
          Consumer(builder: (ctx, ref, _) {
            final n = ref.watch(cartProvider).count;
            return _cartIcon(ctx, n);
          }),
        ]),
      );

  /// Pastille de recherche comme sur le web : bordure dégradée orange → rose,
  /// loupe orange, texte, appareil photo (recherche par image).
  Widget _searchPill(BuildContext context) => Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(colors: [Color(0xFFFF9F43), Color(0xFFFF6F61), Color(0xFFEC4F9C)]),
        ),
        child: Container(
          height: 38,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
          child: Row(children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => context.push('/recherche'),
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: Row(children: [
                    const Icon(Icons.search_rounded, size: 18, color: _orange),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Rechercher des produits en gros',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 13.5, color: _faint)),
                    ),
                  ]),
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickImageSearch,
              child: const SizedBox(
                width: 40, height: 38,
                child: Icon(Icons.photo_camera_outlined, size: 18, color: Color(0xFF6B7785)),
              ),
            ),
          ]),
        ),
      );

  Widget _cartIcon(BuildContext context, int n) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.go('/panier'),
        child: SizedBox(
          width: 34, height: 40,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            const Icon(Icons.shopping_cart_outlined, size: 23, color: _ink),
            if (n > 0)
              Positioned(
                top: 2, right: -4,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(9)),
                  child: Text(n > 99 ? '99+' : '$n',
                      style: AppTheme.body(size: 10, weight: FontWeight.w800, color: Colors.white)),
                ),
              ),
          ]),
        ),
      );

  /// Panier sur la photo (version ronde blanche).
  Widget _cartGlass(BuildContext context) => Consumer(builder: (ctx, ref, _) {
        final n = ref.watch(cartProvider).count;
        return Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.92),
            shape: BoxShape.circle,
            boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 4, offset: Offset(0, 1))],
          ),
          child: _cartIcon(ctx, n),
        );
      });

  /// Recherche par image : galerie ou appareil photo, puis /visual-search.
  Future<void> _pickImageSearch() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 6),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choisir dans la galerie'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Prendre une photo'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          const SizedBox(height: 6),
        ]),
      ),
    );
    if (source == null) return;
    try {
      final x = await ImagePicker().pickImage(source: source, imageQuality: 85);
      if (x == null || !mounted) return;
      context.push('/visual-search', extra: x.path);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d’ouvrir l’image.')));
      }
    }
  }

'''
s = s[:i] + NEW + s[j:]
p.write_text(s, encoding='utf-8')
print('OK : barre de recherche de la fiche produit (product_screen.dart)')
