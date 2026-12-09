# API

Ce document décrit ce que **l'application envoie et lit**. Il n'a pas été écrit
à partir du code Laravel : il ne constitue donc pas un contrat exhaustif du
backend. Les formats de réponse marqués « observé » viennent de vraies réponses
du serveur de production (octobre 2026).

## Généralités

- **Base** : `<API_BASE_URL>/api`, soit `https://laravelquizz.studiobeyam.net/api`
  par défaut. Les chemins ci-dessous sont relatifs à cette base.
- **Authentification** : en-tête `Authorization: Bearer <auth_token>` sur tous
  les appels sauf inscription, connexion et Google.
- **Enveloppe** : `{ "success": bool, "data": ..., "message": "..." }`.
- **Erreurs** : la gestion de `401` varie selon l'écran ; certains suppriment le
  jeton et renvoient à la connexion, d'autres restent sur place. Une réponse
  `422` suit généralement la forme
  `{ "message": "...", "errors": { "champ": ["..."] } }`.

## Vue d'ensemble

| Méthode | Chemin | Utilisé par |
|---|---|---|
| POST | `/auth/register` | Inscription |
| POST | `/auth/login` | Connexion |
| POST | `/v1/auth/google` | Connexion Google |
| POST | `/auth/logout` | Profil |
| GET | `/auth/me` | Accueil, Classement |
| GET | `/v1/me` | Profil |
| PUT | `/v1/me` | Profil (modifier le pseudo) |
| GET | `/categories` | Accueil |
| GET | `/quiz/questions` | Quiz |
| POST | `/sessions` | Quiz (fin de partie) |
| GET | `/sessions` | Accueil (dernière partie), Profil (historique) |
| GET | `/v1/league/games` | Profil (historique, parties de Ligue) |
| POST | `/v1/league/games` | Ligue (départ d'une partie) |
| POST | `/v1/league/games/{id}/ready` | Ligue (chrono partagé : 1re question affichée) |
| POST | `/v1/league/games/{id}/answers` | Ligue |
| POST | `/v1/league/games/{id}/finish` | Ligue (score, rang, récapitulatif) |
| GET | `/profile/stats` | Profil |
| GET | `/achievements` | Profil |
| GET | `/friends` | Amis, Classement |
| GET | `/friends/requests` | Amis |
| POST | `/friends/add` | Amis |
| PUT | `/friends/{id}/accept` | Amis |
| DELETE | `/friends/{id}` | Amis (refuser / supprimer) |
| GET | `/friends/invite` | Profil (partage) |
| GET | `/leaderboard/global` | Classement |
| GET | `/leaderboard/weekly` | Classement |
| GET | `/leaderboard/friends` | Classement |
| POST | `/challenges` | Amis (créer un défi) |
| GET | `/challenges/{code}` | Quiz (défi), Résultat (suivi) |
| POST | `/challenges/{code}/submit` | Quiz (fin de défi) |
| GET | `/v1/game/map` | Campagne |
| GET | `/v1/levels/{id}` | Campagne (fiche du niveau) |
| POST | `/v1/levels/{id}/start` | Campagne |
| POST | `/v1/game-sessions/{id}/answer` | Quiz (Campagne) |
| POST | `/v1/game-sessions/{id}/finish` | Quiz (Campagne) |

## Authentification

### `POST /auth/register`

Envoi : `{ pseudo, name, email, password, password_confirmation }`. L'app met
le pseudo saisi dans `pseudo` et dans `name`.
Succès attendu : **201**, jeton lu dans `data.token`.

### `POST /auth/login`

Envoi : `{ email, password }`. Succès attendu : **200**, jeton dans
`data.token`.

### `POST /v1/auth/google`

Envoi : `{ id_token }` (jeton d'identité Google obtenu avec l'ID client Web en
`serverClientId`). L'app exige **200**, `success: true`, `data.token` non vide et
`data.token_type` = `bearer` (casse ignorée).

### `POST /auth/logout`

Sans corps. Le jeton local est supprimé quelle que soit la réponse.

### `GET /auth/me` et `GET /v1/me`

L'utilisateur est lu dans `data.user`, ou directement dans `data`. Champs
utilisés : `id`, `pseudo`, `name`, `email`, `total_score`, `friend_code`, `level`.

### `PUT /v1/me`

Envoi : `{ pseudo }`. Réponse : l'utilisateur mis à jour, au format de
`GET /v1/me`. En `422`, l'app affiche `errors.pseudo[0]` sous le champ.

### Pseudo

Nom public des joueurs (accueil, profil, classement, amis) : 3 à 15
caractères, lettres (accents compris), chiffres, `_` et `-`, sans espace, non
unique. Partout, l'app affiche `pseudo`, sinon le premier mot de `name` ;
jamais l'e-mail.

## Catégories et questions

### `GET /categories`

`data` : liste de catégories (`id`, `name`, plus icône et couleur si présentes).

### `GET /quiz/questions`

Paramètres : `mode` (`category`, `mixed` ou `daily`) et `category_id` en mode
catégorie.

Réponse observée :

```json
{
  "success": true,
  "data": [
    {
      "id": 65,
      "category_id": 8,
      "question_text": "Quelle association entre une culture et son produit est correcte ?",
      "difficulty": "medium",
      "explanation": "Les cabosses du cacaoyer contiennent les fèves…",
      "points": 15,
      "time_limit": 20,
      "options": [
        { "id": 253, "option_text": "Caféier — régimes de palme", "is_correct": false },
        { "id": 255, "option_text": "Cacaoyer — fèves de cacao", "is_correct": true }
      ]
    }
  ]
}
```

L'app accepte aussi la liste dans `data.questions` ou `data.data`
([`question_payload.dart`](../lib/features/quiz/utils/question_payload.dart)),
et des textes d'option dans `option_text`, `text` ou `label`. Le nombre de
questions renvoyé dépend de la catégorie : il peut être inférieur à 10.

## Parties

### `POST /sessions` (fin de partie)

Envoi :

```json
{
  "category_id": 8,
  "mode": "category",
  "duration_seconds": 38,
  "answers": [
    { "question_id": 6, "selected_option_id": 21, "response_time_seconds": 1 }
  ]
}
```

`selected_option_id` vaut `null` si le temps s'est écoulé.

Réponse observée (**201**) :

```json
{
  "success": true,
  "data": {
    "id": 6,
    "category": { "id": 8, "name": "Agriculture" },
    "mode": "category",
    "score": 65,
    "bonus_score": 0,
    "total_score": 65,
    "correct_answers": 3,
    "total_questions": 10,
    "duration_seconds": 38,
    "completed_at": "2026-10-28T10:48:23.000000Z",
    "answers": [
      {
        "question_id": 6,
        "selected_option_id": 21,
        "is_correct": false,
        "response_time_seconds": 1,
        "question": { "question_text": "…", "explanation": "…" },
        "selected_option": { "option_text": "…" },
        "correct_option": { "id": 22, "option_text": "Le coton" },
        "points_earned": 0
      }
    ]
  }
}
```

`data` est passé tel quel à l'écran de résultat.

> **Problème ouvert** : le serveur répond **422** quand la partie compte moins
> de 10 réponses, alors que `/quiz/questions` peut servir moins de 10 questions.
> Voir [Problèmes connus](problemes-connus.md#parties-de-moins-de-10-questions-refusées).

### `GET /sessions`

`data` : liste des parties, la plus récente en premier, au même format que
ci-dessus.

## Profil

- `GET /profile/stats` : statistiques du joueur ; la progression par catégorie
  est lue dans `data.by_category` (liste).
- `GET /achievements` : `data.badges` et `data.objectives`. Chaque objectif a
  un nom, une progression et une cible.
- `GET /friends/invite` : `data.message`, texte d'invitation prêt à partager.
- `GET /v1/me` : le code ami est lu dans `data.friend_code` (ou dans
  `data.user.friend_code`).
- `GET /v1/league/games?per_page=15` : `data.games`, parties de Ligue
  (`game_id`, `finished_at`, `correct_answers`, `total_questions`,
  `total_points`…). Absentes de `GET /sessions`, elles sont fusionnées dans
  l'historique, triées par date, avec le libellé « Ligue ». Elles n'ont pas
  d'écran de détail : `game_id` n'est pas un id de session.

## Amis

- `GET /friends` : liste d'amis. L'app cherche la liste dans `data`,
  `data.friends`, `friends`, `items`, `results` ou `users`.
- `GET /friends/requests` : demandes reçues, cherchées dans
  `received_requests`, `received`, `incoming_requests`, `incoming`, `requests`
  ou `friend_requests`.
- `POST /friends/add` : `{ friend_code }`, code mis en majuscules par l'app.
- `PUT /friends/{id}/accept` et `DELETE /friends/{id}` : sans corps.

Nom affiché : `pseudo`, sinon le premier mot de `name`, `full_name`,
`display_name` ou `username` (voir « Pseudo »).

## Classements

- `GET /leaderboard/global?page=n` et `GET /leaderboard/weekly?page=n` :
  paginés ; le bouton « Charger plus de joueurs » demande la page suivante.
  Seuls les joueurs avec des points sont listés : la liste peut être vide
  (lundi matin pour la semaine). `data.current_score` (Général) = points de
  tous les modes, affichés « Score total ». À 0 point, `current_user_rank`
  vaut « nombre de classés + 1 » : l'app affiche alors « non classé ».
- `GET /leaderboard/friends` : si la liste est vide, l'app se rabat sur
  `GET /friends` et trie elle-même par score.

## Ligue : deux chronos

`POST /v1/league/games` donne `timer` : `per_question` (10 s par question,
bonus de rapidité ; le joueur attend chaque verdict) ou `shared` (un seul
chrono pour la partie). Sans `timer`, l'app suit l'ancien mode.

Chrono partagé (`start_seconds`, `bonus_seconds`, `points_per_correct`,
`points_per_second`) — [`league_game_screen.dart`](../lib/features/league/screens/league_game_screen.dart),
[`league_shared_timer.dart`](../lib/features/league/data/league_shared_timer.dart) :

- images préchargées pendant un 3-2-1 (15 s au plus), puis
  `POST …/ready` quand la 1re question s'affiche : le chrono part. `ready` est
  en tête de la file des réponses (la 1re réponse part après lui) et réessayé
  deux fois en cas de coupure ou d'erreur 5xx ; sans lui, le serveur compte
  depuis le départ de la partie, préchargement compris ;
- le joueur enchaîne sans attendre : les réponses partent dans une file, une à
  la fois, dans l'ordre, avec `time_ms` = temps passé sur cette question
  (affichage → tap). Le serveur retire max(Σ `time_ms`, temps mesuré depuis
  le départ − 5 s) : un retard de file de quelques secondes ne coûte rien ;
- chaque verdict affiche ✓/✗ dans les pastilles du haut et « +5 s », et recale
  le chrono sur `remaining_ms` moins le temps écoulé depuis l'envoi ;
- chrono local à 0 : saisie arrêtée, verdicts attendus. Si le serveur rend du
  temps (bonne réponse jugée après le 0 local), la partie reprend ; sinon, ou
  sur `time_over`, ou après la dernière réponse : `POST …/finish` ;
- `…/finish` rend `time_bonus_points` (déjà dans `league_points`),
  `remaining_seconds` et `recap[]`, affiché sous le score (« Tes réponses »),
  avec un badge « indice » si `hint_used`.

### Aides en Ligue (chrono partagé seulement)

`POST /v1/league/games` donne `helpers` (`{hint, skip, pause_on_hint,
pause_seconds}`, même format que les autres modes), `has_hint` par question et
`coins_balance` (solde au départ : affiché, et achat refusé sans appel s'il est
inférieur au prix). Ancien chrono : aucune aide.

- **Passer** (gratuit, bouton si `helpers.skip.available`) : aucun appel
  serveur. La question repart en fin de liste et revient s'il reste du temps ;
  le chrono continue. Son `time_ms` cumule tous ses passages. Les réponses
  partent dans l'ordre où le joueur répond. Bouton grisé s'il ne reste qu'une
  question.
- **Indice** (payant, bouton si `helpers.hint.available`, `has_hint` et pas
  encore acheté) : `POST /v1/league/games/{game}/questions/{question}/hint`,
  envoyé après `ready`. `200` → `{hint, cost, coins_balance, pause_seconds}` :
  texte affiché, solde mis à jour, chrono local en pause `pause_seconds` à
  partir de la réception, ou jusqu'à la réponse (ou « Passer ») si plus tôt.
  `time_ms` = temps à l'écran − pause prise. Une réponse donnée pendant l'achat
  attend sa fin (réussite ou échec) avant de partir, sinon `already_answered`.
- Erreurs (`errors.reason`) : `no_hint` ou `hint_already_used` → bouton retiré
  pour la question ; `hint_unavailable` → indices retirés pour la partie ;
  `insufficient_coins` (422) → « Pas assez de pièces… » ; `time_over` ou
  `game_finished` → chrono local mis à 0, fin de partie comme d'habitude.

## Collection : cartes gagnées en Ligue

Code : [`lib/features/collection/`](../lib/features/collection/). Aucun point au
classement. Format d'une carte, le même partout (`CollectionCard`) :
`{id, slug, type, name, rarity: common|rare|epic|legendary, image_url|null,
unlocked, unlocked_at|null, how_to_unlock, progress: {current, target}|null,
description|null, fun_fact|null}`. `description` et `fun_fact` n'arrivent
qu'une fois la carte gagnée. `type` est un texte libre (`personality`,
`monument`, `tradition` aujourd'hui) : un type inconnu de l'app s'affiche
quand même, avec un libellé et un visuel génériques.

- `GET /v1/collection` → `{intro, unlocked_count, total, next_card|null,
  cards[], albums[]}` : album (route `/collection`). `albums[]` =
  `{type, name, unlocked_count, total, completed, reward_coins}`, une ligne
  de progression par album (« Complet · +200 pièces » une fois fini, sans
  pièces si `reward_coins` vaut 0) et un filtre par album. Sans `albums[]`,
  les filtres viennent des types des cartes. Les cartes verrouillées montrent
  une silhouette, la rareté, `how_to_unlock` et la progression. Un tap ouvre
  la fiche, avec l'histoire et « Le savais-tu ? » si la carte est gagnée.
  Tant que `image_url` est `null`, l'app dessine un visuel par type et par
  rareté.
- Profil › « Ma collection » : `unlocked_count/total` lus dans le même appel.
  Ligne masquée si la Ligue est désactivée et que l'appel échoue. Badge
  `collector` (ou `icon: collections_bookmark`) : icône d'album.
- `POST /v1/league/games` → `next_card|null` (format carte, avec `progress`) :
  « Objectif : Cheick Cissé 6/10 » pendant le 3-2-1.
- `POST /v1/league/games/{game}/answers` → `card|null` =
  `{id, name, rarity, image_url|null, current, target, completed}`, compté au
  moment de la réponse : puce « Cheick Cissé 7/10 » 2 s à la place de
  « Choisis la bonne réponse », dorée « Carte gagnée ! » si `completed`. La
  carte elle-même n'est donnée qu'au `/finish`.
- `recap[].card` (même format) : ligne sous la question dans le récap.
- `POST /v1/league/games/{game}/finish` :
  - `unlocked_cards[]` : plein écran « Nouvelle carte ! », puis une ligne par
    carte dans le résultat. Une carte n'est annoncée qu'une fois par
    téléphone (clé `collection_announced_cards`, id + `unlocked_at`), même si
    un second `/finish` la renvoie.
  - `completed_albums[]` = `{type, name, reward_coins}` : « Album complet ! »
    avec « +N pièces » (rien si 0), une fois par partie et par album (clé
    `collection_announced_albums`). Les pièces sont déjà créditées ; la fin
    de partie incrémente `leagueVersion`, ce qui recharge le solde de
    l'accueil et du profil.
- `GET /v1/league` → `data.collection` (`unlocked_count`, `total`,
  `next_card`) : ligne « Prochaine carte » de la page Ligue.
- Push `league_season_result` avec `card_ids` : le tap ouvre la page Ligue
  (`/home/league`), qui annonce les cartes de fin de saison.

## Défis

### `POST /challenges`

Envoi : `{ opponent_id }`. Lu : `data.code` (8 caractères).

### `GET /challenges/{code}`

Questions du défi dans `data.questions` (format repris dans
`question_payload_test.dart`), ainsi que `code`, `status`, `challenger_score` et
`opponent_score`.

### `POST /challenges/{code}/submit`

Envoi : `{ answers: [{ question_id, answer_id, response_time }] }`.
Lu : `data.your_correct`, `data.your_score`, `data.status`,
`data.challenger_score`, `data.opponent_score`, `data.winner_id`.

Le défi est terminé quand `status` vaut `completed`.

## Campagne

### `GET /v1/game/map`

```
data
├── regions[]            id, name, is_unlocked, is_completed, progress_percent
│   └── cities[]         id, name, image_url, is_unlocked, is_completed, progress_percent
│       └── levels[]     id, name, order, is_unlocked, is_completed, is_boss,
│                        stars (0–3), progress_percent, questions_count, xp_reward
└── current_position
```

`image_url` peut être relatif : l'app le complète avec `API_BASE_URL`.

### `GET /v1/levels/{id}`

Détail du niveau dans `data.level`, ou directement dans `data`, avec
éventuellement `city.name` et `city.image_url`.

### `POST /v1/levels/{id}/start`

Envoi : `{ mode: "level" }`. Lu : `data.id` (identifiant de session) et
`data.questions`.

### `POST /v1/game-sessions/{id}/answer`

Envoi : `{ question_id, answer_id, response_time }` (`answer_id` = `null` si
le temps est écoulé). L'app exige **200**, `success: true` et un booléen
`data.is_correct`. Lu aussi : `data.correct_answer_id`, `data.explanation`.

### `POST /v1/game-sessions/{id}/finish`

Sans corps. Lu : `data.correct_answers`, `data.score`, `data.accuracy`,
`data.xp_earned`, `data.coins_earned`, `data.gems_earned`, `data.rewards`.
