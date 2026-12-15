"""Mobile v100 : une pub qui échoue ne bloque plus les pubs pour toute la session.
Après un échec, les emplacements pub disparaissent (pas de trou), puis l'app RÉESSAIE toute seule :
30 s, 1 min, 2 min, puis toutes les 5 min. Dès qu'une pub se charge, tout repart à zéro.
Depuis la racine du projet mobile : python patch_pubs_reessai.py"""
from pathlib import Path

def load(path):
    p = Path(path)
    if not p.exists():
        raise SystemExit(f'ERREUR fichier introuvable : {path} (rien modifié)')
    return p, p.read_text(encoding='utf-8')

pp, sp = load('lib/widgets/native_ad_pool.dart')
pt, st = load('lib/widgets/native_ad_tile.dart')

if 'markNoFill' in sp and 'markNoFill' in st:
    print('déjà fait'); raise SystemExit(0)

pairs_pool = [
 ("import 'dart:io' show Platform;\n", "import 'dart:async';\nimport 'dart:io' show Platform;\n"),
 ("  static final ValueNotifier<bool> noFill = ValueNotifier<bool>(false);\n  static bool _started = false;\n",
  "  static final ValueNotifier<bool> noFill = ValueNotifier<bool>(false);\n"
  "  static bool _started = false;\n\n"
  "  // Réessais automatiques après un échec (secondes) : 30 s, 1 min, 2 min, puis toutes les 5 min.\n"
  "  static const _retryDelays = <int>[30, 60, 120, 300];\n"
  "  static int _retryStep = 0;\n"
  "  static Timer? _retryTimer;\n\n"
  "  /// Une demande de pub a échoué : plus d'emplacement pub pour l'instant (aucun trou), puis l'app\n"
  "  /// réessaie toute seule. La session n'est JAMAIS bloquée pour de bon.\n"
  "  static void markNoFill() {\n"
  "    noFill.value = true;\n"
  "    if (_retryTimer?.isActive ?? false) return;\n"
  "    final s = _retryDelays[_retryStep < _retryDelays.length ? _retryStep : _retryDelays.length - 1];\n"
  "    _retryStep++;\n"
  "    _retryTimer = Timer(Duration(seconds: s), () {\n"
  "      _retryTimer = null;\n"
  "      noFill.value = false; // les emplacements reviennent → une nouvelle demande de pub part\n"
  "    });\n"
  "  }\n\n"
  "  /// Une pub s'est chargée : on repart à zéro.\n"
  "  static void markFilled() {\n"
  "    _retryTimer?.cancel();\n"
  "    _retryTimer = null;\n"
  "    _retryStep = 0;\n"
  "    noFill.value = false;\n"
  "  }\n"),
]
pairs_tile = [
 ("      if (!_loaded) AdsService.noFill.value = true;\n", "      if (!_loaded) AdsService.markNoFill();\n"),
 ("            AdsService.noFill.value = false;\n            if (mounted) setState(() => _loaded = true);\n",
  "            AdsService.markFilled();\n            if (mounted) setState(() => _loaded = true);\n"),
 ("            AdsService.noFill.value = true;\n            if (mounted) setState(() => _givenUp = true);\n",
  "            AdsService.markNoFill();\n            if (mounted) setState(() => _givenUp = true);\n"),
]
for s, pairs, name in ((sp, pairs_pool, 'native_ad_pool.dart'), (st, pairs_tile, 'native_ad_tile.dart')):
    for old, new in pairs:
        if s.count(old) != 1:
            raise SystemExit(f'ERREUR ancrage introuvable ({s.count(old)}) dans {name} : {old[:70]} (rien modifié)')
for old, new in pairs_pool: sp = sp.replace(old, new, 1)
for old, new in pairs_tile: st = st.replace(old, new, 1)
pp.write_text(sp, encoding='utf-8'); pt.write_text(st, encoding='utf-8')
print('OK', pp, pt)
