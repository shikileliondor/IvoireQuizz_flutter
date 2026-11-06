import 'package:flutter/material.dart';

/// Un point de l'aide : un titre court et son explication.
class HelpItem {
  const HelpItem(this.title, this.text);

  final String title;
  final String text;
}

/// Une rubrique de l'aide, affichée repliée dans l'écran d'aide.
class HelpSection {
  const HelpSection({
    required this.title,
    required this.icon,
    required this.summary,
    required this.items,
  });

  final String title;
  final IconData icon;

  /// Une phrase affichée sous le titre, même rubrique repliée.
  final String summary;
  final List<HelpItem> items;
}

/// Les étapes de « L'essentiel », en tête de l'écran d'aide.
const List<String> helpQuickStart = <String>[
  'Choisis un mode de jeu sur l’accueil.',
  'Réponds avant la fin du minuteur : plus tu es rapide, plus tu marques.',
  'Bloqué ? Dépense tes pièces pour un indice ou pour passer.',
  'Avance en Campagne, défie tes amis et grimpe au classement.',
];

/// Aide complète du jeu. Le texte décrit ce que l'app affiche réellement :
/// le mettre à jour quand un écran ou une règle change.
const List<HelpSection> helpSections = <HelpSection>[
  HelpSection(
    title: 'Le principe',
    icon: Icons.flag_rounded,
    summary: 'Un quiz pour découvrir la Côte d’Ivoire en jouant.',
    items: <HelpItem>[
      HelpItem(
        'Le jeu',
        'IvoireQuizz te pose des questions sur la Côte d’Ivoire : histoire, '
            'géographie, culture, personnalités, entreprises… Réponds juste et '
            'vite pour marquer des points, gagner des pièces et grimper au '
            'classement.',
      ),
      HelpItem(
        'Une partie',
        'Une série de questions à choix multiple. Pour chacune, tu as un '
            'temps limité pour toucher la bonne réponse parmi les options '
            'proposées.',
      ),
      HelpItem(
        'Les onglets',
        'Accueil pour jouer, Classement pour te comparer aux autres, Amis '
            'pour ajouter et défier tes proches, Profil pour tes statistiques, '
            'tes réglages et cette aide.',
      ),
      HelpItem(
        'Ta progression',
        'Tes parties, ton score et ta progression sont liés à ton compte. '
            'Connecte-toi avec le même e-mail ou le même compte Google pour '
            'tout retrouver sur un autre téléphone.',
      ),
    ],
  ),
  HelpSection(
    title: 'Les modes de jeu',
    icon: Icons.sports_esports_rounded,
    summary: 'Catégorie, Chrono, Questions du jour, Logos, Campagne et défis.',
    items: <HelpItem>[
      HelpItem(
        'Par catégorie',
        'Sur l’accueil, choisis un thème dans « Choisir une catégorie » '
            '(« Voir tout » affiche la liste complète). Un écran de '
            'présentation s’ouvre : touche « Lancer la partie ».',
      ),
      HelpItem(
        'Mode Chrono',
        'Des questions de tous les thèmes, contre la montre. Le temps par '
            'question est fixé par le jeu et reste le même pendant toute la '
            'partie. Sélectionne « Mode Chrono » sur l’accueil, puis « Lancer '
            'le mode Chrono ».',
      ),
      HelpItem(
        'Questions du jour',
        'La même série pour tous les joueurs, renouvelée chaque jour. Idéal '
            'pour comparer ton score avec celui de tes amis.',
      ),
      HelpItem(
        'Logos',
        'Une catégorie à part : reconnais les entreprises ivoiriennes à partir '
            'de leur logo. Les marques appartiennent à leurs propriétaires ; '
            'une mention légale s’affiche avant de jouer. Cette catégorie '
            'demande une connexion internet.',
      ),
      HelpItem(
        'Campagne',
        'Un voyage à travers la Côte d’Ivoire, région par région, niveau par '
            'niveau. Tout est expliqué dans la rubrique « La Campagne ».',
      ),
      HelpItem(
        'Défi entre amis',
        'Joue exactement les mêmes questions qu’un ami et comparez vos '
            'scores. Voir la rubrique « Amis et défis ».',
      ),
    ],
  ),
  HelpSection(
    title: 'Répondre aux questions',
    icon: Icons.quiz_rounded,
    summary: 'Le minuteur, les réponses et les explications.',
    items: <HelpItem>[
      HelpItem(
        'L’écran de question',
        'En haut : la croix pour quitter, la barre de progression, le '
            'minuteur et ton solde de pièces. Au-dessus de la question : '
            '« Question n sur total » et sa difficulté (Facile, Moyen ou '
            'Difficile).',
      ),
      HelpItem(
        'Le minuteur',
        'Tu as en général 20 secondes par question ; le jeu peut fixer une '
            'autre durée, notamment en Mode Chrono et en Campagne. Le minuteur '
            'passe au rouge dans les 5 dernières secondes.',
      ),
      HelpItem(
        'Répondre',
        'Touche une option : ta réponse est définitive. La bonne réponse '
            'apparaît en vert, une erreur en rouge, avec une explication quand '
            'elle est disponible. La question suivante arrive toute seule '
            '2 secondes plus tard.',
      ),
      HelpItem(
        'Temps écoulé',
        'Sans réponse à la fin du minuteur, la question compte comme ratée et '
            'ne rapporte aucun point.',
      ),
      HelpItem(
        'Quitter',
        'Touche la croix en haut à gauche. Une partie par catégorie, Chrono '
            'ou du jour peut être reprise plus tard depuis l’accueil (voir '
            '« Reprendre une partie et jouer hors ligne »).',
      ),
    ],
  ),
  HelpSection(
    title: 'Points, étoiles et résultat',
    icon: Icons.emoji_events_rounded,
    summary:
        'Comment ton score est calculé et ce que veulent dire les étoiles.',
    items: <HelpItem>[
      HelpItem(
        'Marquer des points',
        'Chaque bonne réponse rapporte des points, et un bonus rapidité '
            's’ajoute : plus tu réponds vite, plus il est élevé. Une erreur, '
            'une question passée ou un temps écoulé ne rapporte rien.',
      ),
      HelpItem(
        'L’écran de résultat',
        'Tu y vois tes bonnes réponses, tes points (score de base et bonus '
            'rapidité) et les récompenses gagnées (XP, pièces) quand la partie '
            'en rapporte. « Détail des réponses » reprend chaque question avec '
            'ta réponse, la bonne réponse et l’explication.',
      ),
      HelpItem(
        'Les étoiles',
        'PARFAIT ! : tout est juste, 3 étoiles. VICTOIRE ! : au moins 70 % '
            'de bonnes réponses, 2 étoiles (3 dès 90 %). PAS MAL ! : au moins '
            '40 %, 1 étoile. DOMMAGE… : moins de 40 %, aucune étoile.',
      ),
      HelpItem(
        'Rejouer',
        '« Rejouer » relance le même mode et la même catégorie (ou rouvre la '
            'carte en Campagne). « Retour à l’accueil » te ramène au menu.',
      ),
    ],
  ),
  HelpSection(
    title: 'Pièces et aides',
    icon: Icons.lightbulb_rounded,
    summary: 'Gagne des pièces et utilise-les pour un indice ou pour passer.',
    items: <HelpItem>[
      HelpItem(
        'Les pièces',
        'Tu en gagnes en terminant des parties, selon tes résultats. Ton '
            'solde s’affiche en haut de l’écran pendant une partie en ligne.',
      ),
      HelpItem(
        'Indice',
        'Le bouton ampoule, sous la question, affiche un indice pour '
            't’orienter. Le minuteur peut se mettre en pause le temps de le '
            'lire.',
      ),
      HelpItem(
        'Passer',
        'Le bouton « Passer » ouvre directement la question suivante. La '
            'question passée vaut 0 point, mais tu ne perds pas de temps '
            'dessus.',
      ),
      HelpItem(
        'Le prix',
        'Le prix en pièces est écrit sur chaque bouton. Chaque aide '
            's’utilise une fois par question, et ton solde est mis à jour '
            'aussitôt.',
      ),
      HelpItem(
        'Bouton grisé',
        'Une aide est indisponible si tu n’as pas assez de pièces, si tu l’as '
            'déjà utilisée sur cette question, si tu as déjà répondu, si le '
            'temps est écoulé ou si la partie se joue hors ligne. Certaines '
            'parties ne proposent aucune aide.',
      ),
    ],
  ),
  HelpSection(
    title: 'La Campagne',
    icon: Icons.map_rounded,
    summary: 'Régions, villes, niveaux et Boss à débloquer dans l’ordre.',
    items: <HelpItem>[
      HelpItem(
        'La carte',
        'Sur l’accueil, touche « Mode Campagne ». Chaque région contient des '
            'villes, et chaque ville une suite de niveaux. Un anneau indique ta '
            'progression en pourcentage.',
      ),
      HelpItem(
        'Les états',
        'Cadenas : verrouillé, pas encore accessible. Drapeau : accessible, '
            'prêt à jouer. Coche : terminé. Couronne : niveau Boss.',
      ),
      HelpItem(
        'Lancer un niveau',
        'Touche un niveau accessible pour voir sa fiche : nombre de '
            'questions, XP à gagner, étoiles déjà obtenues et progression. '
            'Touche « Je suis prêt ! » pour commencer.',
      ),
      HelpItem(
        'Débloquer la suite',
        'Réussis un niveau pour débloquer le suivant, puis la ville et la '
            'région suivantes. Le Boss conclut une région : bats-le pour '
            'avancer.',
      ),
      HelpItem(
        'Rejouer un niveau',
        'Tu peux rejouer un niveau terminé pour améliorer ton score et tes '
            'étoiles.',
      ),
      HelpItem(
        'Connexion obligatoire',
        'En Campagne, chaque réponse est vérifiée par le serveur : il faut '
            'une connexion internet, et une partie quittée ne peut pas être '
            'reprise.',
      ),
    ],
  ),
  HelpSection(
    title: 'Amis et défis',
    icon: Icons.group_rounded,
    summary: 'Ajoute tes amis avec leur code et défie-les.',
    items: <HelpItem>[
      HelpItem(
        'Ton code ami',
        'Chaque joueur a un code unique, affiché dans ton profil. Touche-le '
            'pour le copier.',
      ),
      HelpItem(
        'Ajouter un ami',
        'Onglet Amis → « Ajouter », puis saisis le code de ton ami. Il reçoit '
            'une demande qu’il peut accepter ou refuser. Les demandes que tu '
            'reçois apparaissent au même endroit.',
      ),
      HelpItem(
        'Lancer un défi',
        'Dans ta liste d’amis, touche le bouton de défi à côté de son nom. Un '
            'code défi de 8 caractères est copié et ta partie démarre '
            'aussitôt : envoie ce code à ton ami.',
      ),
      HelpItem(
        'Relever un défi',
        'Onglet Amis → « Code défi », colle le code reçu puis touche « Jouer ». '
            'Vous avez exactement les mêmes questions.',
      ),
      HelpItem(
        'Qui gagne ?',
        'Le vainqueur est connu quand les deux joueurs ont joué. L’écran de '
            'résultat se met à jour tout seul en attendant ton adversaire.',
      ),
      HelpItem(
        'Inviter de nouveaux joueurs',
        'Profil → « Partager le jeu » prépare un message avec ton code ami, à '
            'envoyer par WhatsApp ou une autre application.',
      ),
    ],
  ),
  HelpSection(
    title: 'Le classement',
    icon: Icons.leaderboard_rounded,
    summary: 'Général, cette semaine et entre amis.',
    items: <HelpItem>[
      HelpItem(
        'Général',
        'Tous les joueurs, classés selon leur meilleur score en Campagne.',
      ),
      HelpItem(
        'Cette semaine',
        'Les points gagnés pendant la semaine en cours ; la période est '
            'indiquée en haut. Chaque nouvelle semaine repart de zéro.',
      ),
      HelpItem(
        'Amis',
        'Toi et tes amis uniquement. Ajoute des amis pour remplir cet onglet.',
      ),
      HelpItem(
        'Ta place',
        'Ta ligne est mise en avant et ton rang s’affiche en haut de l’écran. '
            '« Charger plus de joueurs » affiche la suite de la liste. Les '
            'parties jouées hors ligne ne comptent pas.',
      ),
    ],
  ),
  HelpSection(
    title: 'Reprendre une partie et jouer hors ligne',
    icon: Icons.wifi_off_rounded,
    summary: 'Ce qui se passe quand tu quittes ou perds la connexion.',
    items: <HelpItem>[
      HelpItem(
        'Reprendre ma partie',
        'Ta partie est sauvegardée après chaque réponse. Si tu quittes ou si '
            'l’app se ferme, « Reprendre ma partie » apparaît sur l’accueil et '
            'te ramène à la question où tu t’étais arrêté. Non disponible pour '
            'la Campagne, les défis et les parties hors ligne.',
      ),
      HelpItem(
        'Sans connexion',
        'Si les questions ne peuvent pas être chargées, le jeu reprend la '
            'dernière série déjà téléchargée pour ce mode et cette catégorie. '
            'Le score est calculé sur ton téléphone (100 points par bonne '
            'réponse) et n’est pas compté au classement. Les aides et les logos '
            'ne sont pas disponibles hors ligne.',
      ),
      HelpItem(
        'Si l’envoi échoue',
        'Si la fin de partie ne peut pas être enregistrée, un message '
            's’affiche avec « Réessayer la fin de partie ». Ta partie reste '
            'sauvegardée : réessaie quand la connexion revient.',
      ),
    ],
  ),
  HelpSection(
    title: 'Ton profil et tes réglages',
    icon: Icons.person_rounded,
    summary: 'Pseudo, statistiques, son, accessibilité et compte.',
    items: <HelpItem>[
      HelpItem(
        'Pseudo',
        'Touche le crayon à côté de ton nom. De 3 à 15 caractères : lettres, '
            'chiffres, _ ou -, sans espace.',
      ),
      HelpItem(
        'Statistiques',
        'Parties jouées, meilleur score, taux de réussite et score total. '
            '« Ma progression » regroupe l’historique de tes parties, tes '
            'badges et objectifs, et ta réussite par catégorie.',
      ),
      HelpItem(
        'Son',
        'Active ou coupe séparément la musique et les effets sonores. Tes '
            'choix sont conservés.',
      ),
      HelpItem(
        'Accessibilité',
        'Agrandis le texte, renforce les contrastes ou réduis les animations '
            '(les confettis et les mouvements disparaissent).',
      ),
      HelpItem(
        'Mon compte',
        'Ton adresse e-mail (masquée par défaut), ton code ami et la '
            'suppression du compte.',
      ),
      HelpItem(
        'Déconnexion',
        '« Se déconnecter », en bas du profil. Ta progression reste '
            'enregistrée sur ton compte.',
      ),
    ],
  ),
];

