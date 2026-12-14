import 'package:google_sign_in/google_sign_in.dart';

/// Client ID WEB du projet Firebase « groshop-aa80d » (Google Cloud → Auth Platform → Clients).
/// Le client Android (package tn.groshop.groshop + SHA-1 de la clé de signature Play) est créé
/// dans le MÊME projet. Le serveur accepte cet ID via GOOGLE_EXTRA_CLIENT_IDS.
const _webClientId =
    '333926509536-vk4m0oqui2ord49b89laf6s0k8n97jm2.apps.googleusercontent.com';

final _googleSignIn = GoogleSignIn(
  serverClientId: _webClientId,
  scopes: ['email', 'profile'],
);

/// Retourne l'idToken Google, ou null si l'utilisateur a annulé.
Future<String?> signInWithGoogleNative() async {
  final account = await _googleSignIn.signIn();
  if (account == null) return null;
  final auth = await account.authentication;
  return auth.idToken;
}