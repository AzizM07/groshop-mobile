import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config.dart';
import '../core/supplier_mode.dart';
import '../data/api/api_client.dart';
import '../data/api/auth_api.dart';
import '../data/storage/shared_preferences_provider.dart';
import '../data/models/user.dart';
import '../data/models/supplier.dart';
import 'account_data.dart';
import 'accounts_provider.dart';

class AuthState {
  final User? user;
  final Supplier? supplier;
  const AuthState({this.user, this.supplier});
  bool get isAuthenticated => user != null;
  bool get isSupplier => user?.role == 'supplier';
}

class AuthNotifier extends AsyncNotifier<AuthState> {
  /// Dernier compte connu : l'app s'ouvre connectée même sans réseau.
  static const _cacheKey = 'auth_last_state';

  @override
  set state(AsyncValue<AuthState> v) {
    super.state = v;
    _seen = v.valueOrNull?.user?.id ?? _seen;
    if (v is AsyncData<AuthState>) _remember(v.value);
  }

  AuthState _remember(AuthState s) {
    _seen = s.user?.id ?? _seen;
    try {
      final p = ref.read(sharedPreferencesProvider);
      if (s.user == null) {
        p.remove(_cacheKey);
      } else {
        p.setString(_cacheKey, jsonEncode({'user': s.user!.toJson(), 'supplier': s.supplier?.toJson()}));
      }
    } catch (_) {}
    return s;
  }

