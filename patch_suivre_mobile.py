"""GROSHOP mobile v94 : « Suivre » fonctionnel (connexion obligatoire).
Depuis la racine du projet : python patch_suivre_mobile.py"""
from pathlib import Path

def edit(path, pairs):
    p = Path(path); s = p.read_text(encoding='utf-8')
    for old, new, tag in pairs:
        if tag in s:
            continue
        if s.count(old) != 1:
            raise SystemExit(f'ERREUR ancrage introuvable dans {path} :\n{old[:90]}')
        s = s.replace(old, new, 1)
    p.write_text(s, encoding='utf-8'); print('OK', path)

edit('lib/data/models/supplier_profile_models.dart', [
 ("  final bool verified;\n  final double ratingAvg;\n  final int ratingCount, followersCount, totalProducts;\n",
  "  final bool verified;\n  final bool isFollowing; // l'utilisateur connecté suit déjà cette boutique\n  final double ratingAvg;\n  final int ratingCount, followersCount, totalProducts;\n",
  "final bool isFollowing;"),
 ("    this.totalProducts = 0,\n    required this.store,\n    required this.reviews,\n  });",
  "    this.totalProducts = 0,\n    this.isFollowing = false,\n    required this.store,\n    required this.reviews,\n  });",
  "this.isFollowing = false"),
 ("      totalProducts: _toI(j['total_products']),\n",
  "      totalProducts: _toI(j['total_products']),\n      isFollowing: j['is_following'] == true,\n",
  "isFollowing: j['is_following']"),
])

edit('lib/features/supplier/supplier_profile_screen.dart', [
 ("import '../../data/api/supplier_api.dart';\n",
  "import '../../data/api/supplier_api.dart';\nimport '../../data/api/account_api.dart' show accountApiProvider;\nimport '../../state/auth_provider.dart';\n",
  "show accountApiProvider"),
 ("  bool _following = false;\n",
  "  bool _following = false;\n  bool _followBusy = false;\n  int _followers = 0;\n",
  "bool _followBusy"),
 ("      setState(() { _sp = profile; _products = products; _loading = false; });",
  "      setState(() {\n        _sp = profile;\n        _products = products;\n        _following = profile.isFollowing;\n        _followers = profile.followersCount;\n        _loading = false;\n      });",
  "_following = profile.isFollowing;"),
 ("""  void _toggleFollow() {
    HapticFeedback.selectionClick();
    setState(() => _following = !_following);
  }""",
  """  Future<void> _toggleFollow() async {
    if (_followBusy || _sp == null) return;
    HapticFeedback.selectionClick();
    // Suivre une boutique : réservé aux utilisateurs connectés.
    if (!(ref.read(authProvider).valueOrNull?.isAuthenticated ?? false)) {
      context.push('/login');
      return;
    }
    final was = _following;
    setState(() {
      _followBusy = true;
      _following = !was;
      _followers = (_followers + (was ? -1 : 1)).clamp(0, 1 << 30).toInt();
    });
    try {
      final api = ref.read(accountApiProvider);
      if (was) {
        await api.unfollowShop(_sp!.id);
      } else {
        await api.followShop(_sp!.id);
      }
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _following = was;
        _followers = (_followers + (was ? 1 : -1)).clamp(0, 1 << 30).toInt();
      });
      if (e.response?.statusCode == 401) {
        context.push('/login');
      } else {
        _snack("Impossible de modifier l'abonnement pour le moment.");
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _following = was;
        _followers = (_followers + (was ? 1 : -1)).clamp(0, 1 << 30).toInt();
      });
      _snack("Impossible de modifier l'abonnement pour le moment.");
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }""", "Future<void> _toggleFollow()"),
 ("cell(_fmtCount(sp.followersCount), 'Abonnés', _blue)", "cell(_fmtCount(_followers), 'Abonnés', _blue)", "cell(_fmtCount(_followers)"),
])
