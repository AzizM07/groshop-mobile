import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/messaging_models.dart';
import 'api_client.dart';

final messagingApiProvider = Provider<MessagingApi>((ref) => MessagingApi(ref.read(dioProvider)));

/// Message refusé par le serveur, avec sa raison.
class MessageRefused implements Exception {
  final String? reason;
  const MessageRefused(this.reason);
}

class MessagingApi {
  final Dio _dio;
  MessagingApi(this._dio);

  dynamic _decode(dynamic data) {
    if (data is String) {
      try {
        return jsonDecode(data);
      } catch (_) {
        return null;
      }
    }
    return data;
  }

  // GET /messaging/  → liste des conversations
  Future<List<Conversation>> conversations() async {
    final d = _decode((await _dio.get('/messaging/')).data);
    final list = (d is List) ? d : (d is Map ? (d['results'] ?? const []) : const []);
    return (list as List).whereType<Map>().map(Conversation.fromJson).toList();
  }

  // GET /messaging/{id}/  → détail (messages + server_time)
  Future<ConversationDetail?> conversation(String id) async {
    final d = _decode((await _dio.get('/messaging/$id/')).data);
    return (d is Map) ? ConversationDetail.fromJson(d) : null;
  }

  // GET /messaging/{id}/poll/?after=&mark_read=
  Future<PollResult> poll(String id, {DateTime? after, bool markRead = true, bool typing = false}) async {
    final qp = <String, dynamic>{'mark_read': markRead ? '1' : '0'};
    if (typing) qp['typing'] = '1';
    if (after != null) qp['after'] = after.toUtc().toIso8601String();
    final d = _decode((await _dio.get('/messaging/$id/poll/', queryParameters: qp)).data);
    return (d is Map) ? PollResult.fromJson(d) : const PollResult();
  }

  /// Ma réaction à un message ; '' = je la retire. Renvoie toutes les réactions du message.
  Future<List<ChatReaction>> react(String id, String messageId, String emoji) async {
    final r = await _dio.post('/messaging/$id/react/$messageId/', data: {'emoji': emoji});
    final d = _decode(r.data);
    if (d is Map && d['reactions'] is List) return ChatReaction.list(d['reactions']);
    throw MessageRefused(d is Map ? (d['error'] ?? d['detail'])?.toString() : null);
  }

  /// POST /messaging/{id}/send/ — [product] : le produit dont parle ce message (null = aucun).
  /// Lève une [MessageRefused] avec le texte du serveur (mot interdit, bloqué…).
  Future<ChatMessage> sendMessage(String id, String content, {ChatProduct? product, bool supplier = false}) async {
    final r = await _dio.post('/messaging/$id/send/', data: {
      'content': content,
      'attachment_url': '',
      if (!supplier) 'product_id': product?.id, // le fournisseur répond, il ne choisit pas de produit
    });
    final d = _decode(r.data);
    if (d is Map && d['id'] != null) return ChatMessage.fromJson(d);
    throw MessageRefused(d is Map ? (d['error'] ?? d['detail'])?.toString() : null);
  }

  /// Discussion avec cette boutique, si elle existe déjà (une seule par fournisseur).
  Future<({String? id, ChatSupplierInfo? supplier, ChatPresence? presence})> resolve(String slug, {String? productId}) async {
    final d = _decode((await _dio.get('/messaging/resolve/$slug/',
            queryParameters: {if (productId != null) 'product_id': productId}))
        .data);
    if (d is! Map) return (id: null, supplier: null, presence: null);
    final id = d['id'] ?? d['conversation_id'];
    return (
      id: id == null ? null : '$id',
      supplier: d['supplier'] is Map ? ChatSupplierInfo.fromJson(d['supplier'] as Map) : null,
      presence: ChatPresence.from(d['presence']),
    );
  }

  Future<String> start(String slug, {String? productId}) async {
    final d = _decode((await _dio.post('/messaging/start/$slug/', data: {'product_id': productId})).data);
    final id = d is Map ? d['id'] : null;
    if (id == null) throw MessageRefused(d is Map ? (d['error'] ?? d['detail'])?.toString() : null);
    return '$id';
  }
}