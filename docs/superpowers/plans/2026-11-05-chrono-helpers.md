# Chrono and Paid Helpers Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ajouter le mode Chrono et les aides Indice/Passer pilotées et tarifées par le serveur.

**Architecture:** Des modèles purs normalisent la configuration de session et rendent les règles testables. `QuizScreen` consomme ces modèles, exécute les requêtes authentifiées et conserve les anciens chemins hors ligne/historiques.

**Tech Stack:** Flutter, Dart, Dio, flutter_test

**Spec:** `docs/superpowers/specs/2026-11-05-chrono-helpers-design.md`

## Global Constraints

- Aucun prix ni solde envoyé au serveur.
- `coins_balance` serveur est l'unique source après achat.
- `mixed` demeure lisible dans l'historique.

## Review Focus

- Payloads API imbriqués ou partiellement absents.
- Expiration de pause pendant une seconde de timer.
- Double clic et changement de question pendant une réponse réseau.
- Solde égal exactement au prix.
- Session absente dans les anciens endpoints.

---

### Task 1: Runtime models and timer rules

**Files:** Create `lib/features/quiz/models/quiz_runtime.dart`; create `test/features/quiz/quiz_runtime_test.dart`.

- [ ] Écrire les tests rouges de durée, configuration, disponibilité et pause.
- [ ] Implémenter les modèles minimaux et rendre les tests verts.

### Task 2: Chrono launch and quiz integration

**Files:** Modify `lib/features/home/screens/home_screen.dart`, `lib/features/quiz/screens/quiz_screen.dart`, `lib/features/quiz/utils/logo_mode.dart`.

- [ ] Écrire les tests rouges du mode Chrono et de compatibilité historique.
- [ ] Remplacer les nouveaux lancements `mixed` par `chrono` et intégrer durée/session/solde.

### Task 3: Helpers API and UI

**Files:** Modify `lib/features/quiz/screens/quiz_screen.dart`; extend runtime tests/widget tests.

- [ ] Tester les règles d'activation, les réponses indice/passage et la protection anti-double clic.
- [ ] Ajouter les actions, erreurs HTTP, pause Chrono et boutons réutilisant le style existant.

### Task 4: Verification

- [ ] Exécuter `flutter test`, `flutter analyze` et `flutter build apk --release`.
- [ ] Examiner le diff final sans modifier les changements utilisateur sans rapport.

