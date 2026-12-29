// Publicités fournisseur — mêmes appels que le site (pages SupplierAdsPage / SupplierAdsCreatePage) :
//   GET  /ads/summary/            KPI
//   GET  /ads/campaigns/          campagnes du fournisseur
//   POST /ads/campaigns/          création (awaiting_payment, place réservée 48 h)
//   POST /ads/campaigns/<id>/payment/  { method: 'd17', transaction_id }
//   POST /ads/campaigns/<id>/cancel/
//   GET  /ads/placements/         offres (format product / banner) + prix 7/14/30 j
//   GET  /ads/my-products/        produits approuvés
//   GET  /ads/availability/       places libres pour une période
//   POST /ads/upload/             image de bannière → { url }
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

double _d(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
int _i(dynamic v) => v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? 0);
String _s(dynamic v) => v == null ? '' : '$v';

class AdsError implements Exception {
  final String message;
  const AdsError(this.message);
  @override
  String toString() => message;
}

class AdCampaign {
  final String id, title, format, placementLabel, productId, categoryName, imageUrl;
  final String startDate, endDate, status, paymentMethod, paymentRef, rejectReason;
  final String? reservedUntil;
  final int durationDays, impressions, clicks;
  final double priceTnd;
  final bool startOnApproval;

  const AdCampaign({
    required this.id,
    this.title = '',
    this.format = 'product',
    this.placementLabel = '',
    this.productId = '',
    this.categoryName = '',
    this.imageUrl = '',
    this.startDate = '',
    this.endDate = '',
    this.status = '',
    this.paymentMethod = '',
    this.paymentRef = '',
    this.rejectReason = '',
    this.reservedUntil,
    this.durationDays = 0,
    this.impressions = 0,
    this.clicks = 0,
    this.priceTnd = 0,
    this.startOnApproval = false,
  });

  factory AdCampaign.fromJson(Map m) => AdCampaign(
        id: _s(m['id']),
        title: _s(m['title']),
        format: _s(m['format']).isEmpty ? 'product' : _s(m['format']),
        placementLabel: _s(m['placement_label']),
        productId: _s(m['product_id']),
        categoryName: _s(m['category_name']),
        imageUrl: _s(m['image_url']),
        startDate: _s(m['start_date']),
        endDate: _s(m['end_date']),
        status: _s(m['status']),
        paymentMethod: _s(m['payment_method']),
        paymentRef: _s(m['payment_ref']),
        rejectReason: _s(m['reject_reason']),
        reservedUntil: m['reserved_until']?.toString(),
        durationDays: _i(m['duration_days']),
        impressions: _i(m['impressions']),
        clicks: _i(m['clicks']),
        priceTnd: _d(m['price_tnd']),
        startOnApproval: m['start_on_approval'] == true,
      );
}

class AdsSummary {
  final int impressions, clicks, paidCount, freeSlotsWeek;
  final double ctr, spentMonth, platformCtr;
  final num? impressionsDelta, clicksDelta, ctrDelta;
  const AdsSummary({
    this.impressions = 0,
    this.clicks = 0,
    this.paidCount = 0,
    this.freeSlotsWeek = 0,
    this.ctr = 0,
    this.spentMonth = 0,
    this.platformCtr = 0,
    this.impressionsDelta,
    this.clicksDelta,
    this.ctrDelta,
  });
  factory AdsSummary.fromJson(Map m) => AdsSummary(
        impressions: _i(m['impressions']),
        clicks: _i(m['clicks']),
        paidCount: _i(m['paid_count']),
        freeSlotsWeek: _i(m['free_slots_week']),
        ctr: _d(m['ctr']),
        spentMonth: _d(m['spent_month']),
        platformCtr: _d(m['platform_ctr']),
        impressionsDelta: m['impressions_delta'] is num ? m['impressions_delta'] as num : null,
        clicksDelta: m['clicks_delta'] is num ? m['clicks_delta'] as num : null,
        ctrDelta: m['ctr_delta'] is num ? m['ctr_delta'] as num : null,
      );
}

class AdPlacement {
  final String code, label, description, format;
  final Map<int, double> prices;
  final int bannerWidth, bannerHeight;
  const AdPlacement({
    required this.code,
    this.label = '',
    this.description = '',
    this.format = 'product',
    this.prices = const {},
    this.bannerWidth = 1600,
    this.bannerHeight = 400,
  });
  factory AdPlacement.fromJson(Map m) {
    final p = (m['prices'] is Map) ? m['prices'] as Map : const {};
    return AdPlacement(
      code: _s(m['code']),
      label: _s(m['label']),
      description: _s(m['description']),
      format: _s(m['format']),
      prices: {for (final d in const [7, 14, 30]) d: _d(p['$d'])},
      bannerWidth: _i(m['banner_width']) == 0 ? 1600 : _i(m['banner_width']),
      bannerHeight: _i(m['banner_height']) == 0 ? 400 : _i(m['banner_height']),
    );
  }
}

class AdProduct {
  final String id, name, image, categoryName;
  final bool inStock;
  final double price;
  const AdProduct({required this.id, this.name = '', this.image = '', this.categoryName = '', this.inStock = true, this.price = 0});
  factory AdProduct.fromJson(Map m) => AdProduct(
        id: _s(m['id']),
        name: _s(m['name']),
        image: _s(m['image']),
        categoryName: _s(m['category_name']),
        inStock: m['in_stock'] != false,
        price: _d(m['base_price_tnd']),
      );
}

