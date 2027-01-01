// Modèle messagerie UNIFIÉ (acheteur + fournisseur).
// Une conversation porte les deux parties : `supplier` et `buyer`.
// L'écran acheteur affiche le fournisseur ; l'écran fournisseur affiche l'acheteur.

int _i(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? 0;
}

bool _b(dynamic v) => v == true;
DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());

/// CHAT_PRESENCE_V1 : l'autre personne — en ligne, dernière connexion, temps de réponse habituel, « écrit… ».
class ChatPresence {
  final bool isOnline, typing;
  final DateTime? lastSeen;
  final int? replyMinutes;
  const ChatPresence({this.isOnline = false, this.typing = false, this.lastSeen, this.replyMinutes});

  static ChatPresence? from(dynamic j) => j is Map
      ? ChatPresence(
          isOnline: _b(j['is_online']),
          typing: _b(j['typing']),
          lastSeen: _dt(j['last_seen']),
          replyMinutes: j['reply_minutes'] == null ? null : _i(j['reply_minutes']),
        )
      : null;

  bool same(ChatPresence? o) =>
      o != null && o.isOnline == isOnline && o.typing == typing && o.replyMinutes == replyMinutes && o.lastSeen == lastSeen;
}

/// Une réaction à un message (une par personne).
class ChatReaction {
  final String userId, emoji;
  const ChatReaction(this.userId, this.emoji);

  static const emojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

  static List<ChatReaction> list(dynamic j) => j is List
      ? [for (final r in j.whereType<Map>()) ChatReaction('${r['user_id']}', '${r['emoji'] ?? ''}')]
      : const [];

  static bool same(List<ChatReaction> a, List<ChatReaction> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].userId != b[i].userId || a[i].emoji != b[i].emoji) return false;
    }
    return true;
  }
}

class ChatSupplierInfo {
  final String? name, slug, logoUrl;
  final bool isOnline;
  const ChatSupplierInfo({this.name, this.slug, this.logoUrl, this.isOnline = false});

  factory ChatSupplierInfo.fromJson(Map j) => ChatSupplierInfo(
        name: (j['name'] ?? j['company_name'])?.toString(),
        slug: j['slug']?.toString(),
        logoUrl: j['logo_url']?.toString(),
        isOnline: _b(j['is_online']),
      );
}

class ChatBuyer {
  final String? id, fullName, city, avatarUrl;
  final bool isOnline;
  const ChatBuyer({this.id, this.fullName, this.city, this.avatarUrl, this.isOnline = false});

  factory ChatBuyer.fromJson(Map j) => ChatBuyer(
        id: j['id'] == null ? null : '${j['id']}',
        fullName: j['full_name']?.toString(),
        city: j['city']?.toString(),
        avatarUrl: j['avatar_url']?.toString(),
        isOnline: _b(j['is_online']),
      );
}

/// Produit dont parle un message.
class ChatProduct {
  final String id, name;
  final String? image;
  final bool inMedical;
  final double price, oldPrice; // connus seulement quand on vient de la fiche
  const ChatProduct({required this.id, required this.name, this.image, this.inMedical = false, this.price = 0, this.oldPrice = 0});

  String get route => inMedical ? '/medical/produit/$id' : '/produit/$id';

  static ChatProduct? from(dynamic j) => j is Map && j['id'] != null
      ? ChatProduct(
          id: '${j['id']}',
          name: '${j['name'] ?? ''}',
          image: (j['image']?.toString().isEmpty ?? true) ? null : j['image'].toString(),
          inMedical: j['in_medical'] == true,
        )
      : null;
}

/// État d'un de MES messages.
enum SendStatus { sending, failed, sent, delivered, seen }

