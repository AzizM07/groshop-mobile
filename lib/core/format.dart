/// 12345.5 → « 12 345,50 » (espace insécable, comme le site).
String money(num n) {
  final p = n.toStringAsFixed(2).split('.');
  return '${thousands(int.parse(p[0]))},${p[1]}';
}

/// 5000 → « 5 000 »
String thousands(int n) => '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '\u00A0');
