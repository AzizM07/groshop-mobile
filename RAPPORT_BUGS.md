# Groshop mobile — Rapport d'analyse (3 décembre 2026)

Analyse manuelle du code (`lib/`, `android/`, `ios/`, `pubspec.yaml`).
`flutter analyze` n'a pas pu être lancé ici : lance-le chez toi après avoir copié les fichiers.

Légende : ✅ corrigé dans ce zip · ❌ à faire de ton côté

---

## 🔴 Critique — à régler avant la mise en ligne sur Google Play

| # | Problème | Où | Statut |
|---|----------|----|--------|
| 1 | **IDs AdMob de TEST** : l'app affiche des pubs « Test Ad » et ne rapporte rien. | `AndroidManifest.xml` (APPLICATION_ID), `ios/Runner/Info.plist` (GADApplicationIdentifier), `lib/widgets/native_ad_pool.dart` (nativeUnit) | ❌ Mets tes vrais IDs AdMob |
| 2 | **Lien mort `/tendances`** : toucher le titre « Best Sellers » ouvrait l'écran d'erreur de go_router (la route n'existait pas). | `best_sellers.dart` → `app_router.dart` | ✅ Nouvel écran `TrendingScreen` + route |
| 3 | **Permission de localisation absente sur Android** : le bouton « ma position » du checkout (geolocator) échoue. | `AndroidManifest.xml` | ✅ `ACCESS_FINE_LOCATION` + `ACCESS_COARSE_LOCATION` ajoutées |
| 4 | **« 0,00 TND » affiché** pour les produits à prix réservé (`priceLocked`) : le backend renvoie 0, mais les cartes l'affichaient comme un vrai prix. | `widgets/product_card.dart`, `best_sellers.dart` | ✅ Affiche « Prix réservé » |
| 5 | **Fournisseurs bloqués sur une page vide** : un fournisseur sans abonnement est redirigé de force vers `/supplier/plan`, et un fournisseur non approuvé vers `/pending`. Ces deux routes sont des écrans `_Stub` « à construire ». | `routing/app_router.dart` | ❌ Construire ces 2 écrans |
| 6 | **« Gérer mes adresses »** (checkout) ouvre aussi un écran `_Stub`. | `checkout_screen.dart` l.657 → `/dashboard/addresses` | ❌ Construire l'écran ou cacher le bouton |
| 7 | **Compilation impossible sans `key.properties`** : `keystoreProperties["keyAlias"] as String` plantait même en debug sur un PC sans la clé. | `android/app/build.gradle.kts` | ✅ Signature release seulement si le fichier existe |

## 🟠 Important — sécurité et fiabilité

| # | Problème | Où | Statut |
|---|----------|----|--------|
| 8 | **HTTP en clair autorisé partout** (`cleartextTrafficPermitted="true"`) alors que l'API est en HTTPS. | `res/xml/network_security_config.xml` | ❌ Mettre `false` (sauf si des images sont servies en `http://`) |
| 9 | **Jetons de session en clair et sauvegardés dans Google Drive** : les cookies (`access_token`, `refresh_token`) sont dans un fichier simple, et `android:allowBackup` vaut `true` par défaut. | `cookie_store.dart`, `AndroidManifest.xml` | ❌ Ajouter `android:allowBackup="false"` sur `<application>` |
| 10 | **Démarrage plus lent / bloquant** : `await MobileAds.instance.initialize()` avant `runApp`, sans `try/catch`. Une erreur ici empêche l'app de se lancer. | `main.dart` | ❌ Lancer sans `await` (ou après `runApp`) dans un `try` |
| 11 | **Pas de consentement pub (UMP / RGPD)** : obligatoire pour les utilisateurs européens si l'app est distribuée en Europe. | `main.dart` | ❌ Ajouter `ConsentInformation` de google_mobile_ads |
| 12 | **Cœur « favori » toujours vide** au départ dans Best Sellers : il ne savait pas si le produit était déjà en favori → 2e tap = ajout en double. | ancien `best_sellers.dart` | ✅ Retiré du nouveau design |
| 13 | `setState` après un `await` sans vérifier `mounted` (si on quitte l'écran pendant l'envoi de la commande → erreur « setState() called after dispose() »). | `checkout_screen.dart` l.398-404 | ❌ Ajouter `if (!mounted) return;` |
| 14 | **17 `catch (_) {}` vides** : les erreurs disparaissent sans message pour l'utilisateur. | `product_screen.dart`, `settings_screen.dart`, écrans fournisseur… | ❌ Au minimum un `debugPrint` / SnackBar |

## 🟡 Performance et qualité

| # | Problème | Où | Statut |
|---|----------|----|--------|
| 15 | `Image.network` utilisé 16 fois (pas de cache) → images retéléchargées, plus de data et de lenteur. | plusieurs écrans | ❌ Remplacer par `CachedNetworkImage` (déjà dans le projet) |
| 16 | `withOpacity` utilisé 33 fois : déprécié dans les Flutter récents (avertissements). | partout | ❌ `color.withValues(alpha: 0.5)` |
| 17 | Fichiers en double / inutiles : `lib/data/product_card.dart` (jamais importé), `lib/data/historique/historique_screen.dart` (vide), `lib/data/widgets` (fichier vide), `android/app/google-services (3).json`, `android/hs_err_pid*.log` (rapports de crash Java). | — | ❌ À supprimer |

---

## Ce qui change dans ce zip

**Nouveau design de l'accueil (maquette D · Marketplace)**
- `lib/features/home/widgets/home_header.dart` : logo Groshop blanc **en haut à gauche** ; la ligne du logo se replie quand on fait défiler (`_hideLogoOnScroll`) ; bouton loupe orange retiré de la barre de recherche (loupe grise à gauche, caméra conservée). L'ancienne animation Lottie est désactivée (`_playLogoIntro = false`).
- `lib/features/home/widgets/home_category_row.dart` *(nouveau)* : catégories sur **une seule ligne** qui défile (image de la catégorie, sinon icône pastel) + « Tout voir ».
- `lib/features/home/widgets/best_sellers.dart` : réécrit — cartes horizontales (grande photo arrondie, nom sur 2 lignes, prix, ★ note · ventes, « Min. X pièces »).
- `lib/features/home/home_screen.dart` : fond **blanc uni** (plus de bande grise), ordre bannière → catégories → Best Sellers → « Pour vous ».

**Corrections** : #2, #3, #4, #7 ci-dessus
- `lib/features/trending/trending_screen.dart` *(nouveau)* + `lib/routing/app_router.dart`
- `lib/widgets/product_card.dart`
- `android/app/src/main/AndroidManifest.xml`, `android/app/build.gradle.kts`

## Après la copie

```
flutter pub get
flutter analyze
flutter run
```
