import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config.dart';
import '../data/api/api_client.dart';
import '../data/api/auth_api.dart';
import '../data/storage/shared_preferences_provider.dart';
import '../data/models/user.dart';
import '../data/models/supplier.dart';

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
    if (v is AsyncData<AuthState>) _remember(v.value);
  }

  AuthState _remember(AuthState s) {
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
    if (!hasSession) return const AuthState();
    try {
      final api = ref.read(authApiProvider);
      final user = await api.me();
      final sup = user.isSupplier ? await api.supplierMe() : null;
      return _remember(AuthState(user: user, supplier: sup));
    } on AuthException catch (e) {
      // Session refusée par le serveur → déconnecté.
      if (e.statusCode == 401 || e.statusCode == 403) {
        await store.clear();
        return _remember(const AuthState());
      }
      return _lastKnown() ?? const AuthState();
    } catch (_) {
      // Pas de réseau ou serveur occupé : on garde le compte connecté.
      return _lastKnown() ?? const AuthState();
    }
  }

  Future<void> signInWithGoogle(String idToken) async {
  state = const AsyncLoading();
  state = await AsyncValue.guard(() async {
    final api = ref.read(authApiProvider);
    final user = await api.googleNativeSignIn(idToken);
    final sup = user.isSupplier ? await api.supplierMe() : null;
    return AuthState(user: user, supplier: sup);
  });
}
  Future<void> login(String email, String password) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final api = ref.read(authApiProvider);
      final user = await api.login(email, password);
      final sup = user.isSupplier ? await api.supplierMe() : null;
      return AuthState(user: user, supplier: sup);
    });
  }

  /// Connexion sociale (Google/Facebook/LinkedIn) via le flow deep link mobile.
  Future<void> exchangeSocialCode(String code) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final api = ref.read(authApiProvider);
      final user = await api.exchangeSocialCode(code);
      final sup = user.isSupplier ? await api.supplierMe() : null;
      return AuthState(user: user, supplier: sup);
    });
  }

  /// Après un login réussi : on pose l'utilisateur tout de suite (pas de 2e appel réseau,
  /// pas d'écran de chargement) ; le router redirige aussitôt.
  Future<void> applyUser(User user) async {
    Supplier? sup;
    if (user.isSupplier) {
      try { sup = await ref.read(authApiProvider).supplierMe(); } catch (_) {}
    }
    state = AsyncData(_remember(AuthState(user: user, supplier: sup)));
  }

  /// Relit le compte (nom, téléphone…) sans écran de chargement ni risque de déconnexion.
  Future<void> refreshMe() async {
    try {
      final me = await ref.read(authApiProvider).me();
      final sup = me.isSupplier ? await ref.read(authApiProvider).supplierMe() : null;
      state = AsyncData(_remember(AuthState(user: me, supplier: sup)));
    } catch (_) {}
  }

  Future<void> logout() async {
    await ref.read(authApiProvider).logout();
    state = const AsyncData(AuthState());
  }

  /// Après la suppression du compte : le serveur a déjà révoqué les sessions,
  /// on efface juste les cookies locaux et l'état (pas d'appel /logout).
  Future<void> clearSession() async {
    await ref.read(cookieStoreProvider).clear();
    state = const AsyncData(AuthState());
  }
}

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);