import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../data/api/support_api.dart';
import '../../state/auth_provider.dart';
import '../../widgets/saved_list_kit.dart';
import 'package:groshop/core/i18n/i18n.dart';

/// Discussion avec le centre d'aide GROSHOP (app Django `support`),
/// équivalent mobile de la page web /assistance.
///
/// - Reprise : GET /support/mine/ → conversation_token de la dernière conversation.
/// - 1er message sans conversation : POST /support/start/ {message} (1 seul appel).
/// - Poll incrémental toutes les 4 s : ?after=<created_at du dernier message>.
///   Sans `peek` → les réponses agent sont marquées lues côté serveur.
class AssistanceScreen extends ConsumerStatefulWidget {
  const AssistanceScreen({super.key});
  @override
  ConsumerState<AssistanceScreen> createState() => _AssistanceScreenState();
}

const _agentBg = Color(0xFFFFE4D4);
const _userBg = Color(0xFFF0F0EC);
const _hair = Color(0xFFF1ECE7);
const _faq = <(String, IconData, Color)>[
  ('Où en est ma commande ?', Icons.inventory_2_outlined, Color(0xFFFF7F02)),
  ('Comment payer en gros ?', Icons.credit_card_outlined, Color(0xFF2D7FF9)),
  ('Comment devenir fournisseur ?', Icons.storefront_outlined, Color(0xFF12A150)),
  ('Délais et frais de livraison', Icons.local_shipping_outlined, Color(0xFF8B5CF6)),
  ('Modifier ou annuler une commande', Icons.edit_outlined, Color(0xFFEC4899)),
];
const _topics = ['Suivi de commande', 'Paiement', 'Livraison', 'Autre sujet'];

class _AssistanceScreenState extends ConsumerState<AssistanceScreen> {
  static const _pollEvery = Duration(seconds: 4);