class AdCredits {
  final int total, left;
  final String nextAt;
  const AdCredits({this.total = 0, this.left = 0, this.nextAt = ''});
  factory AdCredits.fromJson(Map m) => AdCredits(total: _i(m['total']), left: _i(m['left']), nextAt: _s(m['next_at']));
}

class AdAvailability {
  final bool available;
  final int slotsLeft, maxSlots;
  final String startDate, endDate, categoryName;
  final double priceTnd;
  const AdAvailability({
    this.available = false,
    this.slotsLeft = 0,
    this.maxSlots = 0,
    this.startDate = '',
    this.endDate = '',
    this.categoryName = '',
    this.priceTnd = 0,
  });
  factory AdAvailability.fromJson(Map m) => AdAvailability(
        available: m['available'] == true,
        slotsLeft: _i(m['slots_left']),
        maxSlots: _i(m['max_slots']),
        startDate: _s(m['start_date']),
        endDate: _s(m['end_date']),
        categoryName: _s(m['category_name']),
        priceTnd: _d(m['price_tnd']),
      );
}

final adsApiProvider = Provider<AdsApi>((ref) => AdsApi(ref.read(dioProvider)));

class AdsApi {
  final Dio _dio;
  AdsApi(this._dio);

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

  String? _msg(dynamic d) {
    if (d is! Map) return null;
    for (final k in ['error', 'detail', 'message', 'non_field_errors']) {
      final v = d[k];
      if (v is String && v.isNotEmpty) return v;
      if (v is List && v.isNotEmpty) return '${v.first}';
    }
    for (final v in d.values) {
      if (v is List && v.isNotEmpty) return '${v.first}';
      if (v is String && v.isNotEmpty) return v;
    }
    return null;
  }

  dynamic _ok(Response r, String fallback) {
    final d = _decode(r.data);
    final code = r.statusCode ?? 0;
    if (code < 200 || code >= 300) throw AdsError(_msg(d) ?? fallback);
    return d;
  }

  List _list(dynamic d) => d is List ? d : (d is Map && d['results'] is List ? d['results'] as List : const []);

  Future<AdsSummary> summary() async {
    final d = _ok(await _dio.get('/ads/summary/'), 'Erreur serveur');
    return d is Map ? AdsSummary.fromJson(d) : const AdsSummary();
  }

  Future<List<AdCampaign>> campaigns() async {
    final d = _ok(await _dio.get('/ads/campaigns/'), 'Erreur serveur');
    return _list(d).whereType<Map>().map(AdCampaign.fromJson).toList();
  }

  Future<List<AdPlacement>> placements() async {
    final d = _ok(await _dio.get('/ads/placements/'), 'Erreur serveur');
    return _list(d).whereType<Map>().map(AdPlacement.fromJson).toList();
  }

  // Produits « Sponsorisé » compris dans la formule
  Future<AdCredits> planCredits() async {
    final d = _ok(await _dio.get('/ads/plan-credits/'), 'Erreur serveur');
    return d is Map ? AdCredits.fromJson(d) : const AdCredits();
  }

  Future<void> usePlanCredit(String productId) async {
    _ok(await _dio.post('/ads/plan-credits/', data: {'product': productId}), 'Envoi impossible. Réessayez.');
  }

  Future<List<AdProduct>> myProducts() async {
    final d = _ok(await _dio.get('/ads/my-products/'), 'Erreur serveur');
    return _list(d).whereType<Map>().map(AdProduct.fromJson).toList();
  }

  Future<AdAvailability> availability({
    required String placement,
    required int days,
    String? start,
    String? productId,
  }) async {
    final q = <String, dynamic>{'placement': placement, 'days': days};
    if (start != null) q['start'] = start;
    if (productId != null) q['product'] = productId;
    final d = _ok(await _dio.get('/ads/availability/', queryParameters: q), 'Disponibilité introuvable.');
    return d is Map ? AdAvailability.fromJson(d) : const AdAvailability();
  }

  Future<String> uploadBanner(Uint8List bytes, String filename) async {
    final form = FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)});
    final d = _ok(
      await _dio.post('/ads/upload/',
          data: form,
          options: Options(sendTimeout: const Duration(seconds: 90), receiveTimeout: const Duration(seconds: 90))),
      'Envoi impossible. Réessayez.',
    );
    final url = d is Map ? _s(d['url']) : '';
    if (url.isEmpty) throw const AdsError('Envoi impossible. Réessayez.');
    return url;
  }

  Future<AdCampaign> create(Map<String, dynamic> payload) async {
    final d = _ok(await _dio.post('/ads/campaigns/', data: payload), 'Réservation impossible. Réessayez.');
    return AdCampaign.fromJson(d is Map ? d : const {});
  }

  Future<void> payD17(String id, String transactionId) async {
    _ok(await _dio.post('/ads/campaigns/$id/payment/', data: {'method': 'd17', 'transaction_id': transactionId}),
        'Envoi impossible. Réessayez.');
  }

  Future<void> cancel(String id) async {
    _ok(await _dio.post('/ads/campaigns/$id/cancel/'), 'Annulation impossible.');
  }
}

final adsSummaryProvider = FutureProvider.autoDispose<AdsSummary>((ref) => ref.read(adsApiProvider).summary());
final adsCampaignsProvider =
    FutureProvider.autoDispose<List<AdCampaign>>((ref) => ref.read(adsApiProvider).campaigns());
final adCreditsProvider = FutureProvider.autoDispose<AdCredits>((ref) => ref.read(adsApiProvider).planCredits());
