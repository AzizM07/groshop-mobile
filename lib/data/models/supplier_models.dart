// Modèles de l'espace fournisseur (dashboard).
// Champs déduits de la consommation dans MobileSupplierDashboard.jsx.

double _d(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

int _i(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? 0;
}

class SubOrderItem {
  final String productName;
  final String? productCategory;
  final double totalTnd;
  final double unitPriceTnd;
  final int quantity;
  /// Variantes choisies par le client : « Couleur: Rouge, Taille: XL » (vide si aucune).
  final String variantLabel;
  final String? image;
  /// Personnalisation saisie par le client : « Texte : Mehdi », « Logo : https://… ».
  final List<String> customLines;
  const SubOrderItem({
    required this.productName,
    this.productCategory,
    this.totalTnd = 0,
    this.unitPriceTnd = 0,
    this.quantity = 1,
    this.variantLabel = '',
    this.image,
    this.customLines = const [],
  });

  static List<String> _custom(dynamic raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final c in raw) {
      if (c is! Map) continue;
      final label = (c['label'] ?? '').toString().trim();
      final v = c['value'];
      final value = v is List ? v.join(', ') : (v ?? '').toString().trim();
      if (value.isEmpty) continue;
      out.add(label.isEmpty ? value : '$label : $value');
    }
    return out;
  }

  factory SubOrderItem.fromJson(Map m) => SubOrderItem(
        productName: m['product_name']?.toString() ?? '',
        productCategory: m['product_category']?.toString(),
        totalTnd: _d(m['total_tnd']),
        unitPriceTnd: _d(m['unit_price_tnd']),
        quantity: _i(m['quantity']) == 0 ? 1 : _i(m['quantity']),
        variantLabel: (m['variant_label'] ?? m['variant'] ?? '').toString(),
        image: (m['product_image']?.toString().isNotEmpty ?? false) ? m['product_image'].toString() : null,
        customLines: _custom(m['customization_values']),
      );
}

class SubOrder {
  final String id;
  final String status;
  final DateTime? createdAt;
  final double subtotalTnd;
  final String? buyerName;
  final int itemsCount;
  final String? primaryImage;
  final String? paymentMethod;
  final List<SubOrderItem> items;

  // ── Détail (client, livraison, délai de réponse) ──
  /// N° affiché partout (ORD-2026-0027), le même que dans la notification.
  final String? reference;
  final String? paymentStatus;
  final double shippingTnd;
  final double totalTnd;
  final String? buyerPhone;
  final String? buyerEmail;
  final String? buyerCompany;
  final String? recipientName;
  final String? shippingAddress;
  final Map<String, String>? shippingDetails;
  final String? notes;
  final String? deliveryType;
  final String? cancellationReason;
  /// Échéance pour accepter / refuser (seulement tant que la commande est « En attente »).
  final DateTime? respondBy;
  final bool respondOverdue;

  const SubOrder({
    required this.id,
    required this.status,
    this.createdAt,
    this.subtotalTnd = 0,
    this.buyerName,
    this.itemsCount = 0,
    this.primaryImage,
    this.paymentMethod,
    this.items = const [],
    this.reference,
    this.paymentStatus,
    this.shippingTnd = 0,
    this.totalTnd = 0,
    this.buyerPhone,
    this.buyerEmail,
    this.buyerCompany,
    this.recipientName,
    this.shippingAddress,
    this.shippingDetails,
    this.notes,
    this.deliveryType,
    this.cancellationReason,
    this.respondBy,
    this.respondOverdue = false,
  });

  /// « ORD-2026-0027 » (ou, à défaut, un court identifiant).
  String get displayRef =>
      (reference != null && reference!.isNotEmpty)
          ? reference!
          : '#${(id.length > 8 ? id.substring(0, 8) : id).toUpperCase()}';

  static String? _nz(dynamic v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }

