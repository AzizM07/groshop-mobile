import 'dart:convert';
import 'package:dio/dio.dart' show DioException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/api/api_client.dart';
import '../data/api/auth_api.dart';
import '../data/storage/shared_preferences_provider.dart';
import 'auth_provider.dart';

/// Un compte connecté sur ce téléphone. Aucun mot de passe ici : seulement de quoi l'afficher.
class SavedAccount {
  final String slot, userId, email, name, role;
  final String? photo;

  /// Session refusée par le serveur : il faut retaper le mot de passe.
  final bool expired;

  /// Dernier renouvellement de la session (une session non utilisée se ferme au bout de 7 jours).
  final int renewed;

  const SavedAccount({
    required this.slot, required this.userId, required this.email, required this.name, required this.role,
    this.photo, this.expired = false, this.renewed = 0,
  });

  bool get isSupplier => role == 'supplier';

  SavedAccount copyWith({bool? expired, int? renewed}) => SavedAccount(
      slot: slot, userId: userId, email: email, name: name, role: role, photo: photo,
      expired: expired ?? this.expired, renewed: renewed ?? this.renewed);

  Map<String, dynamic> toJson() => {
        'slot': slot, 'id': userId, 'email': email, 'name': name, 'role': role, 'photo': photo, 'expired': expired, 'renewed': renewed,
      };

  factory SavedAccount.fromJson(Map j) => SavedAccount(
      slot: '${j['slot'] ?? ''}', userId: '${j['id']}', email: '${j['email'] ?? ''}', name: '${j['name'] ?? ''}',
      role: '${j['role'] ?? 'buyer'}', photo: j['photo']?.toString(), expired: j['expired'] == true,
      renewed: (j['renewed'] as num?)?.toInt() ?? 0);
}

/// Plusieurs boutiques, une seule boîte mail : « nom+boutique@gmail.com » s'affiche « nom@gmail.com ».
String shownEmail(String email) =>
    email.replaceFirst(RegExp(r'\+[^@]*(?=@(gmail|googlemail|outlook|hotmail|live|icloud|me|proton|protonmail|fastmail)\.)'), '');

enum SwitchResult { done, expired, offline }

/// Les comptes connectés sur ce téléphone, dans l'ordre d'ajout.
class AccountsNotifier extends Notifier<List<SavedAccount>> {
  static const _key = 'accounts_v1';

  @override
  List<SavedAccount> build() {
    // Chaque connexion, et chaque relecture du compte ouvert, met la liste à jour.
    ref.listen(authProvider, (_, next) => _sync(next.valueOrNull));
    Future.microtask(() => _sync(ref.read(authProvider).valueOrNull));
    try {
      final raw = ref.read(sharedPreferencesProvider).getString(_key);
      return [for (final m in (jsonDecode(raw ?? '[]') as List).whereType<Map>()) SavedAccount.fromJson(m)];
    } catch (_) {
      return const [];
    }
  }

  void _save(List<SavedAccount> l) {
    state = l;
    ref.read(sharedPreferencesProvider).setString(_key, jsonEncode([for (final a in l) a.toJson()]));
  }

  void _sync(AuthState? s) {
    if (s == null) return;
    final store = ref.read(cookieStoreProvider), u = s.user;
    if (u == null) {
      // Fermé par le serveur (mot de passe changé, 7 jours sans ouvrir) : le compte reste dans la liste.
      if (ref.read(authProvider).isLoading) return;
      if (state.any((a) => a.slot == store.slot && !a.expired)) {
        _save([for (final a in state) a.slot == store.slot ? a.copyWith(expired: true) : a]);
      }
      return;
    }
    final shop = s.supplier?.companyName ?? '', old = state.where((a) => a.userId == u.id).firstOrNull;
    final now = SavedAccount(
      slot: store.slot,
      userId: u.id,
      email: u.email,
      name: u.isSupplier ? (shop.isNotEmpty ? shop : old?.name ?? u.fullName) : (u.fullName.isNotEmpty ? u.fullName : u.email),
      role: u.role,
      photo: u.isSupplier ? s.supplier?.logoUrl ?? old?.photo : u.avatarUrl,
      renewed: DateTime.now().millisecondsSinceEpoch,
    );
    // Reconnecté dans un nouveau casier : l'ancien ne sert plus.
    for (final a in state) {
      if (a.userId == u.id && a.slot != store.slot) store.drop(a.slot);
    }
    final rest = [for (final a in state) if (a.slot != store.slot || a.userId == u.id) a];
    _save(old == null ? [...rest, now] : [for (final a in rest) a.userId == u.id ? now : a]);
  }

