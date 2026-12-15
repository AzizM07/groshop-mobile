# patch_badge_route_app_v115.py — app : « Demander le badge » ouvrait le support -> ouvre maintenant l'achat du badge (BADGE_ROUTE_V115)
import io, os, sys
root = os.getcwd()
edits = {}
def edit(rel, old, new, what):
    p = os.path.join(root, rel)
    if not os.path.exists(p): print('ERREUR fichier introuvable :', rel); sys.exit(1)
    if rel not in edits:
        with io.open(p, 'r', encoding='utf-8', newline='') as f: s = f.read()
        edits[rel] = [s.replace('\r\n', '\n'), '\r\n' if '\r\n' in s else '\n']
    if edits[rel][0].count(old) != 1: print('ERREUR ancrage introuvable :', rel, '->', what); sys.exit(1)
    edits[rel][0] = edits[rel][0].replace(old, new)

S = 'lib/features/supplier/supplier_settings_screen.dart'
M = 'lib/data/models/supplier_models.dart'
p = os.path.join(root, M)
if os.path.exists(p):
    with io.open(p, 'r', encoding='utf-8', newline='') as f:
        if 'BADGE_ROUTE_V115' in f.read(): print('deja applique'); sys.exit(0)

edit(M, "  final String verificationStatus;\n  final String? logoUrl;",
        "  final String verificationStatus;\n  final bool badgeActive; // BADGE_ROUTE_V115\n  final String? logoUrl;", 'champ')
edit(M, "    this.verificationStatus = 'pending',\n    this.logoUrl,",
        "    this.verificationStatus = 'pending',\n    this.badgeActive = false,\n    this.logoUrl,", 'constructeur')
edit(M, "      verificationStatus: m['verification_status']?.toString() ?? 'pending',\n      logoUrl: store['logo_url']?.toString(),",
        "      verificationStatus: m['verification_status']?.toString() ?? 'pending',\n      badgeActive: m['badge_active'] == true,\n      logoUrl: store['logo_url']?.toString(),", 'fromJson')
edit(S, "    final owned = p.verificationStatus == 'verified';",
        "    final owned = p.verificationStatus == 'verified' || p.badgeActive;", 'owned')
edit(S, "                if (!owned) context.push('/assistance');",
        "                if (!owned) context.push('/supplier/badge');", 'route')
edit(S, "child: Text(owned ? \"Fermer\" : \"Demander le badge\",",
        "child: Text(owned ? \"Fermer\" : \"Acheter le badge · 99 TND / an\",", 'libelle')
for rel, (s, n) in edits.items():
    with io.open(os.path.join(root, rel), 'w', encoding='utf-8', newline='') as f: f.write(s.replace('\n', n))
    print('OK', rel)
print('Termine.')
