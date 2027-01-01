import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/api/messaging_api.dart';
import '../data/models/messaging_models.dart';
import 'account_data.dart';
import 'auth_provider.dart';

// ══════════════ LISTE des discussions ══════════════

/// Discussion → date du dernier message déjà vu ici. Le serveur peut répondre avec un
/// compteur calculé juste avant l'ouverture : ce que j'ai lu reste lu, sans attendre.
final _readUpTo = <String, DateTime>{};
String? _readBy;

class ConversationsNotifier extends AutoDisposeAsyncNotifier<List<Conversation>> {
  Future<void>? _busy;

  @override
  Future<List<Conversation>> build() async {
    keepForAccount(ref);
    final me = ref.watch(authProvider.select((a) => a.valueOrNull?.user?.id)); // autre compte → autre liste
    if (me != _readBy) {
      _readUpTo.clear();
      _readBy = me;
    }
    return _load();
  }

  Future<List<Conversation>> _load() async => _applyRead(await ref.read(messagingApiProvider).conversations());

  List<Conversation> _applyRead(List<Conversation> l) => [
        for (final c in l)
          c.unreadCount > 0 &&
                  c.lastMsgAt != null &&
                  _readUpTo[c.id] != null &&
                  !_readUpTo[c.id]!.isBefore(c.lastMsgAt!)
              ? c.read()
              : c,
      ];

  /// Mise à jour silencieuse : jamais deux requêtes en même temps, et une coupure
  /// de réseau laisse la liste affichée telle quelle.
  Future<void> refresh() => _busy ??= () async {
        try {
          final l = await _load();
          state = AsyncData(l);
        } catch (_) {
        } finally {
          _busy = null;
        }
      }();

  /// Ouverte = lue tout de suite dans la liste et sur les pastilles.
  void markRead(String id, DateTime? upTo) {
    if (upTo != null && (_readUpTo[id] == null || _readUpTo[id]!.isBefore(upTo))) _readUpTo[id] = upTo;
    final l = state.valueOrNull;
    if (l == null || !l.any((c) => c.id == id && c.unreadCount > 0)) return;
    state = AsyncData([for (final c in l) c.id == id ? c.read() : c]);
  }
}

final conversationsProvider =
    AsyncNotifierProvider.autoDispose<ConversationsNotifier, List<Conversation>>(ConversationsNotifier.new);

// ══════════════ FIL d'une discussion ══════════════
class ConvState {
  final ConversationDetail? detail;
  final List<ChatMessage> messages;
  final DateTime? deliveredAt;
  final bool loading;
  final ChatPresence? presence;
  final bool failed; // rien à afficher et serveur injoignable
  const ConvState(
      {this.detail, this.messages = const [], this.deliveredAt, this.presence, this.loading = true, this.failed = false});

  ConvState copyWith(
          {ConversationDetail? detail, List<ChatMessage>? messages, DateTime? deliveredAt, ChatPresence? presence}) =>
      ConvState(
        presence: presence ?? this.presence,
        detail: detail ?? this.detail,
        messages: messages ?? this.messages,
        deliveredAt: deliveredAt ?? this.deliveredAt,
        loading: false,
      );
}

class ConversationNotifier extends AutoDisposeFamilyNotifier<ConvState, String> {
  /// Fils déjà ouverts : ils s'affichent tout de suite, puis se mettent à jour.
  static final _cache = <String, ConvState>{};
  static String? _owner;

  Timer? _timer;
  DateTime? _cursor;
  bool _polling = false, _dead = false;
  int _tick = 0, _temp = 0;

  /// « En train d'écrire… » : dit à l'autre tant que j'écris.
  DateTime _typingUntil = DateTime(2000);
  void typing(String text) =>
      _typingUntil = text.trim().isEmpty ? DateTime(2000) : DateTime.now().add(const Duration(seconds: 4));

  /// Réactions que je viens d'envoyer : une réponse du serveur partie avant ne les efface pas.
  final _reacted = <String, DateTime>{};

  List<ChatMessage> _keepMine(List<ChatMessage> l, DateTime started) => [
        for (final m in l)
          (_reacted[m.id]?.isAfter(started) ?? false)
              ? m.copyWith(reactions: state.messages.where((x) => x.id == m.id).firstOrNull?.reactions)
              : m,
      ];

  @override
  ConvState build(String conversationId) {
    final me = ref.watch(authProvider.select((a) => a.valueOrNull?.user?.id));
    if (_owner != me) {
      _owner = me;
      _cache.clear();
      _readUpTo.clear();
    }
    _dead = false;
    ref.onDispose(() {
      _dead = true;
      _timer?.cancel();
    });
    final hit = _cache[conversationId];
    Future.microtask(_boot);
    return hit ?? const ConvState();
  }

  MessagingApi get _api => ref.read(messagingApiProvider);

  void _set(ConvState s) {
    if (_dead) return;
    state = s;
    if (s.detail != null) _cache[arg] = s;
    if (s.messages.isNotEmpty) {
      ref.read(conversationsProvider.notifier).markRead(arg, s.messages.last.createdAt);
    }
  }

  /// Messages du serveur + mes envois pas encore confirmés.
  List<ChatMessage> _merge(List<ChatMessage> current, List<ChatMessage> server, {bool full = false}) {
    final by = {for (final m in server) m.id: m};
    final out = full
        ? [...server]
        : [for (final m in current) by.remove(m.id) ?? m, ...by.values];
    if (full) out.addAll(current.where((m) => m.local != null));
    return out;
  }

