// App : envoie un « ping » anonyme à l'ouverture (installations + utilisateurs actifs dans l'admin).
import fs from 'node:fs'
const file = 'lib/main.dart'
if (!fs.existsSync(file) || !fs.existsSync('lib/core/app_ping.dart')) { console.error('✗ lib/main.dart ou lib/core/app_ping.dart introuvable (dézippez à la racine de groshop_mobile)'); process.exit(1) }
const raw = fs.readFileSync(file, 'utf8'), crlf = raw.includes('\r\n')
let s = raw.replace(/\r\n/g, '\n')
if (s.includes('AppPingGate')) { console.log('= déjà fait : ' + file); process.exit(0) }
const re = /child: _PushGate\(enabled: firebaseReady, child: const GroshopApp\(\)\),/
if (!re.test(s)) { console.error('✗ repère introuvable : child: _PushGate(enabled: firebaseReady, child: const GroshopApp()),'); process.exit(1) }
s = s.replace(re, 'child: AppPingGate(child: _PushGate(enabled: firebaseReady, child: const GroshopApp())),')
s = s.replace("import 'core/push_service.dart';", "import 'core/app_ping.dart';\nimport 'core/push_service.dart';")
if (!s.includes("import 'core/app_ping.dart';")) { console.error("✗ import push_service introuvable"); process.exit(1) }
fs.writeFileSync(file, crlf ? s.replace(/\n/g, '\r\n') : s)
console.log('✓ modifié : ' + file)
