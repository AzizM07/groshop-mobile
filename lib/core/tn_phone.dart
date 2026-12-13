// lib/core/tn_phone.dart — GROSHOP.tn
// Numéro tunisien : 8 chiffres commençant par 2, 3, 4, 5, 7 ou 9, avec ou sans +216 / 00216.
// (Même règle que le back : orders/rules.py — la vérification par SMS n'existe pas encore.)
String normalizeTnPhone(String? raw) {
  var d = (raw ?? '').replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('00216')) {
    d = d.substring(5);
  } else if (d.startsWith('216') && d.length == 11) {
    d = d.substring(3);
  }
  return RegExp(r'^[2-579]\d{7}$').hasMatch(d) ? d : '';
}

bool isValidTnPhone(String? raw) => normalizeTnPhone(raw).isNotEmpty;
