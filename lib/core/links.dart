import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:url_launcher/url_launcher.dart';

/// Site web public GROSHOP. Surchargeable au build :
/// flutter run --dart-define=WEB_URL=http://192.168.1.10:5173
const kWebBaseUrl = String.fromEnvironment('WEB_URL', defaultValue: 'https://groshop.tn');

/// ⭐ Déc. 2026 : adresse publique d'une boutique = toujours `nom.groshop.tn`
/// (jamais groshop.tn/nom). Un slug qui ne peut pas être un nom d'hôte (arabe, « _ »…)
/// reste sur groshop.tn/<slug>, comme sur le site web.
String shopWebUrl(String slug) {
  final s = slug.trim();
  if (RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(s)) return 'https://$s.groshop.tn';
  return '$kWebBaseUrl/${Uri.encodeComponent(s)}';
}

/// Ouvre une page du site (chemin relatif `/devenir-fournisseur`) ou une URL
/// absolue dans le navigateur du téléphone.
Future<void> openExternal(BuildContext context, String pathOrUrl) async {
  final uri = Uri.parse(pathOrUrl.startsWith('http') ? pathOrUrl : '$kWebBaseUrl$pathOrUrl');
  bool ok;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text("Impossible d'ouvrir la page.")));
  }
}

/// Adresse publique d'une boutique (un nom en arabe ou avec « _ » reste sur groshop.tn).
String shopLink(String slug) => RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(slug)
    ? 'https://$slug.groshop.tn'
    : 'https://groshop.tn/${Uri.encodeComponent(slug)}';
