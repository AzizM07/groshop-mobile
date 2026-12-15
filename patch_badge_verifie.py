# -*- coding: utf-8 -*-
"""Badge Verifie : seul le badge ACHETE ('verified') s'affiche aux acheteurs ; badge grise + achat dans l'espace fournisseur."""
import sys, os

def load(p):
    raw = open(p, 'r', encoding='utf-8', newline='').read()
    return raw, ('\r\n' in raw), raw.replace('\r\n', '\n')

def save(p, s, crlf):
    if crlf: s = s.replace('\n', '\r\n')
    open(p, 'w', encoding='utf-8', newline='').write(s)

FILES = {
    'models': os.path.join('lib', 'data', 'models', 'supplier_profile_models.dart'),
    'detail': os.path.join('lib', 'data', 'models', 'product_detail.dart'),
    'settings': os.path.join('lib', 'features', 'supplier', 'supplier_settings_screen.dart'),
}
for k, p in FILES.items():
    if not os.path.exists(p):
        print('ERREUR fichier introuvable:', p); sys.exit(1)

data = {k: load(p) for k, p in FILES.items()}
if 'BADGE_VERIFIE_V102' in data['settings'][2]:
    print('Deja applique, rien a faire.'); sys.exit(0)

edits = {'models': [], 'detail': [], 'settings': []}

# 1) Profil public : badge seulement pour le badge achete
edits['models'].append((
"verified: ['approved', 'verified'].contains(_s(j['verification_status'])),",
"verified: _s(j['verification_status']) == 'verified', // badge acheté seulement (approved = simple compte validé)"))

# 2) Fiche produit
edits['detail'].append((
"supplierVerified: j['supplier_verified'] == 'approved',",
"supplierVerified: j['supplier_verified'] == 'verified', // badge acheté seulement"))

# 3) Espace fournisseur
S = edits['settings']

S.append((
"  'approved': _Verif('Vérifié', _green, _greenSoft, Icons.verified_rounded),\n",
"  'approved': _Verif('Compte validé', _green, _greenSoft, Icons.check_circle_rounded),\n"
"  'verified': _Verif('Compte vérifié', _blue, _blueSoft, Icons.verified_rounded),\n"))

S.append((
"""                _RowData(
                  p.verificationStatus == 'approved' ? Icons.verified_rounded : Icons.fact_check_outlined,
                  p.verificationStatus == 'approved' ? _green : _orange,
                  p.verificationStatus == 'approved' ? _greenSoft : _orangeSoft,
                  'Vérification',
                  p.verificationStatus == 'approved'
                      ? 'Vérifié'""",
"""                _RowData(
                  (p.verificationStatus == 'approved' || p.verificationStatus == 'verified') ? Icons.check_circle_rounded : Icons.fact_check_outlined,
                  (p.verificationStatus == 'approved' || p.verificationStatus == 'verified') ? _green : _orange,
                  (p.verificationStatus == 'approved' || p.verificationStatus == 'verified') ? _greenSoft : _orangeSoft,
                  'Vérification',
                  (p.verificationStatus == 'approved' || p.verificationStatus == 'verified')
                      ? 'Validé'"""))

SHEET = '''// BADGE_VERIFIE_V102 : feuille « Badge Vérifié » (vue seulement par le fournisseur)
void _showVerifiedSheet(BuildContext context, bool owned) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: _divider, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 22),
            Icon(Icons.verified_rounded, size: 58, color: owned ? _blue : const Color(0xFFC9C9D4)),
            const SizedBox(height: 12),
            Text(owned ? "Votre boutique a le badge Vérifié" : "Obtenez le badge Vérifié",
                textAlign: TextAlign.center,
                style: AppTheme.body(size: 19, weight: FontWeight.w800, color: _ink)),
            const SizedBox(height: 6),
            Text(
                owned
                    ? "Le badge bleu est visible sur votre profil et sur vos produits."
                    : "Pour l'instant, vous seul voyez ce badge en gris. Les acheteurs ne le voient pas tant que vous ne l'avez pas obtenu.",
                textAlign: TextAlign.center,
                style: AppTheme.body(size: 13.5, color: _mute).copyWith(height: 1.35)),
            const SizedBox(height: 18),
            for (final b in const [
              "Badge bleu visible sur votre profil et vos produits",
              "Meilleure visibilité dans les résultats",
              "Plus de confiance de la part des acheteurs",
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 18, color: _green),
                    const SizedBox(width: 10),
                    Expanded(child: Text(b, style: AppTheme.body(size: 13.5, color: _ink))),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {
                Navigator.pop(ctx);
                if (!owned) context.push('/assistance');
              },
              child: Container(
                width: double.infinity,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: owned ? _tile : _orange,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(owned ? "Fermer" : "Demander le badge",
                    style: AppTheme.body(size: 15, weight: FontWeight.w700, color: owned ? _ink : Colors.white)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

'''
S.append(("class _Hero extends StatelessWidget {\n", SHEET + "class _Hero extends StatelessWidget {\n"))

S.append((
"    final shortId = p.id.length > 8 ? p.id.substring(0, 8).toUpperCase() : p.id.toUpperCase();\n",
"    final shortId = p.id.length > 8 ? p.id.substring(0, 8).toUpperCase() : p.id.toUpperCase();\n"
"    final owned = p.verificationStatus == 'verified';\n"))

S.append((
"""                    Text(company,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: AppTheme.body(size: 19, weight: FontWeight.w800, color: _ink)),
                    const SizedBox(height: 7),
""",
"""                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(company,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppTheme.body(size: 19, weight: FontWeight.w800, color: _ink)),
                        ),
                        const SizedBox(width: 6),
                        // Badge : bleu s'il est obtenu, grisé sinon (seul le fournisseur le voit)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _showVerifiedSheet(context, owned),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(Icons.verified_rounded, size: 22,
                                color: owned ? _blue : const Color(0xFFD0D0DA)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
"""))

S.append((
"""                    const SizedBox(height: 10),

                    // E-mail · ID (copiable)""",
"""                    if (!owned) ...[
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _showVerifiedSheet(context, false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(999)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.verified_outlined, size: 14, color: _mute),
                              const SizedBox(width: 5),
                              Text("Badge Vérifié · Obtenir",
                                  style: AppTheme.body(size: 11.5, weight: FontWeight.w600, color: _mute)),
                              const SizedBox(width: 2),
                              const Icon(Icons.chevron_right_rounded, size: 15, color: _mute),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),

                    // E-mail · ID (copiable)"""))

# verification des ancrages AVANT toute ecriture
for k in edits:
    s = data[k][2]
    for a, _ in edits[k]:
        n = s.count(a)
        if n != 1:
            print('ERREUR ancrage introuvable (%d occurrences) dans %s :' % (n, FILES[k]))
            print(a[:160]); sys.exit(1)

for k in edits:
    raw, crlf, s = data[k]
    for a, b in edits[k]:
        s = s.replace(a, b)
    save(FILES[k], s, crlf)
print('OK : badge verifie applique (3 fichiers)')
