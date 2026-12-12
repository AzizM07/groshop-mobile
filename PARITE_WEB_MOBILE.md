# Parité web ↔ mobile — 12 décembre 2026

Audit au niveau des écrans (routes web `App.jsx` comparées à `app_router.dart`).
`flutter analyze` n'a pas pu être lancé ici (pas de SDK Flutter) : la syntaxe des fichiers livrés est vérifiée, pas la compilation.

## ✅ Fait dans ce lot
| Écran | Avant | Maintenant |
|---|---|---|
| Adresses de livraison (`/adresses`, `/dashboard/addresses`) | écran vide « Stub » | liste, ajout, modification, suppression, adresse par défaut — même API que le web |
| Compte fournisseur en attente (`/pending`) | écran vide | statut (en attente / refusé), actualiser, ouvrir le dossier sur le site, assistance |
| Choix du plan fournisseur (`/supplier/plan`) | écran vide (fournisseur bloqué) | liste des plans ; plan gratuit activé ; plan payant → paiement sur le site |
| Laisser un avis (`/avis`) | bouton « bientôt » | note, commentaire, jusqu'à 6 photos (comme `SubmitReviewPage`) |
| Commandes | bouton « Confirmer la réception » sans effet (aucune API côté serveur, absent du web) | retiré |
| Liens de notification | seuls les chemins de l'app marchaient | les liens du site (`/dashboard/commandes`, `/medical/produit/…`, …) sont convertis |
| Paramètres | « Adresses » et « Notifications » = bientôt | actifs ; + CGU, Confidentialité, À propos |
| Démarrage | attendait AdMob avant d'afficher l'app | AdMob en arrière-plan ; `allowBackup=false` |

## ❌ Toujours absent du mobile (présent sur le web)
**Acheteur**
- Paramètres : profil, e-mail, téléphone, suppression du compte, confidentialité, e-mails, publicité, vérification pro (seuls mot de passe, langue, notifications existent)
- Espace GROSHOP Médical (`/medical`, recherche par image médicale)
- Espace Services / impression 3D (`/services`)
- Page catalogue d'une boutique (`/:slug/catalogue`) et les 8 modèles de vitrine : le mobile affiche le profil fournisseur natif
- Liens de réinitialisation du mot de passe et de confirmation d'e-mail ouverts dans l'app
- Paiement en ligne (`/checkout/paiement` est encore un écran « Stub »)

**Fournisseur**
- Publicités (`/supplier/ads`, création), Promotions
- Éditeur de boutique (`/supplier/shop`), vérification du compte (`/supplier/verification`), mot de passe fournisseur

## 🟠 Reste du rapport du 3 décembre (RAPPORT_BUGS.md)
#1 IDs AdMob de test, #8 HTTP en clair autorisé, #11 consentement pub (RGPD), #13 `mounted` dans checkout, #14 `catch (_) {}` vides, #15 `Image.network` sans cache, #17 fichiers inutiles.

## Priorité conseillée pour la suite
1. Paiement en ligne du checkout (bloquant pour un vrai lancement mobile)
2. Paramètres du compte (profil, e-mail, téléphone, suppression — suppression du compte est exigée par Google Play)
3. Publicités fournisseur et éditeur de boutique
4. Catalogue de boutique + liens e-mail dans l'app
