# patch_export_v108.py — GROSHOP mobile (à lancer depuis groshop_mobile)
# Export Excel des produits : téléchargement DANS l'app puis feuille de partage
# (Excel, Drive, WhatsApp, e-mail…) au lieu d'ouvrir une page blanche dans le navigateur.
import sys
MARK = 'EXPORT_V108'

def rd(p):
    with open(p, encoding='utf-8', newline='') as f: raw = f.read()
    return ('\r\n' in raw), raw.replace('\r\n', '\n')
def wr(p, crlf, s):
    with open(p, 'w', encoding='utf-8', newline='') as f: f.write(s.replace('\n', '\r\n') if crlf else s)
def die(m): print('ERREUR ancrage introuvable:', m); sys.exit(1)

P = 'lib/features/supplier/supplier_products_screen.dart'
Y = 'pubspec.yaml'
c1, s = rd(P); c2, y = rd(Y)
if MARK in s: print('déjà appliqué'); sys.exit(0)

old = """      final ok = await launchUrl(Uri.parse('${AppConfig.apiBaseUrl}$path'), mode: LaunchMode.externalApplication);
      if (!ok) _snack('Export impossible. Réessayez.');
"""
new = """      // """ + MARK + """ : on télécharge le fichier dans l'app puis on ouvre la feuille de partage.
      final url = '${AppConfig.apiBaseUrl}$path';
      try {
        final dir = await getTemporaryDirectory();
        final day = DateTime.now().toIso8601String().substring(0, 10);
        final file = '${dir.path}/produits-groshop-$day.xlsx';
        await Dio().download(url, file, options: Options(receiveTimeout: const Duration(seconds: 120)));
        await Share.shareXFiles(
          [XFile(file, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
          text: 'Catalogue GROSHOP',
        );
      } catch (_) {
        // secours : l'ancien comportement (navigateur du téléphone)
        final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        if (!ok) _snack('Export impossible. Réessayez.');
      }
"""
if s.count(old) != 1: die('launchUrl export')
s = s.replace(old, new)
imp = "import 'package:url_launcher/url_launcher.dart';\n"
if s.count(imp) != 1: die('import url_launcher')
s = s.replace(imp, imp + "import 'package:dio/dio.dart' show Dio, Options;\nimport 'package:path_provider/path_provider.dart';\nimport 'package:share_plus/share_plus.dart';\n")

ya = "  url_launcher: ^6.3.2\n"
if y.count(ya) != 1: die('pubspec url_launcher')
if 'share_plus' not in y: y = y.replace(ya, ya + "  share_plus: ^10.1.4\n")
wr(P, c1, s); wr(Y, c2, y)
print('OK : export Excel -> feuille de partage. Lance ensuite: flutter pub get')