/// Questions fréquentes, affichées après les rubriques.
const List<HelpItem> helpFaq = <HelpItem>[
  HelpItem(
    'Je n’ai pas reçu de points pour ma partie.',
    'La partie s’est peut-être jouée hors ligne : l’écran de résultat '
        'l’indique, et elle n’est alors pas comptée. Si l’envoi a échoué, '
        'touche « Réessayer la fin de partie ».',
  ),
  HelpItem(
    'Pourquoi ce niveau est-il verrouillé ?',
    'Les niveaux de la Campagne se débloquent dans l’ordre : termine d’abord '
        'le niveau précédent. Touche « Actualiser » en haut de la carte pour '
        'la mettre à jour.',
  ),
  HelpItem(
    'Mes boutons Indice et Passer sont grisés.',
    'Il te manque peut-être des pièces, ou l’aide a déjà servi sur cette '
        'question. Les aides sont aussi indisponibles une fois la réponse '
        'donnée, quand le temps est écoulé et hors ligne.',
  ),
  HelpItem(
    'Mon ami n’arrive pas à rejoindre mon défi.',
    'Il doit saisir le code défi (8 caractères) dans « Code défi », pas ton '
        'code ami.',
  ),
  HelpItem(
    'Je change de téléphone : je perds ma progression ?',
    'Non. Connecte-toi sur le nouveau téléphone avec le même e-mail ou le '
        'même compte Google.',
  ),
  HelpItem(
    'Comment supprimer mon compte ?',
    'Profil → « Mon compte » → « Supprimer mon compte ». La suppression est '
        'définitive.',
  ),
];
