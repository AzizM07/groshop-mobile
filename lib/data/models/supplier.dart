class Supplier {
  final String id;
  final String companyName;
  final String slug;
  final String verificationStatus; // 'pending' | 'approved' | 'rejected'
  final bool hasActiveSubscription;
  final int followersCount;
  final String? logoUrl;

  const Supplier({
    required this.id,
    required this.companyName,
    required this.slug,
    required this.verificationStatus,
    this.hasActiveSubscription = false,
    this.followersCount = 0,
    this.logoUrl,
  });

  bool get isApproved => verificationStatus == 'approved';

  Map<String, dynamic> toJson() => {
        'id': id, 'company_name': companyName, 'slug': slug,
        'verification_status': verificationStatus,
        'has_active_subscription': hasActiveSubscription, 'followers_count': followersCount,
        'logo_url': logoUrl,
      };

  factory Supplier.fromJson(Map<String, dynamic> j) => Supplier(
        id: '${j['id']}',
        companyName: j['company_name'] ?? '',
        slug: j['slug'] ?? '',
        verificationStatus: j['verification_status'] ?? 'pending',
        hasActiveSubscription: j['has_active_subscription'] ?? false,
        followersCount: j['followers_count'] ?? 0,
        logoUrl: (j['store'] is Map ? j['store']['logo_url'] : j['logo_url'])?.toString(),
      );
}