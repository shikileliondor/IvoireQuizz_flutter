# Mission : jeu hors ligne dans l'app Flutter IvoirQuizz

Le serveur Laravel est prêt. Il faut maintenant permettre de jouer sans réseau à trois modes : le **lancement rapide**, le **quiz du jour** et la **campagne de la ville en cours**. Les parties jouées hors ligne sont envoyées au serveur au retour du réseau.

Avant d'écrire du code, lis l'app existante : client HTTP, stockage local, gestion d'état, écrans de jeu, et la façon dont on joue aujourd'hui une partie de lancement rapide (`GET /api/quiz/questions` puis `POST /api/sessions`) et une partie de campagne (`/api/v1/levels/{id}/start`, puis `answer`, puis `finish`). Reprends ces conventions. N'ajoute un paquet (par exemple `connectivity_plus`, `uuid`, ou Hive/sqflite si aucun stockage n'existe) que s'il manque.

Tous les appels utilisent le jeton Sanctum actuel (`Authorization: Bearer …`).

---

## 1. Ce qui marche hors ligne

| Mode | Hors ligne |
|---|---|
| Lancement rapide (catégorie, chrono) | Oui |
| Quiz du jour | Oui, mais seulement à la date du paquet téléchargé |
| Campagne | Oui, mais seulement pour la ville en cours, téléchargée à l'avance |
| Ligue, coffres, défis entre amis, classements, boutique | Non : afficher la dernière version gardée ou « Connexion requise » |
| Indices et passes (payés en pièces) | Masqués hors ligne |

---

## 2. Télécharger les paquets

Il y en a deux. Télécharge-les dès qu'il y a du réseau : à l'ouverture de l'app, au retour du réseau, et après chaque envoi réussi de la file d'attente. Garde-les dans le stockage local. Un nouveau paquet remplace l'ancien.

### a) Lancement rapide et quiz du jour : `GET /api/quiz/offline-pack`

    { "success": true, "data": {
        "generated_at": "…",
        "chrono_seconds": 10,
        "questions": [ … ],
        "daily": { "date": "2026-12-07", "questions": [ … ] }
    } }

- Les questions ont **le même format que `GET /api/quiz/questions`** : `id`, `question_text`, `category_id`, `difficulty`, `points`, `time_limit`, `explanation`, `options[{id, option_text, is_correct}]`, etc. Réutilise le parseur existant.
- `questions` contient toute la banque en texte seul. Pour une partie hors ligne, tire 10 questions au hasard, filtrées par `category_id` en mode catégorie.
- `daily.questions` n'est valable que si la date du jour sur le téléphone est égale à `daily.date`. Sinon, le quiz du jour n'est pas disponible hors ligne.

### b) Campagne : `GET /api/v1/offline/cities/{cityId}/pack`

**Ville en cours** : prends-la dans `GET /api/v1/game/map`. C'est la première ville, dans l'ordre de la carte, qui a `is_unlocked = true` et `is_completed = false`. Si toutes les villes débloquées sont terminées, prends la dernière débloquée.

    { "success": true, "data": {
        "generated_at": "…",
        "city": { "id", "name", "slug", "region_id" },
        "lives": { "lives": 5, "max_lives": 5, "next_life_at": null, "regeneration_minutes": 30 },
        "chrono": { "questions": 10, "seconds_per_question": 10 },
        "levels": [ {
            "id", "title", "slug", "order", "is_boss", "passing_score",
            "rewards": { "xp", "coins", "gems" },
            "is_unlocked", "is_completed", "stars",
            "questions": [ { "id", "question", "type", "image_url", "difficulty", "points",
                             "xp_reward", "time_limit", "explanation",
                             "answers": [ { "id", "text", "order", "is_correct" } ] } ]
        } ]
    } }

- Si la ville est verrouillée, le serveur répond `422` avec `errors.reason = "city_locked"`. Ne propose alors pas la campagne hors ligne.
- Certaines questions ont une `image_url`. Télécharge ces images dans le cache en même temps que le paquet. Si une image manque hors ligne, n'ouvre pas l'étape qui la contient.

---

## 3. Jouer hors ligne

L'app applique elle-même, en local, les mêmes règles que le serveur.

**Lancement rapide et quiz du jour** : même déroulé qu'en ligne. On montre la bonne réponse après chaque question et le résultat local à la fin. Le temps de réponse de chaque question est compris entre 0 et 30 secondes.

**Campagne** :
- Une étape n'est jouable que si elle est débloquée.
- **Victoire** si `correctes / total × 100 >= passing_score`. Une victoire débloque localement l'étape suivante de la ville.
- **Mode `level`** : poser toutes les questions de l'étape. **Mode `chrono`** : en tirer `chrono.questions` au hasard, avec `chrono.seconds_per_question` secondes par question.
- Le temps de réponse ne doit pas dépasser la limite de la question (`time_limit`, ou le temps du chrono).
- **Vies** : une défaite retire une vie. À 0 vie, la campagne est bloquée. Une vie revient toutes les `regeneration_minutes` minutes, à partir de `next_life_at` et de l'horloge du téléphone, jusqu'à `max_lives`.

