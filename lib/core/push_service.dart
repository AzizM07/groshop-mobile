// lib/core/push_service.dart — GROSHOP mobile
// Notifications push via Firebase Cloud Messaging (FCM).
//
// • Enregistre le token FCM de l'appareil auprès de Django
//   (POST /notifications/register/ — même endpoint que le site web).
// • Affiche les notifications reçues quand l'app est OUVERTE (Android ne le
//   fait pas tout seul) via flutter_local_notifications.
// • Au tap sur une notification, ouvre l'écran indiqué par `data.link`
//   (ex. « /produit/<id> », « /commandes », ou une URL https://groshop.tn/...).
//
// Dépendances :
//   flutter pub add firebase_core firebase_messaging flutter_local_notifications

import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import 'app_links.dart';
import '../firebase_options.dart'; // généré par `flutterfire configure`

/// Messages reçus app fermée / en arrière-plan : Android les affiche tout seul
/// (bloc « notification » du message). Ce handler doit rester une fonction
/// de premier niveau.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

class PushService {
  PushService._();
  static final PushService instance = PushService._();

  /// +1 à chaque notification reçue app ouverte → les écrans (messages, badge) se rafraîchissent.
  final ValueNotifier<int> ticks = ValueNotifier<int>(0);

  /// ⭐ Déc. 2026 : dans l'espace FOURNISSEUR, une notification reçue app ouverte
  /// s'affiche en bandeau dans l'app (comme les toasts du site) au lieu d'une
  /// notification système. La coque fournisseur écoute cette valeur.
  final ValueNotifier<InAppNotice?> inApp = ValueNotifier<InAppNotice?>(null);

  /// Ouvre le lien d'une notification (bandeau dans l'app).
  void openLink(String? link, {String? account}) => _openFor(account, link);

  /// MULTI_PUSH_V1 (branché par main.dart) : compte ouvert, et ouverture d'un autre compte de ce téléphone.
  String? Function() currentAccount = () => null;
  Future<bool> Function(String account) switchAccount = (_) async => false;

  bool isOther(String? account) => account != null && account.isNotEmpty && account != currentAccount();

  /// Notification d'une autre boutique → son compte s'ouvre d'abord, puis la page.
  Future<void> _openFor(String? account, String? link) async {
    if (_onSplash()) {
      _pendingAccount = account;
      _open(link);
      return;
    }
    if (isOther(account)) {
      if (!await switchAccount(account!)) return;
      await Future.delayed(const Duration(milliseconds: 350));
    }
    _open(link);
  }

  bool _inSupplierSpace() {
    try {
      final cur = _router?.routerDelegate.currentConfiguration.uri.path ?? '';
      // Seulement les pages qui ont le bandeau (SupplierShell). Ailleurs (détail d'une commande,
      // formulaire produit…) on garde la notification système, sinon l'alerte serait perdue.
      const tabs = {
        '/supplier', '/supplier/orders', '/supplier/products', '/supplier/messages', '/supplier/stats', '/supplier/settings',
        '/supplier/reviews', '/supplier/access', '/supplier/ads', '/supplier/plan', '/supplier/badge', '/supplier/verification',
      };
      return tabs.contains(cur);
    } catch (_) {
      return false;
    }
  }

  final FirebaseMessaging _fm = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();

  GoRouter? _router;
  Dio? _dio;
  String? _token;
  bool _initialized = false;

  static const _channel = AndroidNotificationChannel(
    'groshop_default',
    'Notifications GROSHOP',
    description: 'Commandes, messages et promotions',
    importance: Importance.high,
  );

