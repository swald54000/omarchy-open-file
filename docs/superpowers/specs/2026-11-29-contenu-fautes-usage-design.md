# Recherche dans le contenu, fautes de frappe, classement par usage — design court

Approuvé par Sébastien le 2026-11-29 (« go » sur le résumé présenté dans la conversation).

## Intention

Faire du lanceur un outil qu'on voudrait acheter : retrouver un document par ce qu'il
contient (« la facture où il y a écrit Enedis »), malgré une faute de frappe, et voir
remonter les fichiers dont on se sert vraiment. Ce sont les trois premiers points de la
liste d'améliorations commerciales du 2026-11-29.

## Objectifs

1. **Contenu.** Chaque mot de la recherche est aussi cherché dans le texte des fichiers.
   Les résultats par nom restent en tête ; viennent ensuite les fichiers trouvés par leur
   contenu, avec un extrait du passage sur la seconde ligne.
   - Sources : fichiers texte (texte, Markdown, code, configuration), PDF (`pdftotext`),
     documents bureautiques ODF et OOXML (dézippage du XML), images par OCR (`tesseract`).
   - Index : base SQLite FTS5 dans `~/.cache/swald.files/index.db`, lisible par
     l'utilisateur seul. Mise à jour à l'ouverture du panneau, en tâche de fond à basse
     priorité, pour les seuls fichiers nouveaux ou modifiés (clé : chemin, date, taille) ;
     les fichiers disparus en sont retirés. L'indexation peut finir après la fermeture
     du panneau ; une seule à la fois (verrou).
   - L'extraction tourne dans le bac à sable des miniatures (bwrap, sans réseau, le seul
     fichier en lecture), avec délai.
2. **Fautes de frappe.** Un mot qui ne correspond à rien tel quel est repris avec une
   tolérance : une faute pour 4 à 7 lettres, deux à partir de 8 (insertion, suppression,
   substitution, inversion de deux lettres voisines). Ces résultats passent après les
   correspondances exactes. Pour le contenu, le mot est corrigé d'après le vocabulaire de
   l'index.
3. **Usage.** Chaque ouverture depuis le panneau (Entrée ou clic) est notée dans
   `~/.local/state/swald.files/usage` (chemin, nombre, dernière ouverture). Le score
   décroît avec le temps (demi-vie : 30 jours). Dans chaque groupe du classement, les
   fichiers utilisés passent devant, par score ; recherche vide : les fichiers utilisés
   d'abord, puis les plus récents.

## Non-objectifs

- Pas de démon ni de surveillance des fichiers : l'index se met à jour quand on ouvre le
  panneau.
- Pas de filtres tapés (`pdf:`, `>10Mo`), pas d'aperçu des textes, pas d'écran de
  réglages : ce sont d'autres points de la liste.
- Pas de recherche sémantique ni d'IA dans la recherche.

## Anti-objectifs

- Le panneau ne doit pas devenir plus lent à s'ouvrir ni à filtrer par nom : le contenu
  arrive en plus, quand il est prêt, sans bloquer la frappe.
- Le texte des documents ne doit jamais quitter la machine ni être lisible par un autre
  utilisateur.

## Contraintes

- Tout outil manquant (`sqlite3`, `pdftotext`, `unzip`, `tesseract`) retire seulement sa
  part : sans `sqlite3`, le greffon se comporte comme en 1.3.0.
- OCR : langues installées parmi `fra` et `eng` ; le français demande `tesseract-data-fra`.
  Images de moins de 20 ko ignorées (icônes).
- Fichiers texte : 1 Mo lu au plus ; contenu binaire ignoré.
- Mêmes exclusions que la liste (dossiers cachés, `node_modules`…, fichier `exclude`).
- Le README ne peut plus dire « aucun index, rien en tâche de fond » : il décrit l'index,
  ce qu'il contient, où il est et comment le supprimer.

## Approches

- **A. Chercher à la volée** (`rg`, `pdftotext` à chaque frappe) : rien à stocker, mais
  trop lent pour les PDF et impossible pour l'OCR. Écartée.
- **B. S'appuyer sur un indexeur existant** (plocate, Recoll, Tracker) : dépendance lourde
  et absente d'Omarchy, plocate n'indexe que les noms. Écartée.
- **C. Index SQLite FTS5 propre au greffon, mis à jour à l'ouverture** : `sqlite3` est déjà
  là, la mise à jour est incrémentale, la requête prend quelques millisecondes. **Retenue.**

Fautes de frappe : distance d'édition calculée dans `Search.js` sur les noms (20 000
fichiers : quelques millisecondes), seulement quand la recherche exacte ne donne rien pour
un mot ; pour le contenu, correction du mot par la table de vocabulaire FTS5.

## Hors greffon : fenêtres flottantes

Omarchy fait flotter Papers (PDF) et Omaview (images, vidéos, sons). Dans la configuration
personnelle de Sébastien (`~/.config/hypr/hyprland.lua`), la règle « PDF en tuile » vise
encore Evince : elle est remplacée par une règle pour Papers et Omaview, en tuile. Le
README signale ce comportement d'Omarchy et la règle à ajouter.

## Laissé au constructeur

- Schéma exact de la base, format du fichier d'usage, formule du score.
- Découpage des fonctions entre `open-file.sh`, `Search.js` et `OpenFile.qml`.
- Présentation de l'extrait et de l'état de l'indexation dans le panneau.