  factory SubOrder.fromJson(Map m) => SubOrder(
        id: '${m['id']}',
        status: m['status']?.toString() ?? 'pending',
        createdAt: DateTime.tryParse(m['created_at']?.toString() ?? ''),
        subtotalTnd: _d(m['subtotal_tnd']),
        buyerName: m['buyer_name']?.toString(),
        itemsCount: _i(m['items_count']),
        primaryImage: m['primary_image']?.toString(),
        paymentMethod: m['payment_method']?.toString(),
        items: (m['items'] is List)
            ? (m['items'] as List).whereType<Map>().map(SubOrderItem.fromJson).toList()
            : const [],
        reference: _nz(m['order_reference']),
        paymentStatus: _nz(m['payment_status']),
        shippingTnd: _d(m['shipping_tnd']),
        totalTnd: m['total_tnd'] == null ? _d(m['subtotal_tnd']) + _d(m['shipping_tnd']) : _d(m['total_tnd']),
        buyerPhone: _nz(m['buyer_phone']),
        buyerEmail: _nz(m['buyer_email']),
        buyerCompany: _nz(m['buyer_company']),
        recipientName: _nz(m['recipient_name']),
        shippingAddress: _nz(m['shipping_address']),
        shippingDetails: m['shipping_details'] is Map
            ? (m['shipping_details'] as Map).map((k, v) => MapEntry(k.toString(), (v ?? '').toString()))
            : null,
        notes: _nz(m['notes']),
        deliveryType: _nz(m['delivery_type']),
        cancellationReason: _nz(m['cancellation_reason']),
        respondBy: DateTime.tryParse(m['respond_by']?.toString() ?? '')?.toLocal(),
        respondOverdue: m['respond_overdue'] == true,
      );
}

class ViewsByDay {
  final String date;
  final int uniques;
  final int views;
  const ViewsByDay({required this.date, this.uniques = 0, this.views = 0});

  factory ViewsByDay.fromJson(Map m) => ViewsByDay(
        date: m['date']?.toString() ?? '',
        uniques: _i(m['uniques']),
        views: _i(m['views']),
      );
}

class ProductViewRow {
  final String productId;
  final String name;
  final int views;
  final int uniques;
  final double avgSeconds;
  final num engagementPct;
  final String? image;
  const ProductViewRow({
    required this.productId,
    required this.name,
    this.image,
    this.views = 0,
    this.uniques = 0,
    this.avgSeconds = 0,
    this.engagementPct = 0,
  });

  factory ProductViewRow.fromJson(Map m) => ProductViewRow(
        productId: '${m['product_id']}',
        name: m['name']?.toString() ?? '',
        image: (m['image']?.toString().isNotEmpty ?? false) ? m['image'].toString() : null,
        views: _i(m['views']),
        uniques: _i(m['uniques']),
        avgSeconds: _d(m['avg_seconds']),
        engagementPct: (m['engagement_pct'] is num) ? m['engagement_pct'] as num : _i(m['engagement_pct']),
      );
}

class ChannelCount {
  final String channel;
  final int count;
  const ChannelCount({required this.channel, this.count = 0});
  factory ChannelCount.fromJson(Map m) =>
      ChannelCount(channel: m['channel']?.toString() ?? 'unknown', count: _i(m['count']));
}

class ChannelConv {
  final String channel;
  final num rate;
  const ChannelConv({required this.channel, this.rate = 0});
  factory ChannelConv.fromJson(Map m) => ChannelConv(
        channel: m['channel']?.toString() ?? 'unknown',
        rate: (m['rate'] is num) ? m['rate'] as num : _d(m['rate']),
      );
}

class SupplierStats {
  final List<ViewsByDay> viewsByDay;
  final List<ProductViewRow> productViewsRanked;
  final int viewsMonth;
  final int uniqueVisitors;
  final int sessionsCount;
  final int convertedCount;
  final num conversionRate;
  final List<ChannelCount> byChannel;
  final List<ChannelConv> conversionByChannel;

  const SupplierStats({
    this.viewsByDay = const [],
    this.productViewsRanked = const [],
    this.viewsMonth = 0,
    this.uniqueVisitors = 0,
    this.sessionsCount = 0,
    this.convertedCount = 0,
    this.conversionRate = 0,
    this.byChannel = const [],
    this.conversionByChannel = const [],
  });

