import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'account_api.dart';
import 'api_client.dart';

final safetyApiProvider = Provider<SafetyApi>((ref) => SafetyApi(ref.read(dioProvider)));

/// Un utilisateur que j'ai bloqué (écran Paramètres › Utilisateurs bloqués).
class BlockedUser {
  final String userId, name;
  final String? conversationId;
  const BlockedUser({required this.userId, required this.name, this.conversationId});

  factory BlockedUser.fromJson(Map j) => BlockedUser(
        userId: '${j['user_id']}',
        name: (j['name'] ?? 'Utilisateur').toString(),
        conversationId: j['conversation_id'] == null ? null : '${j['conversation_id']}',
      );
}

/// Signalement de contenu + blocage d'utilisateurs (exigence App Store 1.2).
class SafetyApi {
  final Dio _dio;
  SafetyApi(this._dio);

  /// Le client Dio accepte les 4xx sans lever d'exception : on lève nous-mêmes
  /// une DioException pour tout ce qui n'est pas 2xx.
  static Response<T> _ok<T>(Response<T> r) {
    final code = r.statusCode ?? 0;
    if (code >= 200 && code < 300) return r;
    throw DioException(
      requestOptions: r.requestOptions,
      response: r,
      type: DioExceptionType.badResponse,
      message: AccountApi.messageOf(r.data) ?? 'Erreur $code',
    );
  }

  /// POST /messaging/report/
  /// targetType : message | conversation | user | review | question | answer
  /// reason     : spam | harassment | inappropriate | scam | other
  Future<void> report({
    required String targetType,
    required String targetId,
    required String reason,
    String comment = '',
  }) async {
    _ok(await _dio.post('/messaging/report/', data: {
      'target_type': targetType,
      'target_id': targetId,
      'reason': reason,
      'comment': comment,
    }));
  }

  /// POST /messaging/{conv}/block/ → bloque l'autre personne de la conversation.
  Future<void> blockConversation(String conversationId) async {
    _ok(await _dio.post('/messaging/$conversationId/block/'));
  }

  /// DELETE /messaging/{conv}/block/ → la débloque.
  Future<void> unblockConversation(String conversationId) async {
    _ok(await _dio.delete('/messaging/$conversationId/block/'));
  }

  /// GET /messaging/blocked/
  Future<List<BlockedUser>> blocked() async {
    final data = _ok(await _dio.get('/messaging/blocked/')).data;
    final list = (data is Map) ? data['results'] : data;
    if (list is! List) return const [];
    return list.whereType<Map>().map(BlockedUser.fromJson).toList();
  }

  /// DELETE /messaging/blocked/{user_id}/
  Future<void> unblockUser(String userId) async {
    _ok(await _dio.delete('/messaging/blocked/$userId/'));
  }
}
