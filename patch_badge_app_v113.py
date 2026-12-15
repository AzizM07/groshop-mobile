# patch_badge_app_v113.py — GROSHOP mobile : achat du badge Vérifié (BADGE_APP_V113)
import io, os, sys
MARK = 'BADGE_APP_V113'
root = os.getcwd()
def rd(p):
    with io.open(p, 'r', encoding='utf-8', newline='') as f: return f.read()
def wr(p, s):
    with io.open(p, 'w', encoding='utf-8', newline='') as f: f.write(s)
edits = {}
def edit(rel, old, new, what):
    p = os.path.join(root, rel)
    if not os.path.exists(p): print('ERREUR fichier introuvable :', rel); sys.exit(1)
    if rel not in edits:
        s = rd(p); edits[rel] = [s.replace('\r\n', '\n'), '\r\n' if '\r\n' in s else '\n']
    if edits[rel][0].count(old) != 1: print('ERREUR ancrage introuvable :', rel, '->', what); sys.exit(1)
    edits[rel][0] = edits[rel][0].replace(old, new)

scr = os.path.join(root, 'lib/features/supplier/supplier_badge_screen.dart')
if not os.path.exists(scr): print('ERREUR supplier_badge_screen.dart absent (zip non extrait ?)'); sys.exit(1)
if 'supplier_badge_screen' in rd(os.path.join(root, 'lib/routing/app_router.dart')): print('deja applique'); sys.exit(0)

edit('lib/routing/app_router.dart', "import '../features/supplier/supplier_verification_screen.dart';",
     "import '../features/supplier/supplier_verification_screen.dart';\nimport '../features/supplier/supplier_badge_screen.dart'; // " + MARK, 'import')
edit('lib/routing/app_router.dart', "      GoRoute(path: '/supplier/verification', builder: (_, __) => const SupplierVerificationScreen()),",
     "      GoRoute(path: '/supplier/verification', builder: (_, __) => const SupplierVerificationScreen()),\n      GoRoute(path: '/supplier/badge', builder: (_, __) => const SupplierBadgeScreen()),", 'route')
edit('lib/features/supplier/supplier_settings_screen.dart',
     "                _RowData(Icons.insights_rounded, _blue, _blueSoft, 'Statistiques', '',\n                    onTap: () => context.push('/supplier/stats')),",
     "                _RowData(Icons.insights_rounded, _blue, _blueSoft, 'Statistiques', '',\n                    onTap: () => context.push('/supplier/stats')),\n                _RowData(Icons.workspace_premium_rounded, _orange, _orangeSoft, 'Badge Vérifié', '99 DT / an',\n                    onTap: () => context.push('/supplier/badge')),", 'settings row')
for rel, (s, n) in edits.items():
    wr(os.path.join(root, rel), s.replace('\n', n)); print('OK', rel)
print('Termine.')