  factory SupplierStats.fromJson(Map m) => SupplierStats(
        viewsByDay: (m['views_by_day'] is List)
            ? (m['views_by_day'] as List).whereType<Map>().map(ViewsByDay.fromJson).toList()
            : const [],
        productViewsRanked: (m['product_views_ranked'] is List)
            ? (m['product_views_ranked'] as List).whereType<Map>().map(ProductViewRow.fromJson).toList()
            : const [],
        viewsMonth: _i(m['views_month']),
        uniqueVisitors: _i(m['unique_visitors']),
        sessionsCount: _i(m['sessions_count']),
        convertedCount: _i(m['converted_count']),
        conversionRate: (m['conversion_rate'] is num) ? m['conversion_rate'] as num : _d(m['conversion_rate']),
        byChannel: (m['by_channel'] is List)
            ? (m['by_channel'] as List).whereType<Map>().map(ChannelCount.fromJson).toList()
            : const [],
        conversionByChannel: (m['conversion_by_channel'] is List)
            ? (m['conversion_by_channel'] as List).whereType<Map>().map(ChannelConv.fromJson).toList()
            : const [],
      );
}

// Produit du catalogue fournisseur.
class MyProduct {
  final String id;
  final String name;
  final String status;
  final double basePriceTnd;
  final int stockQty;
  final int soldCount;
  final double ratingAvg;
  final int ratingCount;
  final String? categoryName;
  final String? primaryImage;
  /// Vues totales du produit (back v96) — null si le serveur ne le renvoie pas.
  final int? viewCount;
  /// Disponibilité réelle (case « En stock » du produit) — c'est elle que le site affiche.
  /// stock_qty n'est pas tenu à jour par les fournisseurs (souvent 0).
  final bool inStock;
  /// Note de la fiche sur 100 (null si le serveur ne la renvoie pas).
  final int? score;
  /// Motif de refus ou note de l'équipe, et si le fournisseur a déjà répondu.
  final String teamNote;
  final bool noteAnswered;
  final String createdAt;

  bool get noteOpen => teamNote.isNotEmpty && !noteAnswered;

  const MyProduct({
    this.score,
    this.teamNote = '',
    this.noteAnswered = false,
    this.createdAt = '',
    this.inStock = true,
    this.id = '',
    this.name = '',
    this.status = 'draft',
    this.basePriceTnd = 0,
    this.stockQty = 0,
    this.soldCount = 0,
    this.ratingAvg = 0,
    this.ratingCount = 0,
    this.categoryName,
    this.primaryImage,
    this.viewCount,
  });

  factory MyProduct.fromJson(Map m) => MyProduct(
        id: '${m['id']}',
        name: m['name']?.toString() ?? '',
        status: m['status']?.toString() ?? 'draft',
        basePriceTnd: _d(m['base_price_tnd']),
        stockQty: _i(m['stock_qty']),
        soldCount: _i(m['sold_count']),
        ratingAvg: _d(m['rating_avg']),
        ratingCount: _i(m['rating_count']),
        categoryName: m['category_name']?.toString(),
        primaryImage: m['primary_image']?.toString(),
        viewCount: (m['view_count'] is num) ? (m['view_count'] as num).toInt() : null,
        inStock: (m['in_stock'] is bool) ? m['in_stock'] as bool : _i(m['stock_qty']) > 0,
        score: (m['score'] is num) ? (m['score'] as num).round() : null,
        teamNote: (m['rejection_reason'] ?? '').toString().trim(),
        noteAnswered: (m['review_ack_at'] ?? '').toString().isNotEmpty,
        createdAt: (m['created_at'] ?? '').toString(),
      );

  MyProduct copyWith({bool? inStock}) => MyProduct(
        id: id,
        name: name,
        status: status,
        basePriceTnd: basePriceTnd,
        stockQty: stockQty,
        soldCount: soldCount,
        ratingAvg: ratingAvg,
        ratingCount: ratingCount,
        categoryName: categoryName,
        primaryImage: primaryImage,
        viewCount: viewCount,
        inStock: inStock ?? this.inStock,
        score: score,
        teamNote: teamNote,
        noteAnswered: noteAnswered,
        createdAt: createdAt,
      );
}


// Profil fournisseur (GET /auth/supplier/me/) — champs de l'écran Réglages.
class SupplierProfileInfo {
  final String id;
  final String email;
  final String? fullName;
  final String companyName;
  final String? city;
  final String? wilaya;
  final String? address;
  final String? rcNumber;
  final String? taxNumber;
  final double? minOrderTnd;
  final String? phone;
  final String verificationStatus;
  final bool badgeActive; // BADGE_ROUTE_V115
  final String? logoUrl;
  final String slug;
  final String legalName;
  final String rejectionReason;
  final bool rneProvided;
  final bool cinProvided;
  /// État du dossier de vérification (« onboarding » du serveur).
  final Map<String, dynamic> onboarding;

