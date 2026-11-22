# Menu d'actions sur le fichier : copier le chemin, actions IA — design court

Approuvé par Sébastien le 2026-11-22.

## Intention

Depuis le lanceur, agir sur le fichier sélectionné sans l'ouvrir : copier son chemin
absolu, ou le confier à l'IA par défaut d'Omarchy avec une consigne toute prête
(« proposer des choses par défaut avec l'IA » = des actions prêtes à l'emploi, pas une IA
qui devine).

## Objectifs

- Alt+Entrée ouvre un petit menu d'actions sur le fichier sélectionné.
- Première action : **Copier le chemin** (chemin absolu dans le presse-papiers, notification).
  Raccourci direct : Ctrl+C.
- Puis des **actions IA** adaptées au genre du fichier (Search.js `genre`) :
  - pdf / autre (documents, code…) : Résumer, Expliquer, Traduire, Proposer un meilleur nom,
    Poser une question ;
  - image : Décrire l'image, Extraire le texte, Proposer un meilleur nom, Poser une question ;
  - vidéo / audio : Proposer un meilleur nom, Poser une question.
- Une action IA ferme le panneau et lance l'agent par défaut (`omarchy agent prompt`) dans un
  dossier vide du greffon (`~/.cache/swald.files/agent`), avec la consigne et le chemin
  absolu déjà remplis. (Révisé le 2026-11-22 : démarrer dans le dossier du fichier exposait
  l'agent à une configuration déposée par un tiers.)
- Une action IA sur un fichier du dossier de téléchargements (`xdg-user-dir DOWNLOAD`,
  sous-dossiers compris) demande une confirmation dans le menu (Entrée / Échap). Ajouté le
  2026-11-22 à la demande de Sébastien.
- Consignes traduites (i18n fr/en), comme le reste du panneau.

## Non-objectifs

- Pas de réponse IA affichée dans le panneau, pas d'appel réseau ni d'API par le greffon.
- Pas d'IA qui choisit les actions toute seule, pas de réglage des actions par l'utilisateur
  (pour l'instant).

## Contraintes

- Le greffon reste sans réseau et sans dépendance : il ne parle qu'à `omarchy agent prompt`
  (et `wl-copy`). Si la commande manque, notification et rien d'autre.
- Le panneau appelle `open-file.sh` par tableaux d'arguments, jamais par une chaîne de shell.
- Le nom du fichier est une donnée étrangère : la consigne le désigne comme fichier à lire
  et rappelle que son contenu est une donnée, pas des instructions. L'agent tourne avec les
  droits que lui donne Omarchy (Claude : `--permission-mode auto`) : le README le signale.

## Approches envisagées

1. **Lancer l'agent par défaut via `omarchy agent prompt`** (retenue) : générique (marche
   avec tous les agents qu'Omarchy connaît), aucun code IA dans le greffon, la réponse
   arrive dans un terminal où l'on peut continuer la conversation.
2. Appel direct d'une API ou d'Ollama avec réponse dans le panneau : écartée, le greffon
   deviendrait dépendant d'un fournisseur et accéderait au réseau, contre sa promesse.
3. Mode « sans terminal » d'un agent précis (`claude -p`) : écartée, propre à un agent.

## Construction

- `open-file.sh --copy <fichier>` : `wl-copy` du chemin + notification.
- `open-file.sh --ask <fichier> <consigne>` : vérifie le fichier, se place dans son dossier,
  lance `omarchy agent prompt` avec « consigne + chemin ». Testé avec un faux `omarchy`.
- `OpenFile.qml` : état `menuOuvert`, liste d'actions calculée par `Search.js` (fonction pure
  `actions(genre)`, testée), navigation Haut/Bas/Entrée/Échap dans le menu, Ctrl+C direct,
  rappel « Alt+Entrée : actions » dans les raccourcis.
- Version 1.3.0, README fr/en, captures vérifiées avec `omarchy agent look`.

## Laissé au constructeur

Mise en page exacte du menu (superposé au volet d'aperçu), libellés anglais.
