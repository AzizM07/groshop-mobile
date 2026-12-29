/// SUPPLIER_ACCESS_V1 : ce que GROSHOP a décidé pour cette boutique (reste à payer, blocage).
class SupplierAccess {
  final bool blocked, late;
  final String reason;
  final double due;
  final DateTime? dueAt;
  const SupplierAccess({this.blocked = false, this.late = false, this.reason = '', this.due = 0, this.dueAt});

  factory SupplierAccess.fromJson(Map j) => SupplierAccess(
        blocked: j['blocked'] == true,
        late: j['late'] == true,
        reason: '${j['block_reason'] ?? ''}',
        due: double.tryParse('${j['amount_due'] ?? 0}') ?? 0,
        dueAt: DateTime.tryParse('${j['due_at'] ?? ''}'),
      );

  Map<String, dynamic> toJson() => {
        'blocked': blocked, 'late': late, 'block_reason': reason, 'amount_due': '$due', 'due_at': dueAt?.toIso8601String(),
      };

  @override
  bool operator ==(Object o) =>
      o is SupplierAccess && o.blocked == blocked && o.late == late && o.reason == reason && o.due == due && o.dueAt == dueAt;
  @override
  int get hashCode => Object.hash(blocked, late, reason, due, dueAt);
}

class Supplier {
  final String id;
  final String companyName;
  final String slug;
  final String verificationStatus; // 'pending' | 'approved' | 'rejected'
  final bool hasActiveSubscription;
  final int followersCount;
  final String? logoUrl;
  final SupplierAccess access;

  const Supplier({
    required this.id,
    required this.companyName,
    required this.slug,
    required this.verificationStatus,
    this.hasActiveSubscription = false,
    this.followersCount = 0,
    this.logoUrl,
    this.access = const SupplierAccess(),
  });

  bool get isApproved => verificationStatus == 'approved';

  Map<String, dynamic> toJson() => {
        'id': id, 'company_name': companyName, 'slug': slug,
        'verification_status': verificationStatus,
        'has_active_subscription': hasActiveSubscription, 'followers_count': followersCount,
        'logo_url': logoUrl, 'access': access.toJson(),
      };

  factory Supplier.fromJson(Map<String, dynamic> j) => Supplier(
        id: '${j['id']}',
        companyName: j['company_name'] ?? '',
        slug: j['slug'] ?? '',
        verificationStatus: j['verification_status'] ?? 'pending',
        hasActiveSubscription: (j['has_active_subscription'] ?? false) && !(j['access'] is Map && j['access']['blocked'] == true),
        followersCount: j['followers_count'] ?? 0,
        logoUrl: (j['store'] is Map ? j['store']['logo_url'] : j['logo_url'])?.toString(),
        access: j['access'] is Map ? SupplierAccess.fromJson(j['access'] as Map) : const SupplierAccess(),
      );
}