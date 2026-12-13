// App acheteur : messages « en direct »
//   • badge rouge/orange sur l'onglet Messages (non lus), mis à jour toutes les 6 s + à chaque notif
//   • la liste des conversations se rafraîchit toute seule (sans clignoter)
//   • notif reçue app ouverte : la liste/le badge se mettent à jour ; si on est déjà DANS cette conversation,
//     pas de bannière en double (le message apparaît directement dans le fil)
import fs from 'node:fs'
let allOk = true
function edit(file, fn, done) {
  if (!fs.existsSync(file)) { console.error('✗ fichier absent : ' + file); allOk = false; return }
  const raw = fs.readFileSync(file, 'utf8'), crlf = raw.includes('\r\n')
  let s = raw.replace(/\r\n/g, '\n')
  if (s.includes(done)) { console.log('= déjà fait : ' + file); return }
  const out = fn(s)
  if (!out) { allOk = false; return }
  fs.writeFileSync(file, crlf ? out.replace(/\n/g, '\r\n') : out)
  console.log('✓ modifié : ' + file)
}
const miss = (f, w) => { console.error(`✗ repère introuvable dans ${f} → ${w}`); return null }

edit('lib/core/push_service.dart', (s) => {
  const f = 'lib/core/push_service.dart'
  const a = 'static final PushService instance = PushService._();'
  if (!s.includes(a)) return miss(f, a)
  s = s.replace(a, a + `

  /// +1 à chaque notification reçue app ouverte → les écrans (messages, badge) se rafraîchissent.
  final ValueNotifier<int> ticks = ValueNotifier<int>(0);`)
  const re = /(void _showForeground\(RemoteMessage m\) async \{\n)(\s*final n = m\.notification;\n\s*if \(n == null\) return;\n)/
  if (!re.test(s)) return miss(f, '_showForeground(...)')
  s = s.replace(re, `$1    ticks.value++;
$2    if (_isViewingLink(m.data['link'])) return; // déjà dans cette conversation : pas de bannière en double
`)
  const b = '  /// Tap sur un message FCM (arrière-plan / app fermée).'
  if (!s.includes(b)) return miss(f, b)
  s = s.replace(b, `  /// Vrai si l'écran affiché est déjà la conversation visée par la notification.
  bool _isViewingLink(dynamic link) {
    try {
      var path = (link ?? '').toString().trim();
      if (!path.contains('/messages/')) return false;
      final u = Uri.tryParse(path);
      if (u != null && u.hasScheme) path = u.path;
      path = _webToApp(path);
      final q = path.indexOf('?');
      if (q >= 0) path = path.substring(0, q);
      final cur = _router?.routerDelegate.currentConfiguration.uri.path;
      return cur != null && cur == path;
    } catch (_) {
      return false;
    }
  }

` + b)
  return s
}, '_isViewingLink')

edit('lib/features/messages/messages_screen.dart', (s) => {
  const f = 'lib/features/messages/messages_screen.dart'
  if (!/child: convs\.when\(\n/.test(s)) return miss(f, 'convs.when(')
  return s.replace(/child: convs\.when\(\n/, 'child: convs.when(\n              skipLoadingOnReload: true, // pas de spinner à chaque rafraîchissement automatique\n')
}, 'skipLoadingOnReload')

edit('lib/features/shell/buyer_shell.dart', (s) => {
  const f = 'lib/features/shell/buyer_shell.dart'
  const imp = "import '../../state/cart_provider.dart';"
  if (!s.includes(imp)) return miss(f, imp)
  s = s.replace(imp, imp + "\nimport '../../state/unread_provider.dart';\nimport 'live_messages_refresh.dart';")
  if (!s.includes('body: shell,')) return miss(f, 'body: shell,')
  s = s.replace('body: shell,', 'body: LiveMessagesRefresh(child: shell),')
  const c = 'final count = showCartBadge ? ref.watch(cartProvider).count : 0;'
  if (!s.includes(c)) return miss(f, c)
  s = s.replace(c, "final count = showCartBadge\n        ? ref.watch(cartProvider).count\n        : (label == 'Messages' ? ref.watch(unreadMessagesProvider) : 0);")
  return s
}, 'LiveMessagesRefresh')

if (!allOk) process.exitCode = 1
