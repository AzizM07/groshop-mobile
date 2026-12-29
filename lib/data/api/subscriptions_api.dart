import '../../state/account_data.dart';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api_client.dart';

double _d(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

class SubPlan {
  final String id;
  final String name;
  final double priceTnd;
  final double commissionPct;
  final int? maxProducts;
  final int durationDays;
  final List<String> features;
  final String code, description; // essentiel / pro / premium ; vide = ancienne formule
  final int sponsored; // produits « Sponsorisé » offerts par mois
  final bool highlighted;
  const SubPlan({
    this.code = '',
    this.description = '',
    this.sponsored = 0,
    this.highlighted = false,
    this.features = const [],
    required this.id,
    required this.name,
    this.priceTnd = 0,
    this.commissionPct = 0,
    this.maxProducts,
    this.durationDays = 30,
  });

  factory SubPlan.fromJson(Map m) => SubPlan(
        id: '${m['id']}',
        name: m['name']?.toString() ?? '',
        priceTnd: _d(m['price_tnd']),
        commissionPct: _d(m['commission_pct']),
        maxProducts: m['max_products'] == null ? null : (m['max_products'] as num?)?.toInt(),
        durationDays: (m['duration_days'] as num?)?.toInt() ?? 30,
        features: m['features'] is List
            ? [for (final f in m['features'] as List) '$f']
            : m['items'] is List
                ? [for (final f in m['items'] as List) '$f']
                : const [],
        code: m['code']?.toString() ?? '',
        description: m['description']?.toString() ?? '',
        sponsored: (m['sponsored_per_month'] as num?)?.toInt() ?? 0,
        highlighted: m['highlighted'] == true,
      );
}

class SubSubscription {
  final String id;
  final SubPlan? plan;
  final String status;
  final String? startedAt;
  final String? expiresAt;
  final bool free; // accès offert par GROSHOP
  const SubSubscription({required this.id, this.plan, this.status = 'active', this.startedAt, this.expiresAt, this.free = false});

  factory SubSubscription.fromJson(Map m) => SubSubscription(
        id: '${m['id']}',
        plan: (m['plan'] is Map) ? SubPlan.fromJson(m['plan'] as Map) : null,
        status: m['status']?.toString() ?? 'active',
        startedAt: m['started_at']?.toString(),
        expiresAt: m['expires_at']?.toString(),
        free: m['is_free'] == true,
      );
}

final subscriptionsApiProvider =
    Provider<SubscriptionsApi>((ref) => SubscriptionsApi(ref.read(dioProvider)));

class SubscriptionsApi {
  final Dio _dio;
  SubscriptionsApi(this._dio);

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

  // GET /store/subscriptions/plans/
  Future<List<SubPlan>> plans() async {
    final d = _decode((await _dio.get('/store/subscriptions/plans/')).data);
    final list = (d is List) ? d : (d is Map ? (d['results'] ?? const []) : const []);
    return (list as List).whereType<Map>().map(SubPlan.fromJson).toList();
  }

  // GET /store/subscriptions/me/  → abonnement actif ou null
  Future<SubSubscription?> mine() async {
    final d = _decode((await _dio.get('/store/subscriptions/me/')).data);
    return (d is Map) ? SubSubscription.fromJson(d) : null;
  }

  // POST /store/subscriptions/change/  { plan_id }
  // Formule payante plus chère → 402 : il faut passer par le paiement ([PlanNeedsPayment]).
  Future<SubSubscription?> changePlan(String planId) async {
    final r = await _dio.post('/store/subscriptions/change/', data: {'plan_id': planId});
    final d = _decode(r.data);
    final code = r.statusCode ?? 0;
    if (code == 402) throw const PlanNeedsPayment();
    if (code < 200 || code >= 300) throw SubscriptionError(_msg(d) ?? 'Changement impossible.');
    return (d is Map) ? SubSubscription.fromJson(d) : null;
  }

  // ══════════ Paiement d'une formule (mêmes appels que la page Abonnement du site) ══════════

  String? _msg(dynamic d) {
    if (d is! Map) return null;
    for (final k in ['error', 'detail', 'message']) {
      final v = d[k];
      if (v is String && v.isNotEmpty) return v;
      if (v is List && v.isNotEmpty) return '${v.first}';
    }
    for (final v in d.values) {
      if (v is List && v.isNotEmpty) return '${v.first}';
    }
    return null;
  }

  Map<String, dynamic> _post(Response r, String fallback) {
    final d = _decode(r.data);
    final code = r.statusCode ?? 0;
    if (code < 200 || code >= 300) throw SubscriptionError(_msg(d) ?? fallback);
    return (d is Map) ? d.cast<String, dynamic>() : <String, dynamic>{};
  }

  // GET /store/subscriptions/pay/info/ → { bank: {available, rib, holder, bank, reference}, d17: {number, name} }
  Future<PayInfo> payInfo() async {
    final d = _decode((await _dio.get('/store/subscriptions/pay/info/')).data);
    return PayInfo.fromJson(d is Map ? d : const {});
  }

  // GET /store/subscriptions/pay/status/ → dernier paiement déclaré (ou null)
  Future<LatestPayment?> latestPayment() async {
    final d = _decode((await _dio.get('/store/subscriptions/pay/status/')).data);
    return (d is Map && d['id'] != null) ? LatestPayment.fromJson(d) : null;
  }

  Future<void> payD17(String planId, String reference, String proofUrl) async {
    _post(
      await _dio.post('/store/subscriptions/pay/d17/',
          data: {'plan_id': planId, 'd17_reference': reference, 'proof_image_url': proofUrl}),
      "L'envoi a échoué. Réessayez.",
    );
  }

  Future<void> payBank(String planId, String proofUrl) async {
    _post(
      await _dio.post('/store/subscriptions/pay/bank/', data: {'plan_id': planId, 'proof_image_url': proofUrl}),
      "L'envoi a échoué. Réessayez.",
    );
  }

  Future<void> confirmCash(String code) async {
    _post(
      await _dio.post('/store/subscriptions/pay/cash/confirm/', data: {'payment_code': code}),
      'Code invalide ou déjà utilisé.',
    );
  }
}

class PlanNeedsPayment implements Exception {
  const PlanNeedsPayment();
}

class SubscriptionError implements Exception {
  final String message;
  const SubscriptionError(this.message);
  @override
  String toString() => message;
}

class PayInfo {
  final bool bankAvailable;
  final String rib, holder, bankName, reference;
  final String d17Number, d17Name;
  const PayInfo({
    this.bankAvailable = false,
    this.rib = '',
    this.holder = '',
    this.bankName = '',
    this.reference = '',
    this.d17Number = '',
    this.d17Name = 'GROSHOP',
  });
  factory PayInfo.fromJson(Map m) {
    final b = (m['bank'] is Map) ? m['bank'] as Map : const {};
    final d = (m['d17'] is Map) ? m['d17'] as Map : const {};
    String s(dynamic v) => v == null ? '' : '$v';
    return PayInfo(
      bankAvailable: b['available'] == true,
      rib: s(b['rib']),
      holder: s(b['holder']),
      bankName: s(b['bank']),
      reference: s(b['reference']),
      d17Number: s(d['number']),
      d17Name: s(d['name']).isEmpty ? 'GROSHOP' : s(d['name']),
    );
  }
}

class LatestPayment {
  final String id, method, status, planName, reference, note;
  final double amountTnd;
  const LatestPayment({
    required this.id,
    this.method = '',
    this.status = '',
    this.planName = '',
    this.reference = '',
    this.note = '',
    this.amountTnd = 0,
  });
  factory LatestPayment.fromJson(Map m) => LatestPayment(
        id: '${m['id']}',
        method: m['method']?.toString() ?? '',
        status: m['status']?.toString() ?? '',
        planName: m['plan_name']?.toString() ?? '',
        reference: m['reference']?.toString() ?? '',
        note: m['note']?.toString() ?? '',
        amountTnd: _d(m['amount_tnd']),
      );
}

final latestPaymentProvider =
    FutureProvider.autoDispose<LatestPayment?>((ref) => forAccount(ref, () => ref.read(subscriptionsApiProvider).latestPayment()));

final payInfoProvider =
    FutureProvider.autoDispose<PayInfo>((ref) => forAccount(ref, () => ref.read(subscriptionsApiProvider).payInfo()));
final plansProvider = FutureProvider<List<SubPlan>>((ref) => ref.read(subscriptionsApiProvider).plans());
final mySubscriptionProvider =
    FutureProvider.autoDispose<SubSubscription?>((ref) => forAccount(ref, () => ref.read(subscriptionsApiProvider).mine()));