  AuthState? _lastKnown() {
    try {
      final raw = ref.read(sharedPreferencesProvider).getString(_cacheKey);
      if (raw == null) return null;
      final m = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return AuthState(
        user: User.fromJson((m['user'] as Map).cast<String, dynamic>()),
        supplier: m['supplier'] is Map ? Supplier.fromJson((m['supplier'] as Map).cast<String, dynamic>()) : null,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AuthState> build() async {
    final store = ref.read(cookieStoreProvider);
    final hasSession = await store.hasSession(Uri.parse(AppConfig.apiBaseUrl));
    final slot = store.slot;
    if (!hasSession) return const AuthState();
    try {
      final api = ref.read(authApiProvider);
      final user = await api.me(slot: slot);
      final sup = user.isSupplier ? await api.supplierMe(slot: slot) : null;
      return _remember(AuthState(user: user, supplier: sup));
    } on AuthException catch (e) {
      // Session refusée par le serveur → déconnecté.
      if (e.statusCode == 401 || e.statusCode == 403) {
        await store.clear(slot: slot);
        return _remember(const AuthState());
      }
      return _lastKnown() ?? const AuthState();
    } catch (_) {
      // Pas de réseau ou serveur occupé : on garde le compte connecté.
      return _lastKnown() ?? const AuthState();
    }
  }

  Future<bool> signInWithGoogle(String idToken) => signIn((api) => api.googleNativeSignIn(idToken));

  /// Connexion sociale (Facebook…) : échange du code reçu par lien.
  Future<bool> exchangeSocialCode(String code) => signIn((api) => api.exchangeSocialCode(code));

  /// « Choisissez votre boutique » (branché par main.dart). Renvoie l'identifiant choisi.
  static Future<String?> Function(List<ShopChoice> shops)? chooseShop;

  /// Connexion ou inscription ; une erreur (mauvais mot de passe…) remonte à l'écran.
  /// Si un compte était en cours d'ajout, c'est lui qui s'ouvre ; l'ancien reste connecté à côté.
  /// false = la personne a quitté la page entre-temps : rien ne change.
  Future<bool> signIn(Future<User> Function(AuthApi api) call) async {
    final store = ref.read(cookieStoreProvider), api = ref.read(authApiProvider), slot = store.loginSlot;
    final accounts = ref.container.read(accountsProvider.notifier);
    bool left() {
      if (store.loginSlot == slot) return false;
      if (store.slot != slot) store.drop(slot);
      return true;
    }

    api.takeOffer();
    var user = await call(api);
    if (left()) return false;
    var at = slot;
    final offer = api.takeOffer(); // MULTI_SHOPS_V1 : plusieurs boutiques pour cet e-mail
    if (offer != null) {
      final id = await chooseShop?.call(offer.shops);
      if (left()) return false;
      if (id != null && id != user.id) {
        at = store.newSlot();
        try {
          user = await api.openTicket(offer.ticket, id, at);
        } catch (_) {
          await store.drop(at);
          await store.clear(slot: slot);
          rethrow;
        }
        if (left()) {
          store.drop(at);
          return false;
        }
      }
    }
    Supplier? sup;
    if (user.isSupplier) {
      try { sup = await api.supplierMe(slot: at); } catch (_) {}
      if (left()) {
        if (at != slot) store.drop(at);
        return false;
      }
    }
    await _enter(at, AuthState(user: user, supplier: sup));
    if (offer != null) accounts.addShops(offer, slot, user.id).ignore();
    return true;
  }

  /// Ouvre un autre compte déjà connecté sur ce téléphone. Rien ne change tant que le serveur n'a pas dit oui :
  /// une session expirée ou une coupure laisse le compte actuel ouvert. L'erreur remonte à l'écran.
  Future<void> switchTo(String slot, String userId) async {
    final api = ref.read(authApiProvider);
    final user = await api.me(slot: slot);
    if (user.id != userId) throw AuthException('Session expirée', const {}, 401);
    Supplier? sup;
    if (user.isSupplier) {
      try {
        sup = await api.supplierMe(slot: slot);
      } on AuthException catch (e) {
        // Pas encore de boutique → page « dossier » ; serveur occupé → on ne change pas.
        if (e.statusCode != 404 && e.statusCode != 403) throw AuthException(e.message, const {}, 503);
      }
    }
    await _enter(slot, AuthState(user: user, supplier: sup));
  }

  /// Dernier compte dont les données ont pu être chargées depuis l'ouverture de l'app.
  String? _seen;

  Future<void> _enter(String slot, AuthState s) async {
    final store = ref.read(cookieStoreProvider), before = state.valueOrNull?.user?.id ?? _seen;
    store.adding = null;
    final other = before != null && before != s.user?.id;
    try {
      if (other) await closeAccountPages();
      if (store.slot != slot && state.valueOrNull?.user == null) {
        await store.copyGuest(Uri.parse(AppConfig.apiBaseUrl), store.slot, slot);
      }
      // Casier et compte changent ensemble, sans attente entre les deux.
      final saved = store.open(slot);
      supplierBrowsing.value = false;
      state = AsyncData(s);
      await saved;
    } finally {
      if (other) accountChanging.value = false;
    }
  }

  /// Relit le compte (nom, téléphone…) sans écran de chargement ni risque de déconnexion.
  Future<void> refreshMe() async {
    try {
      final slot = ref.read(cookieStoreProvider).slot;
      final me = await ref.read(authApiProvider).me(slot: slot);
      final sup = me.isSupplier ? await ref.read(authApiProvider).supplierMe(slot: slot) : null;
      if (ref.read(cookieStoreProvider).slot != slot || !(state.valueOrNull?.isAuthenticated ?? false)) return; // compte changé entre-temps
      state = AsyncData(_remember(AuthState(user: me, supplier: sup)));
    } catch (_) {}
  }

  /// SUPPLIER_ACCESS_V1 : l'admin a bloqué, rouvert ou changé le montant à payer → l'espace suit tout seul.
  /// L'état ne change que s'il y a vraiment du nouveau.
  Future<void> syncSupplier() async {
    final now = state.valueOrNull, old = now?.supplier;
    if (now == null || old == null) return;
    try {
      final slot = ref.read(cookieStoreProvider).slot;
      final s = await ref.read(authApiProvider).supplierMe(slot: slot);
      final cur = state.valueOrNull;
      if (ref.read(cookieStoreProvider).slot != slot || cur?.user?.id != now.user?.id || s.id != old.id) return;
      if (s.access != cur!.supplier?.access || s.hasActiveSubscription != cur.supplier?.hasActiveSubscription) {
        state = AsyncData(_remember(AuthState(user: cur.user, supplier: s)));
      }
    } catch (_) {}
  }

  Future<void> logout() async {
    await ref.read(authApiProvider).logout();
    ref.container.read(accountsProvider.notifier).forgetCurrent();
    state = const AsyncData(AuthState());
  }

  /// Après la suppression du compte : le serveur a déjà révoqué les sessions,
  /// on efface juste les cookies locaux et l'état (pas d'appel /logout).
  Future<void> clearSession() async {
    ref.container.read(accountsProvider.notifier).forgetCurrent();
    await ref.read(cookieStoreProvider).clear();
    state = const AsyncData(AuthState());
  }
}

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);