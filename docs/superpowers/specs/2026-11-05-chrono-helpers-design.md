# Mode Chrono et aides payantes

## Intention

Remplacer le mode Mixte proposé aux nouvelles parties par Chrono et exposer les aides serveur (indice et passage) dans toute partie disposant d'une session active, sans faire confiance au client pour les prix ou le solde.

## Approche

Le frontend conserve `QuizScreen` comme orchestrateur et ajoute des modèles purs pour normaliser les variantes de réponses API, décider de l'état des aides et calculer la pause du compteur. Les appels d'aide réutilisent `ApiConfig.createDio`, n'envoient aucun corps financier, bloquent les doubles clics et appliquent exclusivement le solde renvoyé. `mixed` reste accepté lors de la lecture/reprise de données historiques mais n'est plus proposé pour une nouvelle partie.

## Contraintes

- La durée vient de `seconds_per_question`, avec compatibilité `time_limit` pour les anciens payloads.
- Une réponse est impossible à zéro seconde.
- Une aide n'est active que si elle est disponible, inutilisée, abordable et qu'aucune requête n'est en cours.
- Les erreurs 401, 409, 422 et 429 produisent un message métier et rétablissent l'interface.
- Le passage ouvre immédiatement la question suivante et vaut zéro point.