  /// À appeler UNE fois au démarrage, après Firebase.initializeApp().
  Future<void> init({required GoRouter router}) async {
    if (_initialized) return;
    _initialized = true;
    _router = router;

    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

    // Notifications locales (affichage quand l'app est au premier plan)
    // flutter_local_notifications ≥ 20 : paramètres NOMMÉS (settings:, id:, …)
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (r) => _openPayload(r.payload),
    );
    await _local
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    // iOS : afficher aussi la bannière quand l'app est ouverte
    await _fm.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);

    // App ouverte → on affiche nous-mêmes
    FirebaseMessaging.onMessage.listen(_showForeground);

    // Tap sur une notification, app en arrière-plan
    FirebaseMessaging.onMessageOpenedApp.listen(_openMessage);

    // Tap sur une notification, app complètement fermée
    final initial = await _fm.getInitialMessage();
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openMessage(initial));
    }

    // Le token peut changer (réinstallation, nettoyage…) → on le renvoie
    _fm.onTokenRefresh.listen((t) {
      _token = t;
      _send(t);
      _sendOthers(t);
    });
  }

  /// À appeler juste APRÈS la connexion (ou au démarrage si déjà connecté).
  /// Demande la permission (Android 13+ / iOS) puis enregistre le token.
  /// [others] : casier → identifiant des autres comptes connectés ici ; ils sonnent aussi.
  Future<void> register(Dio dio, {Map<String, String> others = const {}}) async {
    _dio = dio;
    _others = others;
    final settings = await _fm.requestPermission(alert: true, badge: true, sound: true);
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      debugPrint('🔕 Notifications refusées par l’utilisateur');
      return;
    }
    final t = await _deviceToken();
    if (t == null) return; // onTokenRefresh l'enverra dès qu'il existe
    _token = t;
    debugPrint('🔔 Token FCM : $t'); // pratique pour un test depuis la console Firebase
    await _send(t);
    await _sendOthers(t);
  }

  Map<String, String> _others = const {};

  Future<void> _sendOthers(String token) async {
    final d = _dio, now = _others;
    if (d == null) return;
    for (final slot in now.keys) {
      if (!identical(now, _others)) return; // la liste vient de changer : le nouvel envoi s'en occupe
      try {
        await d.post('/notifications/register/',
            data: {'token': token, 'platform': Platform.isIOS ? 'ios' : 'android', 'also': true}, options: Options(extra: {'slot': slot}));
      } catch (_) {}
    }
  }

  /// À appeler AVANT la déconnexion : l'appareil ne reçoit plus les
  /// notifications de ce compte.
  Future<void> unregister() async {
    final d = _dio, t = _token;
    if (d == null || t == null) return;
    try {
      await d.post('/notifications/unregister/', data: {'token': t});
    } catch (_) {}
  }

  Future<void> _send(String token) async {
    final d = _dio;
    if (d == null) return; // pas encore connecté : register() l'enverra
    try {
      final r = await d.post('/notifications/register/', data: {
        'token': token,
        'platform': Platform.isIOS ? 'ios' : 'android',
        'multi': true,
        'accounts': _others.values.toList(),
      });
      debugPrint('🔔 Enregistrement token → HTTP ${r.statusCode}');
    } catch (e) {
      debugPrint('🔔 Enregistrement token échoué : $e');
    }
  }

  /// iPhone : Apple donne son jeton quelques secondes après l'ouverture, et Firebase refuse de répondre avant.
  Future<String?> _deviceToken() async {
    try {
      if (Platform.isIOS) {
        for (var i = 0; await _fm.getAPNSToken() == null; i++) {
          if (i == 20) {
            debugPrint('🔕 Pas de jeton Apple : réseau, ou autorisation « Push Notifications » absente du profil');
            return null;
          }
          await Future.delayed(const Duration(seconds: 1));
        }
      }
      return await _fm.getToken();
    } catch (e) {
      debugPrint('🔕 Jeton indisponible : $e');
      return null;
    }
  }

  /// Télécharge l'image de la notification (Android : grande image « BigPicture »).
  Future<String?> _downloadImage(String? url) async {
    if (url == null || !url.startsWith('http')) return null;
    try {
      final r = await Dio().get<List<int>>(url,
          options: Options(responseType: ResponseType.bytes, receiveTimeout: const Duration(seconds: 8)));
      final bytes = r.data;
      if (bytes == null || bytes.isEmpty) return null;
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/push_${url.hashCode}.jpg');
      await f.writeAsBytes(Uint8List.fromList(bytes));
      return f.path;
    } catch (_) {
      return null;
    }
  }

  void _showForeground(RemoteMessage m) async {
    ticks.value++;
    final n = m.notification;
    if (n == null) return;
    final account = m.data['account']?.toString();
    if (!isOther(account) && _isViewingLink(m.data['link'])) return; // déjà dans cette conversation : pas de bannière en double
    if (_inSupplierSpace()) {
      inApp.value = InAppNotice(
        title: n.title ?? '',
        body: n.body ?? '',
        link: m.data['link']?.toString(),
        account: account,
        kind: InAppNotice.classify('${m.data['type'] ?? ''} ${m.data['kind'] ?? ''} ${m.data['event'] ?? ''} ${n.title ?? ''}'),
      );
      return;
    }
    if (Platform.isIOS) return; // iOS l'affiche déjà (presentation options)
    final imgPath = await _downloadImage(n.android?.imageUrl);
    // payload = « link|push_id », puis le compte concerné à la ligne (le push_id sert à compter les ouvertures)
    final payload = '${m.data['link'] ?? ''}|${m.data['push_id'] ?? ''}\n${account ?? ''}';
    _local.show(
      id: m.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: n.title,
      body: n.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          color: const Color(0xFFFF7A2B),
          largeIcon: imgPath == null ? null : FilePathAndroidBitmap(imgPath),
          styleInformation: imgPath == null
              ? BigTextStyleInformation(n.body ?? '')
              : BigPictureStyleInformation(
                  FilePathAndroidBitmap(imgPath),
                  contentTitle: n.title,
                  summaryText: n.body,
                  hideExpandedLargeIcon: true,
                ),
        ),
      ),
      payload: payload,
    );
  }

  /// Vrai si l'écran affiché est déjà la conversation visée par la notification.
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

  /// Tap sur un message FCM (arrière-plan / app fermée).
  void _openMessage(RemoteMessage m) {
    _trackOpened(m.data['push_id']);
    _openFor(m.data['account']?.toString(), m.data['link']);
  }

  /// Tap sur une notification locale (app ouverte) : payload « link|push_id ».
  void _openPayload(String? raw) {
    if (raw == null || raw.isEmpty) return;
    final parts = raw.split('\n'), payload = parts.first;
    final i = payload.lastIndexOf('|');
    final link = i < 0 ? payload : payload.substring(0, i);
    final pushId = i < 0 ? null : payload.substring(i + 1);
    _trackOpened(pushId);
    _openFor(parts.length > 1 ? parts[1] : null, link);
  }

  /// Dit au serveur que la notification a été ouverte (statistiques + relances).
  Future<void> _trackOpened(String? pushId) async {
    final d = _dio;
    if (d == null || pushId == null || pushId.isEmpty) return;
    try {
      await d.post('/notifications/opened/', data: {'push_id': pushId});
    } catch (_) {}
  }

  /// Adresses du SITE → écrans de l'app (les notifications envoyées depuis l'admin utilisent les liens web).
  String _webToApp(String p) {
    final q = p.indexOf('?');
    final path = q < 0 ? p : p.substring(0, q);
    final query = q < 0 ? '' : p.substring(q);
    String? to;
    if (path == '/dashboard/commandes') {
      to = '/commandes';
    } else if (path.startsWith('/dashboard/commandes/') && path.endsWith('/confirmation')) {
      to = path.replaceFirst('/dashboard/commandes/', '/commande/');
    } else if (path == '/dashboard/favoris') {
      to = '/favoris';
    } else if (path == '/dashboard/historique') {
      to = '/historique';
    } else if (path.startsWith('/dashboard/messages/')) {
      to = path.replaceFirst('/dashboard', '');
    } else if (path == '/dashboard/parametres') {
      to = '/parametres';
    } else if (path == '/dashboard/addresses') {
      to = '/adresses';
    } else if (path.startsWith('/dashboard/')) {
      return appRouteFor(p) ?? '/dashboard';
    } else if (path == '/supplier/orders' && query.length > 1) {
      // Notification « Nouvelle commande » : /supplier/orders?order=<id> → détail de la commande
      try {
        final id = Uri.splitQueryString(query.substring(1))['order'];
        if (id != null && id.isNotEmpty) return '/supplier/orders/$id';
      } catch (_) {}
    }
    return '${to ?? path}$query';
  }

  /// `link` peut être un chemin (« /produit/123 ») ou une URL complète
  /// (« https://groshop.tn/produit/123 ») : on garde le chemin, qui correspond
  /// aux routes de l'app.
  void _open(String? link) {
    if (link == null || link.trim().isEmpty) return;
    var path = link.trim();
    final uri = Uri.tryParse(path);
    if (uri != null && uri.hasScheme) {
      // Boutique (nom.groshop.tn) : l'adresse complète est nécessaire
      if (uri.host.endsWith('.groshop.tn') && uri.host != 'www.groshop.tn') {
        final shop = appRouteFor(path);
        if (shop != null) {
          if (_onSplash()) {
            _pending = shop;
          } else {
            _pushPath(shop, link);
          }
          return;
        }
      }
      path = uri.path.isEmpty ? '/' : uri.path;
      if (uri.hasQuery) path = '$path?${uri.query}';
    }
    path = _webToApp(path);

    // App lancée par la notification : le splash va faire context.go('/') et
    // écraserait la page. On garde le lien et on l'ouvre quand le splash a fini.
    if (_onSplash()) {
      _pending = path;
      return;
    }
    _pushPath(path, link);
  }

  String? _pending, _pendingAccount;

  bool _onSplash() {
    try {
      final cur = _router?.routerDelegate.currentConfiguration.uri.path;
      return cur == null || cur == '/splash';
    } catch (_) {
      return false;
    }
  }

  void _pushPath(String path, [String? original]) {
    try {
      _router?.push(path);
    } catch (e) {
      debugPrint('🔔 Lien de notification inconnu : ${original ?? path} ($e)');
      _router?.go('/');
    }
  }

  /// Appelé par le splash juste après son context.go : ouvre la page visée par
  /// la notification (produit, commande…) au lieu de rester sur l'accueil.
  void openPendingLink() {
    final path = _pending, account = _pendingAccount;
    _pending = _pendingAccount = null;
    if (path == null && !isOther(account)) return;
    Future.delayed(const Duration(milliseconds: 350), () async {
      if (isOther(account)) {
        if (!await switchAccount(account!)) return;
        await Future.delayed(const Duration(milliseconds: 350));
      }
      if (path != null) _pushPath(path);
    });
  }
}

/// Bandeau de notification affiché dans l'app (espace fournisseur).
class InAppNotice {
  final String title;
  final String body;
  final String? link;

  /// Compte concerné (une autre boutique de ce téléphone, peut-être).
  final String? account;
  /// ok (validation) · cmd (commande) · msg (message) · ko (refus) · info
  final String kind;
  final DateTime at;
  InAppNotice({required this.title, required this.body, this.link, this.account, this.kind = 'info', DateTime? at})
      : at = at ?? DateTime.now();

  /// Même classement que le site (SupplierNotifyContext.classify).
  static String classify(String text) {
    final t = text.toLowerCase();
    if (RegExp(r'reject|refus|declin|denied|non conforme').hasMatch(t)) return 'ko';
    if (RegExp(r'approv|valid|verified|accept|v[ée]rifi').hasMatch(t)) return 'ok';
    if (RegExp(r'order|commande').hasMatch(t)) return 'cmd';
    if (RegExp(r'message|chat|conversation').hasMatch(t)) return 'msg';
    return 'info';
  }
}