  Future<void> _boot() async {
    final started = DateTime.now();
    try {
      final d = await _api.conversation(arg);
      if (_dead) return;
      if (d == null) {
        if (state.detail == null) state = const ConvState(loading: false, failed: true);
        return;
      }
      _cursor = d.serverTime;
      _set(ConvState(
          detail: d,
          messages: _keepMine(_merge(state.messages, d.messages, full: true), started),
          deliveredAt: d.deliveredAt,
          presence: d.presence,
          loading: false));
    } catch (_) {
      if (_dead) return;
      if (state.detail == null) state = const ConvState(loading: false, failed: true);
    }
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 2800), (_) => _poll());
  }

  Future<void> retry() {
    if (state.detail == null) state = const ConvState();
    return _boot();
  }

  Future<void> _poll() async {
    if (_polling || _dead) return;
    _polling = true;
    final started = DateTime.now();
    final typingNow = started.isBefore(_typingUntil);
    try {
      if (state.detail == null || (++_tick % 6 == 0 && !typingNow)) {
        // ≈ toutes les 17 s : statut en ligne, blocage…
        final d = await _api.conversation(arg);
        if (d != null) {
          _cursor = d.serverTime ?? _cursor;
          _set(ConvState(
              detail: d,
              messages: _keepMine(_merge(state.messages, d.messages, full: true), started),
              deliveredAt: d.deliveredAt,
              presence: d.presence,
              loading: false));
        }
      } else {
        final res = await _api.poll(arg, after: _cursor, typing: typingNow);
        if (_dead) return;
        if (res.serverTime != null) _cursor = res.serverTime;
        final read = res.readIds.toSet();
        final known = {for (final m in state.messages) m.id};
        bool moved(ChatMessage m) =>
            res.reactions != null &&
            !(_reacted[m.id]?.isAfter(started) ?? false) &&
            !ChatReaction.same(m.reactions, res.reactions![m.id] ?? const []);
        final changed = state.messages.any(moved) ||
            (res.presence != null && !res.presence!.same(state.presence)) ||
            res.messages.any((m) => !known.contains(m.id)) ||
            state.messages.any((m) => !m.isRead && read.contains(m.id)) ||
            (res.deliveredAt != null && res.deliveredAt != state.deliveredAt);
        if (changed) {
          var msgs = _merge(state.messages, res.messages);
          if (read.isNotEmpty) msgs = [for (final m in msgs) read.contains(m.id) && !m.isRead ? m.copyWith(isRead: true) : m];
          msgs = [for (final m in msgs) moved(m) ? m.copyWith(reactions: res.reactions![m.id] ?? const []) : m];
          _set(state.copyWith(messages: msgs, deliveredAt: res.deliveredAt, presence: res.presence));
        }
      }
    } catch (_) {
      // réseau coupé : on garde ce qui est affiché et on réessaie
    } finally {
      _polling = false;
    }
  }

  /// Ma réaction s'affiche tout de suite ; en cas d'échec, on remet l'ancienne. false = échec.
  Future<bool> react(String messageId, String emoji) async {
    final me = ref.read(authProvider).valueOrNull?.user?.id ?? '';
    void put(List<ChatReaction> Function(List<ChatReaction> now) f) => _set(state.copyWith(messages: [
          for (final m in state.messages) m.id == messageId ? m.copyWith(reactions: f(m.reactions)) : m,
        ]));
    final before = state.messages.where((m) => m.id == messageId).firstOrNull?.reactions ?? const <ChatReaction>[];
    _reacted[messageId] = DateTime(2100);
    put((l) => [
          for (final r in l)
            if (r.userId != me) r,
          if (emoji.isNotEmpty) ChatReaction(me, emoji),
        ]);
    var ok = true;
    try {
      final now = await _api.react(arg, messageId, emoji);
      if (!_dead) put((_) => now);
    } catch (_) {
      ok = false;
      if (!_dead) put((_) => before);
    }
    _reacted[messageId] = DateTime.now();
    return ok;
  }

  /// Le message apparaît tout de suite (« Envoi… »). Renvoie null si tout va bien,
  /// sinon la raison du refus ('' = réseau).
  Future<String?> send(String content, {ChatProduct? product, bool supplier = false}) async {
    typing('');
    final tmp = ChatMessage(
      id: 'tmp-${++_temp}',
      senderId: ref.read(authProvider).valueOrNull?.user?.id ?? '',
      content: content,
      createdAt: DateTime.now(),
      product: product,
      local: SendStatus.sending,
    );
    _set(state.copyWith(messages: [...state.messages, tmp]));
    void drop() => _set(state.copyWith(messages: [for (final m in state.messages) if (m.id != tmp.id) m]));
    try {
      final sent = await _api.sendMessage(arg, content, product: product, supplier: supplier);
      final already = state.messages.any((m) => m.id == sent.id);
      _set(state.copyWith(messages: [
        for (final m in state.messages)
          if (m.id == tmp.id) ...[if (!already) sent] else m,
      ]));
      ref.read(conversationsProvider.notifier).refresh();
      return null;
    } on MessageRefused catch (e) {
      drop();
      return e.reason ?? '';
    } catch (_) {
      drop();
      return '';
    }
  }
}

final conversationProvider =
    NotifierProvider.autoDispose.family<ConversationNotifier, ConvState, String>(ConversationNotifier.new);
