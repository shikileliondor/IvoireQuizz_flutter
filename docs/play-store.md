# Publication Google Play — IvoireQuiz

Nom officiel : **IvoireQuiz**, partout (app, fiche Play, site, politique de
confidentialité).

## Version à envoyer

- `version: 1.0.0+2` dans `pubspec.yaml`. Augmenter le nombre après `+` à
  chaque envoi sur la Play Console, même en test interne.
- `flutter build appbundle` → `build/app/outputs/bundle/release/app-release.aab`,
  signé avec la clé d'envoi (SHA-1 `FA:C6:4A:39:…:96:55`, voir
  [developpement.md](developpement.md)).
- Vérifié sur l'AAB du 9 décembre 2026 : `targetSdk` 36, `minSdk` 24,
  permissions `INTERNET`, `ACCESS_NETWORK_STATE`, `POST_NOTIFICATIONS`,
  `VIBRATE`, `WAKE_LOCK` et réception Firebase. Pas d'identifiant publicitaire
  (`AD_ID`) : répondre « Non » à la question sur l'identifiant publicitaire.

## Fiche Play Store

**Nom de l'application** : IvoireQuiz

**Description courte** (80 caractères au plus) :

> Testez votre culture ivoirienne avec des quiz, défis et classements.

**Description complète** :

> Découvrez la Côte d'Ivoire en vous amusant avec IvoireQuiz.
>
> Répondez à des quiz de culture générale, progressez dans la campagne,
> grimpez dans la ligue de la semaine et défiez vos amis. Chaque partie vous
> aide à approfondir vos connaissances sur l'histoire, la géographie, la
> culture et les richesses de la Côte d'Ivoire.
>
> Fonctionnalités principales :
> - quiz par catégorie et quiz mixtes ;
> - campagne à travers les régions et les villes ;
> - ligue hebdomadaire : montez de division chaque semaine ;
> - défis entre amis ;
> - classements et statistiques ;
> - parties hors ligne, synchronisées au retour du réseau ;
> - notifications pour les défis et demandes d'ami ;
> - réglages d'accessibilité, du son et des animations.

**Catégorie suggérée** : Jeux > Culture générale (Quiz).

**Images** (dans [play-store-assets/](play-store-assets/), recréées par
`generer-images.ps1`) :

- `icone-512.png` : icône 512 × 512 ;
- `image-presentation-1024x500.png` : image de présentation.

**Coordonnées** :