class ChatMessage {
  final ChatProduct? product;
  final SendStatus? local; // sending / failed : pas encore confirmé par le serveur
  final String id, senderId, content;
  final String? attachmentUrl, messageType;
  final List<ChatReaction> reactions;
  final Map<String, dynamic>? quote; // devis (demande de personnalisation)
  final bool isRead;
  final DateTime? createdAt;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.content,
    this.attachmentUrl,
    this.messageType,
    this.isRead = false,
    this.createdAt,
    this.product,
    this.local,
    this.quote,
    this.reactions = const [],
  });

  SendStatus status(DateTime? deliveredAt) =>
      local ??
      (isRead
          ? SendStatus.seen
          : (deliveredAt != null && createdAt != null && !deliveredAt.isBefore(createdAt!)
              ? SendStatus.delivered
              : SendStatus.sent));

  bool get isText => messageType == null || messageType == 'text';

  ChatMessage copyWith({bool? isRead, SendStatus? local, List<ChatReaction>? reactions}) => ChatMessage(
        reactions: reactions ?? this.reactions,
        product: product, quote: quote, local: local ?? this.local,
        id: id, senderId: senderId, content: content,
        attachmentUrl: attachmentUrl, messageType: messageType,
        isRead: isRead ?? this.isRead, createdAt: createdAt,
      );

  factory ChatMessage.fromJson(Map j) => ChatMessage(
        id: '${j['id']}',
        senderId: '${j['sender_id'] ?? ''}',
        content: j['content']?.toString() ?? '',
        attachmentUrl: (j['attachment_url']?.toString().isEmpty ?? true) ? null : j['attachment_url'].toString(),
        messageType: j['message_type']?.toString(),
        isRead: _b(j['is_read']),
        createdAt: _dt(j['created_at']),
        product: ChatProduct.from(j['product']),
        reactions: ChatReaction.list(j['reactions']),
        quote: j['quote'] is Map ? (j['quote'] as Map).cast<String, dynamic>() : null,
      );
}

class Conversation {
  final String? lastSenderId;
  final SendStatus? lastStatus; // seulement quand le dernier message est de moi
  final List<String> productNames;
  final String id;
  final ChatSupplierInfo? supplier;
  final ChatBuyer? buyer;
  final String supplierName;
  final String buyerName;
  final String? lastMessage;
  final DateTime? lastMsgAt;
  final int unreadCount;
  final String? productName;
  final String? productId;

  const Conversation({
    required this.id,
    this.supplier,
    this.buyer,
    this.supplierName = 'Fournisseur',
    this.buyerName = 'Client',
    this.lastMessage,
    this.lastMsgAt,
    this.unreadCount = 0,
    this.productName,
    this.productId,
    this.lastSenderId,
    this.lastStatus,
    this.productNames = const [],
  });

  Conversation read() => Conversation(
        id: id, supplier: supplier, buyer: buyer, supplierName: supplierName, buyerName: buyerName,
        lastMessage: lastMessage, lastMsgAt: lastMsgAt, productName: productName, productId: productId,
        lastSenderId: lastSenderId, lastStatus: lastStatus, productNames: productNames,
      );

  // Alias pour compat avec l'écran fournisseur.
  String? get lastMessagePreview => lastMessage;

  factory Conversation.fromJson(Map j) {
    final lm = j['last_message'];
    final supMap = (j['supplier'] is Map) ? j['supplier'] as Map : null;
    final buyMap = (j['buyer'] is Map) ? j['buyer'] as Map : null;
    return Conversation(
      id: '${j['id']}',
      supplier: supMap != null ? ChatSupplierInfo.fromJson(supMap) : null,
      buyer: buyMap != null ? ChatBuyer.fromJson(buyMap) : null,
      supplierName: (j['supplier_name'] ?? supMap?['name'])?.toString() ?? 'Fournisseur',
      buyerName: (j['buyer_name'] ?? buyMap?['full_name'])?.toString() ?? 'Client',
      lastMessage: (lm is Map) ? lm['content']?.toString() : null,
      lastMsgAt: _dt(j['last_msg_at']) ?? (lm is Map ? _dt(lm['created_at']) : null),
      unreadCount: _i(j['unread_count']),
      lastSenderId: lm is Map && lm['sender_id'] != null ? '${lm['sender_id']}' : null,
      lastStatus: lm is Map
          ? switch (lm['status']) {
              'seen' => SendStatus.seen,
              'delivered' => SendStatus.delivered,
              'sent' => SendStatus.sent,
              _ => lm['is_read'] == true ? SendStatus.seen : SendStatus.sent,
            }
          : null,
      productNames: j['product_names'] is List ? (j['product_names'] as List).map((e) => '$e').toList() : const [],
      productName: j['product_name']?.toString(),
      productId: j['product_id'] == null ? null : '${j['product_id']}',
    );
  }
}

