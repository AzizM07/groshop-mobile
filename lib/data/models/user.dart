class User {
  final String id;
  final String email;
  final String fullName;
  final String role; // 'buyer' | 'supplier'
  final bool isActive;
  final bool isVerified;
  final String? phone, avatarUrl;
  final bool phoneVerified;

  const User({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.isActive = true,
    this.isVerified = false,
    this.phone,
    this.avatarUrl,
    this.phoneVerified = false,
  });

  bool get isSupplier => role == 'supplier';

  Map<String, dynamic> toJson() => {
        'id': id, 'email': email, 'full_name': fullName, 'role': role,
        'is_active': isActive, 'is_verified': isVerified,
        'phone': phone, 'avatar_url': avatarUrl, 'phone_verified': phoneVerified,
      };

  factory User.fromJson(Map<String, dynamic> j) => User(
        id: '${j['id']}',
        email: j['email'] ?? '',
        fullName: j['full_name'] ?? '',
        role: j['role'] ?? 'buyer',
        isActive: j['is_active'] ?? true,
        isVerified: j['is_verified'] ?? false,
        phone: j['phone']?.toString(),
        avatarUrl: j['avatar_url']?.toString(),
        phoneVerified: j['phone_verified'] == true,
      );
}