**Écran de résultat hors ligne** : affiche le score et les bonnes réponses calculés en local, avec la mention « Récompenses confirmées à la prochaine connexion ». N'affiche pas de pièces ni d'XP définitives : c'est le serveur qui les calcule.

---

## 4. File d'attente des parties

À la fin de chaque partie hors ligne :
1. Crée un `client_id` (UUID v4), qui ne changera plus jamais.
2. Note `played_at`, l'heure de fin en ISO 8601 avec le fuseau horaire.
3. Enregistre la partie dans une file persistante, ordonnée par `played_at`. Elle doit survivre à la fermeture de l'app.

### Envoi
- Se déclenche au retour du réseau, à l'ouverture de l'app, et **avant toute partie en ligne**. Les parties en ligne ne démarrent qu'une fois la file vide, ou après un échec d'envoi réseau.
- Les parties partent **une par une, dans l'ordre** : une étape gagnée hors ligne ne débloque la suivante sur le serveur qu'une fois rejouée.
- Un seul envoi à la fois : pas deux envois de la file en parallèle.

### Lancement rapide ou quiz du jour : `POST /api/sessions`
Le corps est celui d'une partie en ligne, plus `client_id` et `played_at` :

    { "mode": "category" | "chrono" | "daily",
      "category_id": 3,
      "duration_seconds": 84,
      "answers": [ { "question_id": 1, "selected_option_id": 7, "response_time_seconds": 6 } ],
      "client_id": "uuid", "played_at": "2026-12-07T18:42:10+00:00" }

### Campagne : `POST /api/v1/offline/game-sessions`

    { "client_id": "uuid", "level_id": 12, "mode": "level" | "chrono",
      "played_at": "2026-12-07T18:42:10+00:00",
      "answers": [ { "question_id": 301, "answer_id": 1204, "response_time": 6 } ] }

`answer_id: null` signifie : pas de réponse (temps écoulé). Réponse en cas de succès :
`{ id, client_id, level_id, status: "completed" | "failed", score, accuracy, correct_answers, wrong_answers, rewards: { xp, coins, gems }, finished_at, already_synced }`.

### Que faire de chaque réponse
| Réponse du serveur | Action |
|---|---|
| `201` | Partie enregistrée : la retirer de la file et mettre à jour solde, XP et progression. |
| `200` | Partie déjà reçue (renvoi après une coupure, rien n'est repayé) : la retirer de la file. |
| `422` | Partie refusée : la retirer de la file et prévenir le joueur (voir les raisons ci-dessous). |
| `401` | Session expirée : garder la file, reconnecter le joueur, puis reprendre l'envoi. |
| `429`, `5xx`, délai dépassé, pas de réseau | Garder la partie et réessayer plus tard (attente croissante, par exemple 5 s, 30 s, 2 min). Arrêter l'envoi pour l'instant. |

Raisons de refus (`errors.reason`) pour la campagne :
- `level_locked` : l'étape n'était pas débloquée sur le serveur ;
- `no_lives` : plus de vie au moment de l'envoi ;
- `invalid_game` : partie invalide.

Une erreur de validation `422` sur `played_at` veut dire que la partie date de plus de 7 jours : la retirer aussi.

Une fois la file vide, retélécharge `/api/v1/me`, `/api/v1/lives`, `/api/v1/game/map` et les deux paquets, pour que l'état local suive le serveur.

---

## 5. Interface

- Un bandeau discret « Hors ligne » quand il n'y a pas de réseau.
- Un compteur « N parties en attente d'envoi » (sur l'accueil ou dans le profil).
- Après un envoi réussi : « 3 parties envoyées : +120 pièces, +80 XP ».
- Après un refus : un message court par partie refusée, par exemple « Une partie de Yopougon n'a pas pu être enregistrée (étape verrouillée) ».
- Les boutons des modes qui ne marchent pas hors ligne sont désactivés, avec « Connexion requise ».
- Tout le texte est en français.

---

## 6. À livrer

- Le service de paquets, le service de file d'attente (persistante, ordonnée, un seul envoi à la fois), la détection du réseau, et l'adaptation des écrans de jeu.
- Des tests unitaires :
  - les règles locales : victoire, déblocage, vies et leur régénération ;
  - la file : ordre d'envoi, nouvel essai après échec réseau, retrait sur `200`, `201` et `422`, conservation sur `5xx` et `401` ;
  - un `client_id` qui ne change pas entre deux tentatives.
- Un test manuel en mode avion : jouer 2 étapes de campagne et 1 partie de lancement rapide, revenir en ligne, et vérifier les récompenses, la carte et la file vide.
- Ne modifie pas l'API ni le serveur. Si une donnée te manque, signale-le au lieu de la deviner.