class ConversationDetail {
  final String id;
  final ChatSupplierInfo? supplier;
  final ChatBuyer? buyer;
  final String supplierName, buyerName, supplierSlug;
  final String? productName, productId;
  final ChatProduct? contextProduct; // produit choisi mais dont on n'a pas encore parlé
  final DateTime? deliveredAt;
  final List<ChatMessage> messages;
  final DateTime? serverTime;
  /// ⭐ Déc. 2026 : j'ai bloqué l'autre personne / elle m'a bloqué.
  final bool blockedByMe, blockedMe;
  final ChatPresence? presence;

  const ConversationDetail({
    required this.id,
    this.supplier,
    this.buyer,
    this.supplierName = '…',
    this.buyerName = 'Client',
    this.supplierSlug = '',
    this.productName,
    this.productId,
    this.messages = const [],
    this.serverTime,
    this.contextProduct,
    this.deliveredAt,
    this.blockedByMe = false,
    this.blockedMe = false,
    this.presence,
  });

  factory ConversationDetail.fromJson(Map j) {
    final supMap = (j['supplier'] is Map) ? j['supplier'] as Map : null;
    final buyMap = (j['buyer'] is Map) ? j['buyer'] as Map : null;
    return ConversationDetail(
      id: '${j['id']}',
      supplier: supMap != null ? ChatSupplierInfo.fromJson(supMap) : null,
      buyer: buyMap != null ? ChatBuyer.fromJson(buyMap) : null,
      supplierName: (j['supplier_name'] ?? supMap?['name'])?.toString() ?? '…',
      buyerName: (j['buyer_name'] ?? buyMap?['full_name'])?.toString() ?? 'Client',
      supplierSlug: (j['supplier_slug'] ?? supMap?['slug'])?.toString() ?? '',
      productName: j['product_name']?.toString(),
      productId: j['product_id'] == null ? null : '${j['product_id']}',
      messages: (j['messages'] is List)
          ? (j['messages'] as List).whereType<Map>().map(ChatMessage.fromJson).toList()
          : const [],
      serverTime: _dt(j['server_time']),
      contextProduct: ChatProduct.from(j['context_product']),
      deliveredAt: _dt(j['delivered_at']),
      blockedByMe: j['blocked_by_me'] == true,
      blockedMe: j['blocked_me'] == true,
      presence: ChatPresence.from(j['presence']),
    );
  }
}

class PollResult {
  final List<ChatMessage> messages;
  final List<String> readIds;
  final DateTime? serverTime, deliveredAt;
  final ChatPresence? presence;

  /// Message → ses réactions, pour toute la discussion (null : serveur pas encore à jour).
  final Map<String, List<ChatReaction>>? reactions;
  const PollResult(
      {this.messages = const [], this.readIds = const [], this.serverTime, this.deliveredAt, this.presence, this.reactions});

  factory PollResult.fromJson(Map j) => PollResult(
        messages: (j['messages'] is List)
            ? (j['messages'] as List).whereType<Map>().map(ChatMessage.fromJson).toList()
            : const [],
        readIds: (j['read_ids'] is List) ? (j['read_ids'] as List).map((e) => '$e').toList() : const [],
        deliveredAt: _dt(j['delivered_at']),
        presence: ChatPresence.from(j['presence']),
        reactions: j['reactions'] is Map
            ? {for (final e in (j['reactions'] as Map).entries) '${e.key}': ChatReaction.list(e.value)}
            : null,
        serverTime: _dt(j['server_time']),
      );
}