  /// MULTI_SHOPS_V1 : les autres boutiques du même e-mail restent connectées sur ce téléphone.
  /// [firstSlot] = casier de la connexion, [opened] = la boutique choisie.
  Future<void> addShops(ShopOffer offer, String firstSlot, String opened) async {
    final store = ref.read(cookieStoreProvider), api = ref.read(authApiProvider);
    for (final s in offer.shops) {
      if (s.id == opened) continue;
      SavedAccount? find() => state.where((a) => a.userId == s.id).firstOrNull;
      final known = find();
      var slot = firstSlot;
      if (s.id != offer.first) {
        if (known != null && !known.expired) continue;
        slot = store.newSlot();
        try {
          await api.openTicket(offer.ticket, s.id, slot);
        } catch (_) {
          await store.drop(slot);
          continue;
        }
      }
      final old = find();
      if (old != null && old.slot != slot && old.slot != store.slot) store.drop(old.slot);
      final now = SavedAccount(
          slot: slot, userId: s.id, email: s.email, name: s.name, role: s.role, photo: s.photo, renewed: DateTime.now().millisecondsSinceEpoch);
      final rest = [for (final a in state) if (a.slot != slot || a.userId == s.id) a];
      _save(old == null ? [...rest, now] : [for (final a in rest) a.userId == s.id ? now : a]);
    }
  }

  /// Le compte ouvert se déconnecte : il quitte la liste.
  void forgetCurrent() {
    final slot = ref.read(cookieStoreProvider).slot;
    _save([for (final a in state) if (a.slot != slot) a]);
  }

  /// Déconnecte et retire un autre compte de ce téléphone.
  Future<void> remove(SavedAccount a) async {
    _save([for (final x in state) if (x.userId != a.userId) x]);
    await ref.read(authApiProvider).logout(slot: a.slot);
    await ref.read(cookieStoreProvider).drop(a.slot);
  }

  Future<SwitchResult> open(SavedAccount a) async {
    if (a.expired) return SwitchResult.expired;
    try {
      await ref.read(authProvider.notifier).switchTo(a.slot, a.userId);
      return SwitchResult.done;
    } on AuthException catch (e) {
      if (e.statusCode != 401 && e.statusCode != 403) return SwitchResult.offline;
      _save([for (final x in state) x.userId == a.userId ? x.copyWith(expired: true) : x]);
      return SwitchResult.expired;
    } on DioException {
      return SwitchResult.offline;
    } catch (_) {
      return SwitchResult.offline;
    }
  }

  bool _busy = false;

  /// Garde les autres comptes connectés : au plus une fois par jour, on renouvelle leur session.
  Future<void> keepAlive() async {
    if (_busy) return;
    _busy = true;
    try {
      final store = ref.read(cookieStoreProvider), now = DateTime.now().millisecondsSinceEpoch;
      for (final a in [...state]) {
        if (a.slot == store.slot || a.expired || now - a.renewed < const Duration(days: 1).inMilliseconds) continue;
        final ok = await store.refresh(a.slot);
        if (ok == null) return; // pas de réseau : la prochaine fois
        _save([
          for (final x in state) x.userId == a.userId && x.slot == a.slot ? x.copyWith(expired: !ok, renewed: ok ? now : null) : x,
        ]);
      }
    } finally {
      _busy = false;
    }
  }
}

final accountsProvider = NotifierProvider<AccountsNotifier, List<SavedAccount>>(AccountsNotifier.new);
