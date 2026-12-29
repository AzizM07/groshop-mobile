import 'package:flutter/foundation.dart' show defaultTargetPlatform, kDebugMode, TargetPlatform;
import 'package:google_sign_in/google_sign_in.dart';

/// Client ID WEB du projet Firebase « groshop-aa80d » (Google Cloud → Auth Platform → Clients).
/// Le client Android (package tn.groshop.groshop + SHA-1 de la clé de signature Play) est créé
/// dans le MÊME projet. Le serveur accepte cet ID via GOOGLE_EXTRA_CLIENT_IDS.
const _webClientId =
    '333926509536-vk4m0oqui2ord49b89laf6s0k8n97jm2.apps.googleusercontent.com';

/// Ancien client Web (projet 714757960599). Utilisé :
///  - sur iOS (client iOS de Info.plist dans ce même projet) ;
///  - en debug (`flutter run`) : la clé debug et la clé d'importation sont déjà liées à ce projet
///    (Google interdit la même paire package + SHA-1 dans deux projets).
/// Le serveur accepte les deux ID (GOOGLE_CLIENT_ID + GOOGLE_EXTRA_CLIENT_IDS).
const _webClientIdIos =
    '714757960599-8s72nke0b78nstg5qqcd69qqgesgheb1.apps.googleusercontent.com';

final _googleSignIn = GoogleSignIn(
  serverClientId: (kDebugMode || defaultTargetPlatform == TargetPlatform.iOS) ? _webClientIdIos : _webClientId,
  scopes: ['email', 'profile'],
);

/// Retourne l'idToken Google, ou null si l'utilisateur a annulé.
Future<String?> signInWithGoogleNative({bool choose = false}) async {
  // Ajout d'un compte : Google redemande lequel, au lieu de reprendre le dernier utilisé.
  if (choose) {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
  }
  final account = await _googleSignIn.signIn();
  if (account == null) return null;
  final auth = await account.authentication;
  return auth.idToken;
}