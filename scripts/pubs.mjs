// Pubs de l'app (Unity LevelPlay + Meta), Android et iPhone.
//   node scripts/pubs.mjs          état actuel
//   node scripts/pubs.mjs on       ajoute le SDK et les réglages
//   node scripts/pubs.mjs off      retire tout, fichiers comme avant
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

process.chdir(path.join(path.dirname(fileURLToPath(import.meta.url)), '..'))
const IDS = ['su67r6k2v3', 'v9wttpbfk9', 'n38lu8286q']      // ironSource, puis les deux de Meta
const skan = IDS.map((i) => `\t\t\t<dict>\n\t\t\t\t<key>SKAdNetworkIdentifier</key>\n\t\t\t\t<string>${i}.skadnetwork</string>\n\t\t\t</dict>`).join('\n')

// [fichier, repère, texte ajouté, 'avant' | 'apres' le repère, début et fin de commentaire]
const ADD = [
  ['pubspec.yaml', /^dependencies:\n  flutter:\n    sdk: flutter\n/m, '  unity_levelplay_mediation: 9.5.0\n', 'apres', '  # ', ''],
  ['lib/main.dart', /^import 'app\.dart';\n/m, "import 'widgets/pub_native.dart';\n", 'apres', '// ', ''],
  ['lib/main.dart', /^  runApp\(/m, '  demarrerPubs();\n', 'avant', '  // ', ''],
  ['android/app/build.gradle.kts', /^    coreLibraryDesugaring\(.*\n/m,
    '    implementation("com.google.android.gms:play-services-appset:16.1.0")\n    implementation("com.google.android.gms:play-services-ads-identifier:18.2.0")\n    implementation("com.unity3d.ads-mediation:facebook-adapter:5.8.0")\n', 'apres', '    // ', ''],
  ['ios/Podfile', /^  flutter_install_all_ios_pods .*\n/m, "  pod 'IronSourceFacebookAdapter', '5.6.0.0'\n", 'apres', '  # ', ''],
  ['ios/Runner/Info.plist', /^\t<dict>\n/m,
    `\t\t<key>SKAdNetworkItems</key>\n\t\t<array>\n${skan}\n\t\t</array>\n\t\t<key>NSUserTrackingUsageDescription</key>\n\t\t<string>Votre accord permet d'afficher des publicités plus proches de vos besoins.</string>\n`, 'apres', '\t\t<!-- ', ' -->'],
]
const MANIFEST = 'android/app/src/main/AndroidManifest.xml'
const ID_OFF = '<uses-permission android:name="com.google.android.gms.permission.AD_ID" tools:node="remove" />'
const ID_ON = '<uses-permission android:name="com.google.android.gms.permission.AD_ID" />'
const SRC = 'scripts/pubs/pub_native.dart.txt', DST = 'lib/widgets/pub_native.dart'

const files = {}
const stop = (m) => { console.error(`✗ ${m}\n  Rien n'a été modifié.`); process.exit(1) }
const get = (f) => {
  if (!files[f]) {
    if (!fs.existsSync(f)) stop(`${f} introuvable`)
    const raw = fs.readFileSync(f, 'utf8')
    files[f] = { raw, crlf: raw.includes('\r\n'), s: raw.replace(/\r\n/g, '\n') }
  }
  return files[f]
}
const BLOCK = /^[^\n]*PUBS-DEBUT[^\n]*\n[\s\S]*?PUBS-FIN[^\n]*\n/gm
const isOn = () => get('pubspec.yaml').s.includes('PUBS-DEBUT')

const cmd = process.argv[2]
if (!cmd) { console.log(isOn() ? 'Pubs : ALLUMÉES' : 'Pubs : COUPÉES'); process.exit(0) }
if (cmd !== 'on' && cmd !== 'off') stop('écris « on » ou « off »')

for (const [f] of ADD) get(f).s = get(f).s.replace(BLOCK, '')      // repart toujours d'un fichier propre
const man = get(MANIFEST)
if (cmd === 'on') {
  if (/^  unity_levelplay_mediation:/m.test(get('pubspec.yaml').s)) stop('unity_levelplay_mediation est déjà écrit à la main dans pubspec.yaml : enlève cette ligne')
  for (const [f, re, text, side, open, close] of ADD) {
    const file = get(f), hit = file.s.match(re)
    if (!hit) stop(`repère introuvable dans ${f}`)
    const block = `${open}PUBS-DEBUT${close}\n${text}${open}PUBS-FIN${close}\n`
    const at = hit.index + (side === 'apres' ? hit[0].length : 0)
    file.s = file.s.slice(0, at) + block + file.s.slice(at)
  }
  if (!man.s.includes(ID_OFF) && !man.s.includes(ID_ON)) stop(`ligne AD_ID introuvable dans ${MANIFEST}`)
  man.s = man.s.replace(ID_OFF, ID_ON)
  if (!fs.existsSync(SRC)) stop(`${SRC} introuvable`)
} else man.s = man.s.replace(ID_ON, ID_OFF)

for (const [f, { raw, crlf, s }] of Object.entries(files)) {
  const out = crlf ? s.replace(/\n/g, '\r\n') : s
  if (out !== raw) { fs.writeFileSync(f, out); console.log(`✓ ${f}`) }
}
if (cmd === 'on') { fs.copyFileSync(SRC, DST); console.log(`✓ ${DST}`) } else fs.rmSync(DST, { force: true })
console.log(cmd === 'on' ? 'Pubs ALLUMÉES. Lance maintenant : flutter pub get' : 'Pubs COUPÉES. Lance maintenant : flutter pub get')