- E-mail d'assistance : `[ADRESSE DÉDIÉE À CRÉER]`, à reporter aussi dans
  `SITE_CONTACT_EMAIL` du `.env` de prod du backend (la politique de
  confidentialité l'affiche).
- Site : `https://laravelquizz.studiobeyam.net`
- Politique de confidentialité : `https://laravelquizz.studiobeyam.net/confidentialite`
- Suppression de compte (sans l'app) : `https://laravelquizz.studiobeyam.net/suppression-compte`

## Captures d'écran

Au moins 2, conseillé 4 à 8 : téléphone Android, portrait, compte de test sans
données personnelles (pas d'e-mail ni de vrai nom à l'écran).

1. Accueil avec les catégories.
2. Question de quiz et chronomètre.
3. Résultat de partie.
4. Carte de campagne.
5. Ligue (groupe de la semaine).
6. Classement.
7. Amis et défis.

Capture depuis le PC, téléphone connecté en adb :

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" exec-out screencap -p > capture-1.png
```

## Politique de confidentialité

Publiée sur le site (servi par le backend Laravel). À corriger côté backend
avant l'envoi :

- le site écrit encore « IvoirQuizz » (`APP_NAME` du `.env` de prod et quelques
  textes en dur) : remplacer par « IvoireQuiz » ;
- les sections 1 et 10 renvoient à « l'e-mail de la fiche Google Play » parce
  que `SITE_CONTACT_EMAIL` est vide en prod : le renseigner.

## Formulaire « Sécurité des données »

Données collectées **par l'application** (aligné sur la politique publiée) :

| Type de données (Play) | Collecté | Obligatoire | Finalité | Partagé |
|---|---:|---:|---|---|
| Nom (nom, pseudo) | Oui | Oui, sauf invité | Fonctionnement de l'app, gestion du compte | Non |
| Adresse e-mail | Oui | Oui, sauf invité | Gestion du compte | Non |
| ID utilisateur (compte, code ami, ID Google) | Oui | Oui | Fonctionnement de l'app, gestion du compte | Non |
| Activité dans l'app : interactions (parties, réponses, temps, scores, ligue) | Oui | Oui | Fonctionnement de l'app, prévention de la fraude | Non |
| Activité dans l'app : autre contenu généré (signalements de questions) | Oui | Non | Fonctionnement de l'app | Non |
| ID d'appareil ou autre (jeton Firebase de notification) | Oui | Non | Fonctionnement de l'app (notifications) | Non |
| Numéro de téléphone, ville, biographie | Non : aucun champ dans l'app | — | — | — |
| Position, contacts, photos, données financières, messages | Non | — | — | — |
| Journaux de plantage, diagnostics | Non : l'app n'en envoie pas | — | — | — |

- Les prestataires qui traitent les données pour notre compte (hébergeur LWS,
  Firebase, Sentry côté serveur) ne comptent pas comme un « partage » au sens
  de Google.
- Chiffrement en transit : **Oui** (HTTPS).
- Suppression des données : **Oui**, dans l'app (Profil › Supprimer mon compte)
  et sur `/suppression-compte`.
- Compte requis : **Non** (mode invité), un compte est proposé pour sauvegarder.
- Publicité : **aucune**. Achats intégrés : **aucun** (les pièces se gagnent
  en jouant).
- Public cible : 13 ans et plus (comme la politique).

## Classification du contenu (questionnaire IARC)

- Jeu de quiz/culture générale.
- Pas de violence graphique, contenu sexuel, jeu d'argent ou drogue identifié.
- Interactions entre utilisateurs limitées aux amis, défis, noms de profil,
  ligues et classements ; aucun chat libre.
- Répondre selon le contenu réel de toutes les questions stockées sur le
  serveur.

## Connexion Google après l'envoi

Le Play Store re-signe l'app avec sa propre clé. Sans client OAuth pour cette
clé, la connexion Google échoue (`ApiException: 10`) pour tous les joueurs qui
installent depuis le Store.

1. Play Console › IvoireQuiz › Tester et publier › **Intégrité de
   l'application** › Signature de l'application : copier le **SHA-1** du
   certificat de la clé de signature de l'application.
2. Google Cloud Console, projet `advance-copilot-512410-f6` › API et services ›
   Identifiants › Créer des identifiants › ID client OAuth › **Android** :
   package `net.studiobeyam.ivoirequiz`, SHA-1 de l'étape 1, nom « IvoireQuiz
   Play ».
3. Vérifier qu'un client Android existe aussi pour la clé d'envoi
   (`FA:C6:4A:39:…:96:55`, nom « IvoireQuiz upload »).

## Test interne obligatoire

Installer depuis la piste de test interne du Play Store, pas par USB.

- [ ] Créer un compte puis se reconnecter ; jouer en invité puis sauvegarder.
- [ ] Connexion Google (vérifie la clé de signature Google Play).
- [ ] Terminer un quiz par catégorie, un quiz mixte et une partie de moins de
      10 questions.
- [ ] Ligue : 3-2-1, chrono partagé, indice (pause du chrono), « Passer » puis
      retour sur la question, récapitulatif.
- [ ] Mode hors ligne (mode avion) dans cette version de production.
- [ ] Créer, recevoir et terminer un défi entre deux comptes.
- [ ] Demande d'ami et acceptation.
- [ ] Notification app ouverte, en arrière-plan et fermée.
- [ ] Déconnexion : plus de notifications ensuite.
- [ ] Supprimer un compte de test depuis l'app.
- [ ] Écrans avec une grande taille de texte.

## Avant de passer en production

- [ ] Backend déployé (Ligue au chrono partagé, aides, `coins_balance`). Sans
      lui, l'app joue la Ligue à l'ancienne : pas bloquant.
- [ ] Nom « IvoireQuiz » et e-mail de contact sur le site.
- [ ] Client OAuth Android pour la clé Google Play.
- [ ] Fiche complète : descriptions, images, captures, e-mail d'assistance.
- [ ] Formulaires Sécurité des données, classification, public cible.
- [ ] Test interne ci-dessus réussi.
