# patch_share_v109.py — GROSHOP mobile (à lancer depuis groshop_mobile)
# Corrige le conflit de versions : share_plus ^10 vs package_info_plus ^10 (win32).
# → share_plus ^13.3.1 et nouvelle écriture du partage.
import sys
def rd(p):
    with open(p, encoding='utf-8', newline='') as f: raw = f.read()
    return ('\r\n' in raw), raw.replace('\r\n', '\n')
def wr(p, crlf, s):
    with open(p, 'w', encoding='utf-8', newline='') as f: f.write(s.replace('\n', '\r\n') if crlf else s)

P = 'lib/features/supplier/supplier_products_screen.dart'; Y = 'pubspec.yaml'
c1, s = rd(P); c2, y = rd(Y)
if 'share_plus: ^10.1.4' in y:
    y = y.replace('share_plus: ^10.1.4', 'share_plus: ^13.3.1')
elif 'share_plus: ^13.3.1' not in y:
    print('ERREUR ancrage introuvable : share_plus dans pubspec.yaml'); sys.exit(1)
old = """        await Share.shareXFiles(
          [XFile(file, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
          text: 'Catalogue GROSHOP',
        );
"""
new = """        await SharePlus.instance.share(ShareParams(
          files: [XFile(file, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
          text: 'Catalogue GROSHOP',
        ));
"""
if old in s: s = s.replace(old, new)
elif 'SharePlus.instance.share' not in s:
    print('ERREUR ancrage introuvable : appel Share.shareXFiles'); sys.exit(1)
wr(P, c1, s); wr(Y, c2, y)
print('OK : share_plus ^13.3.1 + SharePlus.instance.share')
