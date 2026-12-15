"""Mobile v98 : mode diagnostic des pubs (désactivé par défaut, donc sans effet sur la version publiée).
Avec  --dart-define=ADS_DEBUG=true  : journaux détaillés des réseaux (Meta...) + écran Test Suite LevelPlay.
Depuis la racine du projet mobile : python patch_ads_diagnostic.py"""
from pathlib import Path

target = None
for f in Path('lib').rglob('*.dart'):
    t = f.read_text(encoding='utf-8')
    if 'class AdsService' in t and 'LevelPlayInitRequest' in t:
        target = f; break
if target is None:
    raise SystemExit('ERREUR : fichier AdsService introuvable dans lib/ (rien modifié)')

s = target.read_text(encoding='utf-8')
if 'ADS_DEBUG' in s:
    print('déjà fait', target); raise SystemExit(0)

pairs = [
 ("  static bool get enabled => !kIsWeb && Platform.isAndroid && appKey.isNotEmpty;",
  "  /// Diagnostic (jamais actif dans la version publiée) :\n"
  "  ///   flutter run --release --dart-define=LEVELPLAY_APP_KEY=xxxx --dart-define=ADS_DEBUG=true\n"
  "  static const adsDebug = bool.fromEnvironment('ADS_DEBUG');\n\n"
  "  static bool get enabled => !kIsWeb && Platform.isAndroid && appKey.isNotEmpty;"),
 ("      final request = LevelPlayInitRequest.builder(AdsConfig.appKey).build();",
  "      if (AdsConfig.adsDebug) {\n"
  "        // journaux détaillés des réseaux (Meta, ironSource...) + Test Suite : seulement en diagnostic\n"
  "        LevelPlay.setAdaptersDebug(true);\n"
  "        LevelPlay.setMetaData({'is_test_suite': ['enable']});\n"
  "      }\n"
  "      final request = LevelPlayInitRequest.builder(AdsConfig.appKey).build();"),
 ("    debugPrint('ADS INIT OK');\n    AdsService.ready.value = true;",
  "    debugPrint('ADS INIT OK');\n    AdsService.ready.value = true;\n"
  "    if (AdsConfig.adsDebug) LevelPlay.launchTestSuite();"),
]
for old, new in pairs:
    if s.count(old) != 1:
        raise SystemExit(f'ERREUR ancrage introuvable ({s.count(old)}) : {old[:70]} (rien modifié)')
for old, new in pairs:
    s = s.replace(old, new, 1)
target.write_text(s, encoding='utf-8')
print('OK', target)