  String? _token;
  String _status = 'open';
  List<SupportMessage> _msgs = const [];
  bool _loading = true;
  bool _sending = false;
  bool _polling = false;
  Timer? _timer;
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final api = ref.read(supportApiProvider);
    try {
      _token = await api.mine();
      if (_token != null) {
        final p = await api.poll(_token!);
        _msgs = p.messages;
        _status = p.status;
      }
    } catch (_) {/* hors-ligne : on réessaiera au poll / au 1er envoi */}
    if (!mounted) return;
    setState(() => _loading = false);
    _toBottom(animate: false);
    _timer = Timer.periodic(_pollEvery, (_) => _poll());
  }

  /// Dernier message confirmé par le serveur (repère pour `?after=`).
  String? get _lastServerIso {
    for (final m in _msgs.reversed) {
      if (!m.pending && m.createdAtRaw.isNotEmpty) return m.createdAtRaw;
    }
    return null;
  }

  /// Ajoute [incoming] en évitant les doublons (id) ; remplace le message local [replaceId].
  void _merge(List<SupportMessage> incoming, {String? replaceId}) {
    final base = replaceId == null ? _msgs : _msgs.where((m) => m.id != replaceId).toList();
    final ids = base.map((m) => m.id).toSet();
    final fresh = incoming.where((m) => !ids.contains(m.id)).toList();
    if (fresh.isEmpty && replaceId == null) return;
    // Les messages locals « en cours » restent en bas.
    final confirmed = base.where((m) => !m.pending).toList()..addAll(fresh);
    final pending = base.where((m) => m.pending).toList();
    setState(() => _msgs = [...confirmed, ...pending]);
    _toBottom();
  }

  Future<void> _poll() async {
    final token = _token;
    if (token == null || _polling || !mounted) return;
    _polling = true;
    try {
      final p = await ref.read(supportApiProvider).poll(token, after: _lastServerIso);
      if (!mounted) return;
      if (p.status != _status) setState(() => _status = p.status);
      _merge(p.messages);
    } catch (_) {/* on réessaie au prochain tick */} finally {
      _polling = false;
    }
  }

  void _toBottom({bool animate = true}) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        final max = _scroll.position.maxScrollExtent;
        animate
            ? _scroll.animateTo(max, duration: const Duration(milliseconds: 250), curve: Curves.easeOut)
            : _scroll.jumpTo(max);
      });

  Future<void> _send({String? override}) async {
    final text = (override ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    final local = SupportMessage(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      fromAgent: false,
      content: text,
      createdAtRaw: DateTime.now().toIso8601String(),
      pending: true,
    );
    setState(() {
      _sending = true;
      _msgs = [..._msgs, local];
    });
    _input.clear();
    _toBottom();

    final api = ref.read(supportApiProvider);
    try {
      if (_token == null) {
        final user = ref.read(authProvider).valueOrNull?.user;
        final r = await api.start(name: user?.fullName, email: user?.email, message: text);
        _token = r.token;
        _merge([if (r.first != null) r.first!], replaceId: local.id);
      } else {
        final m = await api.send(_token!, text);
        _merge([m], replaceId: local.id);
        if (mounted && _status == 'closed') setState(() => _status = 'open'); // le serveur rouvre le ticket
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _msgs = _msgs.where((m) => m.id != local.id).toList());
      if (override == null) _input.text = text;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Message non envoyé. Vérifiez votre connexion.')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static String _hm(DateTime? d) {
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    if (!_loading && _msgs.isEmpty) return _welcome();
    final guide = !_loading &&
        _msgs.isNotEmpty &&
        !_msgs.any((m) => m.fromAgent) &&
        !_msgs.any((m) => m.pending);
    return Scaffold(
      backgroundColor: const Color(0xFFFFF8F3),
      body: SafeArea(
        child: Column(children: [
          _header(),
          if (_status == 'closed')
            Container(
              width: double.infinity,
              color: const Color(0xFFFFF7ED),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                'Cette conversation a été clôturée. Écrivez un message pour la rouvrir.',
                style: AppTheme.body(size: 12.5, color: const Color(0xFF9A3412)),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2, color: SavedColors.orange))
                : ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                    children: [
                      for (final m in _msgs) _bubble(m),
                      if (guide) _guideCard(),
                    ],
                  ),
          ),
          _composer(),
        ]),
      ),
    );
  }

  // ── Accueil : halo, titre, saisie, questions fréquentes ──
  Widget _welcome() => Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFE6D6), Color(0xFFFFF3EA), Colors.white],
              stops: [0.0, 0.3, 0.58],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: Column(children: [
                Align(alignment: AlignmentDirectional.centerStart, child: _roundBack()),
                const SizedBox(height: 14),
                Container(
                  width: 120, height: 120,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFFFB98A), width: 1.5),
                    boxShadow: const [
                      BoxShadow(color: Color(0x0FFF7F02), spreadRadius: 12),
                      BoxShadow(color: Color(0x09FF7F02), spreadRadius: 26),
                      BoxShadow(color: Color(0x47FF7F02), blurRadius: 50, offset: Offset(0, 18)),
                    ],
                  ),
                  child: const Icon(Icons.headset_mic_outlined, size: 56, color: SavedColors.orange),
                ),
                const SizedBox(height: 38),
                Text('Bonjour !\nComment peut-on vous aider ?',
                    textAlign: TextAlign.center,
                    style: AppTheme.body(size: 26, weight: FontWeight.w600, color: SavedColors.ink)
                        .copyWith(height: 1.25, letterSpacing: -0.6)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: const [BoxShadow(color: Color(0x1AFF7F02), blurRadius: 8, offset: Offset(0, 1))],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 9, height: 9,
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E),
                        shape: BoxShape.circle,
                        boxShadow: const [BoxShadow(color: Color(0x4022C55E), spreadRadius: 3)],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text('Équipe disponible · réponse en quelques minutes',
                          style: AppTheme.body(size: 12.5, weight: FontWeight.w500, color: SavedColors.ink)),
                    ),
                  ]),
                ),
                const SizedBox(height: 26),
                _composer(big: true),
                const SizedBox(height: 26),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4, bottom: 10),
                    child: Text('QUESTIONS FRÉQUENTES',
                        style: AppTheme.body(size: 12, weight: FontWeight.w700, color: SavedColors.orange)
                            .copyWith(letterSpacing: 1.6)),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: const [
                      BoxShadow(color: Color(0x0A783C0A), blurRadius: 2),
                      BoxShadow(color: Color(0x0F783C0A), blurRadius: 30, offset: Offset(0, 10)),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (var i = 0; i < _faq.length; i++)
                      InkWell(
                        onTap: _sending ? null : () => _send(override: _faq[i].$1),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 62),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                          decoration: BoxDecoration(
                            border: i < _faq.length - 1
                                ? const Border(bottom: BorderSide(color: _hair))
                                : null,
                          ),
                          child: Row(children: [
                            Icon(_faq[i].$2, size: 24, color: _faq[i].$3),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(_faq[i].$1,
                                  style: AppTheme.body(size: 15, weight: FontWeight.w500, color: SavedColors.ink)
                                      .copyWith(height: 1.3)),
                            ),
                            const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFFB9B9B4)),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _roundBack() => Material(
        color: Colors.white.withOpacity(0.8),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => context.canPop() ? context.pop() : context.go('/dashboard'),
          child: const SizedBox(
            width: 44, height: 44,
            child: Icon(Icons.chevron_left_rounded, size: 26, color: SavedColors.ink),
          ),
        ),
      );

  Widget _header() => Container(
        decoration: const BoxDecoration(
          color: Color(0xE6FFFFFF),
          border: Border(bottom: BorderSide(color: Color(0xFFF4E6DB))),
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 16, 10),
        child: Row(children: [
          _roundBack(),
          const SizedBox(width: 10),
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 46, height: 46,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFFB98A), width: 1.5),
              ),
              child: const Icon(Icons.headset_mic_outlined, size: 22, color: SavedColors.orange),
            ),
            Positioned(
              right: -1, bottom: -1,
              child: Container(
                width: 12, height: 12,
                decoration: BoxDecoration(
                  color: const Color(0xFF22C55E),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("Centre d'aide GROSHOP",
                  style: AppTheme.body(size: 16.5, weight: FontWeight.w700, color: SavedColors.ink)),
              const SizedBox(height: 2),
              Text('Support GROSHOP · réponse rapide',
                  style: AppTheme.body(size: 12.5, color: const Color(0xFF4B4B50))),
            ]),
          ),
        ]),
      );

  // ── Carte « Quel est votre sujet ? » (tant que le support n'a pas répondu) ──
  Widget _guideCard() => Container(
        margin: const EdgeInsets.only(top: 8, bottom: 4),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFF4E6DB)),
          boxShadow: const [BoxShadow(color: Color(0x0F783C0A), blurRadius: 30, offset: Offset(0, 10))],
        ),
        child: Column(children: [
          Text('Quel est votre sujet ?',
              style: AppTheme.body(size: 15, weight: FontWeight.w600, color: SavedColors.ink)),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF0E6DE)),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            for (final t in _topics)
              GestureDetector(
                onTap: _sending ? null : () => _send(override: t),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: const Color(0xFFFF9A52)),
                  ),
                  child: Text(t, style: AppTheme.body(size: 14, weight: FontWeight.w500, color: SavedColors.ink)),
                ),
              ),
          ]),
        ]),
      );

  Widget _bubble(SupportMessage m) {
    final mine = !m.fromAgent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: mine ? _userBg : _agentBg,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(22),
                topRight: const Radius.circular(22),
                bottomLeft: Radius.circular(mine ? 22 : 6),
                bottomRight: Radius.circular(mine ? 6 : 22),
              ),
            ),
            child: Opacity(
              opacity: m.pending ? 0.6 : 1,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (m.content.isNotEmpty)
                  Text.raw(m.content,
                      style: AppTheme.body(size: 15, color: SavedColors.ink).copyWith(height: 1.45)),
                if (m.attachmentUrl != null)
                  Padding(
                    padding: EdgeInsets.only(top: m.content.isNotEmpty ? 6 : 0),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.attach_file, size: 15, color: SavedColors.ink),
                      const SizedBox(width: 4),
                      Text('Pièce jointe', style: AppTheme.body(size: 13, color: SavedColors.ink)),
                    ]),
                  ),
              ]),
            ),
          ),
        ),
        if (m.createdAt != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 3, start: 4, end: 4),
            child: Text(m.pending ? 'Envoi…' : _hm(m.createdAt),
                style: AppTheme.body(size: 12, color: const Color(0xFF6B6B70))),
          ),
      ]),
    );
  }

  Widget _composer({bool big = false}) {
    final field = Container(
      constraints: BoxConstraints(minHeight: big ? 54 : 50),
      padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 6, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(big ? 27 : 25),
        border: Border.all(color: big ? const Color(0xFFF1E3D8) : const Color(0xFFEDE5DE)),
        boxShadow: big
            ? const [BoxShadow(color: Color(0x14FF7F02), blurRadius: 28, offset: Offset(0, 8))]
            : null,
      ),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _input,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            style: AppTheme.body(size: 15.5, color: SavedColors.ink),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: tr(big ? 'Écrivez votre message…' : 'Message…'),
              hintStyle: AppTheme.body(size: 15.5, color: SavedColors.faint),
            ),
            onSubmitted: (_) => _send(),
          ),
        ),
        GestureDetector(
          onTap: _send,
          child: Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              color: _sending ? const Color(0xFFFDA36B) : SavedColors.orange,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.send_rounded, size: 20, color: Colors.white),
          ),
        ),
      ]),
    );
    if (big) return field;
    return Container(
      color: const Color(0xE6FFFFFF),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: field,
    );
  }
}