  const SupplierProfileInfo({
    this.slug = '',
    this.legalName = '',
    this.rejectionReason = '',
    this.rneProvided = false,
    this.cinProvided = false,
    this.onboarding = const {},
    this.id = '',
    this.email = '',
    this.fullName,
    this.companyName = '',
    this.city,
    this.wilaya,
    this.address,
    this.rcNumber,
    this.taxNumber,
    this.minOrderTnd,
    this.phone,
    this.verificationStatus = 'pending',
    this.badgeActive = false,
    this.logoUrl,
  });

  factory SupplierProfileInfo.fromJson(Map m) {
    final store = (m['store'] is Map) ? m['store'] as Map : const {};
    double? minOrder;
    final mo = m['min_order_tnd'];
    if (mo != null) minOrder = _d(mo);
    return SupplierProfileInfo(
      id: '${m['id']}',
      email: m['email']?.toString() ?? '',
      fullName: m['full_name']?.toString(),
      companyName: m['company_name']?.toString() ?? '',
      city: m['city']?.toString(),
      wilaya: m['wilaya']?.toString(),
      address: m['address']?.toString(),
      rcNumber: m['rc_number']?.toString(),
      taxNumber: m['tax_number']?.toString(),
      minOrderTnd: minOrder,
      phone: m['phone']?.toString(),
      verificationStatus: m['verification_status']?.toString() ?? 'pending',
      badgeActive: m['badge_active'] == true,
      logoUrl: store['logo_url']?.toString(),
      slug: m['slug']?.toString() ?? '',
      legalName: m['legal_name']?.toString() ?? '',
      rejectionReason: m['rejection_reason']?.toString() ?? '',
      rneProvided: m['rne_provided'] == true,
      cinProvided: m['cin_provided'] == true,
      onboarding: (m['onboarding'] is Map) ? (m['onboarding'] as Map).cast<String, dynamic>() : const {},
    );
  }
}


// Utilisateurs actifs (GET /analytics/supplier/active-users/).
class DauWauMau {
  final int dau, wau, mau;
  const DauWauMau({this.dau = 0, this.wau = 0, this.mau = 0});
  factory DauWauMau.fromJson(Map m) =>
      DauWauMau(dau: _i(m['dau']), wau: _i(m['wau']), mau: _i(m['mau']));
}

class ActiveUsers {
  final DauWauMau uniqueVisitors;
  final DauWauMau authenticatedUsers;
  final num stickinessRatio;
  /// Sessions uniques des 5 dernières minutes (back v96) — null si le serveur ne le renvoie pas.
  final int? onlineNow;
  const ActiveUsers({
    this.uniqueVisitors = const DauWauMau(),
    this.authenticatedUsers = const DauWauMau(),
    this.stickinessRatio = 0,
    this.onlineNow,
  });
  factory ActiveUsers.fromJson(Map m) => ActiveUsers(
        uniqueVisitors: (m['unique_visitors'] is Map)
            ? DauWauMau.fromJson(m['unique_visitors'] as Map) : const DauWauMau(),
        authenticatedUsers: (m['authenticated_users'] is Map)
            ? DauWauMau.fromJson(m['authenticated_users'] as Map) : const DauWauMau(),
        stickinessRatio: (m['stickiness_ratio'] is num) ? m['stickiness_ratio'] as num : _d(m['stickiness_ratio']),
        onlineNow: (m['online_now'] is num) ? (m['online_now'] as num).toInt() : null,
      );
}

// Répartition par gouvernorat (GET /analytics/supplier/regions/).
class RegionStat {
  final String gouvernorat;
  final String label;
  final int ordersCount;
  final double revenue;
  const RegionStat({
    required this.gouvernorat,
    required this.label,
    this.ordersCount = 0,
    this.revenue = 0,
  });
  factory RegionStat.fromJson(Map m) => RegionStat(
        gouvernorat: m['gouvernorat']?.toString() ?? '',
        label: m['label']?.toString() ?? (m['gouvernorat']?.toString() ?? ''),
        ordersCount: _i(m['orders_count']),
        revenue: _d(m['revenue']),
      );
}