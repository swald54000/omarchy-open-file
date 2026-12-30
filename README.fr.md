# Ouvrir un fichier — un lanceur qui part du document, pour Omarchy

Un panneau de recherche pour [Omarchy](https://omarchy.org) qui part du document plutôt
que de l'application : tapez quelques lettres du nom d'un fichier, ou un mot qu'il contient,
regardez l'aperçu,
appuyez sur Entrée, et le fichier s'ouvre dans son application par défaut. Ctrl+Entrée
ouvre à la place son dossier dans Files.

![Le panneau : résultats à gauche, aperçu à droite](preview.png)

## Ce qu'il fait

- Cherche parmi **tous les fichiers du dossier personnel**, par leur nom, à chaque frappe.
  La liste est lue à l'ouverture du panneau et filtrée en mémoire : aucune limite de
  nombre.
- Cherche aussi **dans les fichiers** : texte et code, PDF, documents bureautiques (ODF et
  OOXML), texte des images et des PDF numérisés (OCR). Les fichiers trouvés par leur contenu viennent après
  ceux trouvés par leur nom, avec le passage sur la seconde ligne. Voir
  [Index du contenu](#index-du-contenu).
- **Pardonne les fautes de frappe** : un mot introuvable tel quel est repris avec une faute
  permise (4 à 7 lettres) ou deux (8 lettres et plus), dans les noms comme dans les
  contenus : `factrue` trouve `facture.pdf`.
- **Retient ce qui sert** : les fichiers ouverts depuis le panneau passent devant dans leur
  groupe, d'autant plus haut qu'ils sont ouverts souvent et récemment (une ouverture perd
  la moitié de son poids tous les 30 jours).
- Classement : les noms qui **commencent par** le texte tapé, puis ceux qui le
  contiennent, puis les fichiers trouvés par leur contenu, puis ceux dont seul le dossier
  répond, puis ceux trouvés
  malgré une faute de frappe ; dans chaque groupe, les fichiers utilisés d'abord, puis du
  plus récent au plus ancien.
- Ni la casse ni les accents ne comptent (`evenement` trouve `Événement.odt`). Plusieurs
  mots resserrent la recherche et peuvent viser le dossier (`img downloads`).
- Sans recherche, il liste les fichiers utilisés, puis ceux modifiés le plus récemment.
- **Filtre** par type ou par date, dans les noms comme dans les contenus.
- Volet d'aperçu :
  - images, **HEIC, AVIF et JPEG XL compris**, en miniature ;
  - première page des PDF ;
  - vidéos lues sans le son, en boucle ;
  - fichiers audio joués (pré-écoute), avec position et durée ;
  - fichiers Markdown : leurs premières lignes, mises en forme (titres, listes, emphase) ;
  - tout fichier : nom, taille, date et dossier.
- Une vidéo ou un morceau ne démarre que sur Tab, et s'arrête dès qu'on appuie de nouveau
  sur Tab, qu'on passe à autre chose ou qu'on ferme le panneau.
- Suit le thème d'Omarchy (couleurs du menu) et sa langue (anglais et français fournis).

## Touches

| Touche | Action |
|--------|--------|
| lettres | filtrer |
| Haut / Bas, Page préc. / Page suiv. | parcourir la liste |
| Entrée, ou un clic | ouvrir le fichier |
| Ctrl+Entrée ou Maj+Entrée | ouvrir plutôt le dossier du fichier dans Files |
| Tab | lire ou arrêter la vidéo ou le morceau sélectionné |
| Gauche / Droite, ou un clic | choisir un filtre : tout, PDF, Markdown, bureautique, images, sons et vidéos, 7 derniers jours |
| Ctrl+P, ou un clic sur l'aperçu | voir le PDF ou l'image en grand ; Gauche / Droite tournent les pages |
| F2 | renommer le fichier (l'extension est gardée) |
| Ctrl+D | déplacer le fichier : quelques lettres du dossier, puis Entrée |
| Suppr | mettre le fichier à la corbeille |
| Ctrl+Z | annuler la dernière de ces trois actions, puis les précédentes |
| Alt+Entrée | toutes les actions sur le fichier, IA comprise |
| Ctrl+C | copier le chemin absolu du fichier |
| Retour arrière, Ctrl+Retour arrière, Ctrl+U | corriger la recherche |
| Échap | effacer la recherche, puis le filtre, puis fermer |

## Renommer, déplacer, jeter

Ces actions n'écrasent jamais un fichier existant : si le nom est déjà pris, l'action est
refusée et le fichier ne bouge pas. Rien n'est effacé définitivement : Suppr passe par la
corbeille du système (`gio trash`). Ctrl+Z remonte jusqu'aux 20 dernières actions, tant que le
shell n'a pas redémarré ; ensuite, un fichier jeté se récupère dans la corbeille.
Le déplacement propose les dossiers existants, sauf les dossiers ignorés (voir Réglages).

## Actions et IA

Alt+Entrée ouvre un menu d'actions sur le fichier sélectionné. Les quatre premières
portent sur le fichier : copier son chemin, le renommer, le déplacer, le jeter. Les autres confient le fichier à l'agent IA par défaut d'Omarchy
(`omarchy default agent`) avec une consigne toute prête, adaptée au fichier : résumer,
expliquer, traduire ou renommer un document, décrire une image ou en extraire le texte, ou
simplement poser une question. L'agent s'ouvre dans un terminal, où la conversation peut
continuer.

Le greffon lui-même n'envoie rien nulle part : il lance seulement `omarchy agent prompt`.
L'agent tourne ensuite avec les droits qu'Omarchy lui donne (Claude, par exemple, en mode
de permissions automatique) : il peut donc agir sur vos fichiers. La consigne lui demande
de traiter le contenu du fichier comme une donnée et non comme des instructions, mais un
fichier d'origine inconnue peut quand même essayer de l'orienter : gardez un œil sur ce
qu'il fait. Deux garde-fous réduisent ce risque :

- l'agent démarre dans un dossier vide propre au greffon (`~/.cache/swald.files/agent`),
  jamais dans celui du fichier, qui peut contenir la configuration d'un autre agent
  (`CLAUDE.md`, `AGENTS.md`, `.claude/settings.json` et ses commandes automatiques…) ;
- une action IA sur un fichier de votre dossier de téléchargements (celui que donne
  `xdg-user-dir DOWNLOAD`, sous-dossiers compris) demande d'abord une confirmation. Copier
  un chemin, renommer, déplacer ou jeter n'en demande jamais.

## Prérequis

- Omarchy avec le shell fondé sur Quickshell (Quattro).
- `coreutils` 9.5 ou plus récent pour renommer et déplacer, `glib2` (`gio`) pour la corbeille.
- `wl-clipboard` (`wl-copy`) pour copier un chemin, et un agent IA par défaut pour les
  actions IA.
- Pour les aperçus, tout est facultatif — un outil absent, c'est seulement une miniature
  en moins :
  - `libvips` (`vipsthumbnail`) ou `imagemagick` pour les images, et `libheif` pour
    HEIC/AVIF (le JPEG XL demande `imagemagick`) ;
  - `librsvg` (`rsvg-convert`) pour les SVG ;
  - `poppler` (`pdftoppm`) pour les PDF ;
  - `ffmpegthumbnailer` pour les miniatures de vidéos ;
  - `bubblewrap` (`bwrap`) pour enfermer les outils de miniature ;
  - `qt6-multimedia` et `qt6-multimedia-ffmpeg` pour lire vidéos et sons dans le panneau.
- Pour la recherche dans les fichiers, tout est facultatif aussi — un outil absent, c'est
  seulement un genre de fichier qui n'est pas lu :
  - `sqlite` (`sqlite3`, avec FTS5) pour l'index lui-même : sans lui, la recherche se fait
    par nom seulement ;
  - `poppler` (`pdftotext`) pour les PDF ;
  - `unzip` pour les documents bureautiques ;
  - `tesseract` et un paquet de langue (`tesseract-data-fra`, `tesseract-data-eng`) pour
    le texte des images.

## Installation

```sh
omarchy plugin add https://github.com/swald54000/omarchy-open-file.git --enable
```

Le greffon est un panneau plein écran, pas un widget de barre : donnez-lui une touche.
Dans `~/.config/hypr/bindings.lua` :

```lua
o.bind("SUPER + ALT + SPACE", "Open file", "omarchy-shell shell toggle swald.files '{}'")
```

Utilisez `o.rebind` à la place de `o.bind` si la touche est déjà prise.

Pour ouvrir le panneau avec une recherche déjà saisie, passez-la dans l'appel :
`omarchy-shell shell toggle swald.files '{"recherche": "facture"}'`.

### Les fichiers ouverts flottent

Omarchy fait flotter par défaut les fenêtres de Papers (PDF) et d'Omaview (images, vidéos,
sons). Pour qu'elles se rangent en tuile parmi les fenêtres déjà là (et occupent l'écran
sur un espace de travail vide), ajoutez à `~/.config/hypr/hyprland.lua` :

```lua
o.window("org.gnome.Papers", { tag = "-floating-window" })
o.window("omaview", { tile = true })
```

### Flou derrière le panneau

Le panneau est légèrement transparent. Pour que Hyprland floute le bureau derrière lui,
ajoutez à `~/.config/hypr/looknfeel.lua` (le flou doit être actif dans Hyprland) :

```lua
hl.layer_rule({ match = { namespace = "^open-file$" }, blur = true, ignore_alpha = 0.6 })
```

## Réglages

Les dossiers cachés et ceux nommés `node_modules`, `target`, `__pycache__`, `build`,
`dist` et `venv` sont ignorés. Pour en ignorer d'autres, listez des chemins relatifs au
dossier personnel, un par ligne, dans `~/.config/swald.files/exclude` :

```
# gros dossiers sans rien à ouvrir
Games
Sources/linux
```

Les miniatures sont gardées dans `~/.cache/swald.files`, lisibles par vous seul, et
supprimées après 30 jours.

Les aperçus sont faits sur des fichiers de toute origine dès qu'une ligne est sélectionnée :
les outils d'image sont donc bridés. ImageMagick suit `magick/policy.xml` (formats d'image
attendus seulement, aucun programme externe comme Ghostscript) et libvips tourne sans ses
décodeurs peu sûrs. Si `bwrap` est installé, chaque outil de miniature tourne en plus dans
un bac à sable : pas de réseau, et du dossier personnel seulement le fichier aperçu (en
lecture) et le cache des miniatures. Sans lui, les outils tournent sans bac à sable. La
vidéo et l'audio sont lus par le shell lui-même, hors de tout bac à sable : c'est pourquoi
rien n'est lu avant un appui sur Tab.

L'aperçu d'un fichier Markdown est dessiné par le shell lui-même : le texte est donc
désamorcé avant. Aucune balise HTML ni aucune image incluse n'y survit (un caractère
invisible est glissé après chaque `<` et dans `![`), si bien que rien n'est chargé, ni sur
la machine ni sur le réseau ; les liens ne sont pas actifs. Seuls les 64 premiers ko et
80 lignes sont lus.

## Index du contenu

Pour chercher dans les fichiers, le greffon garde le texte de vos documents dans une base
SQLite, `~/.cache/swald.files/index/index.db`, lisible par vous seul. Elle ne quitte jamais
la machine.

- Elle est mise à jour à chaque ouverture du panneau, en tâche de fond et à la priorité la
  plus basse : seuls les fichiers nouveaux ou modifiés sont lus, les fichiers supprimés
  sont retirés. La mise à jour peut finir après la fermeture du panneau ; il n'y a ni
  démon ni surveillance de vos fichiers. Tant qu'elle tourne, le panneau affiche le nombre
  de fichiers restants.
- La première mise à jour lit tout une fois : quelques minutes pour le texte, les PDF et
  les documents bureautiques, puis les images une à une (OCR, quelques minutes pour
  quelques centaines d'images). La recherche fonctionne pendant ce temps, sur ce qui est
  déjà lu, fichiers les plus récents d'abord.
- Ce qui est lu : le premier méga-octet des fichiers texte, les PDF (3 000 pages et
  8 Mo de texte au plus), les documents ODF et OOXML, et les images de 20 ko et plus (JPEG, PNG, WebP, TIFF,
  BMP) en français et en anglais quand les paquets de langue sont installés. Installer un
  paquet plus tard fait relire les images et les PDF.
- Un PDF numérisé n'a pas de texte : ses pages sans texte sont lues par OCR, 100 par fichier
  au plus, après tous les autres documents. Comptez une à trois secondes par page.
- Chaque mot doit figurer dans le texte ou dans le chemin du fichier, et un au moins dans le
  texte : `durand remise` trouve le mot « remise » dans un devis du dossier Durand. Les 200
  meilleures réponses sont données. Les langues écrites sans espaces ne sont pas découpées
  en mots.
- Les mêmes dossiers sont ignorés que pour la liste (dossiers cachés, `node_modules`…,
  votre fichier `exclude`).
- PDF, archives et images sont décodés dans le même bac à sable que les miniatures (pas de
  réseau, seul le fichier lu), avec un délai.
- Pour repartir de zéro, supprimez `~/.cache/swald.files/index` : il est refait à la
  prochaine ouverture.

Les fichiers ouverts depuis le panneau sont notés dans `~/.local/state/swald.files/usage`
(date et chemin, lisible par vous seul), pour le classement. Supprimez-le pour les oublier.

## Désinstallation

```sh
omarchy plugin remove swald.files
```

Supprimez ensuite le raccourci, puis `~/.config/swald.files`, `~/.cache/swald.files`
(miniatures et index du contenu) et `~/.local/state/swald.files` (usage) s'ils existent.

## Fonctionnement

`OpenFile.qml` est le panneau. `Search.js` contient le filtre et le classement (fonctions
pures). `open-file.sh` liste les fichiers avec `find`, fabrique les miniatures et ouvre le
fichier choisi avec `xdg-open`, copie un chemin (`--copy`) et lance l'agent IA par défaut (`--ask`) ; le panneau l'appelle par tableaux d'arguments, jamais par
une chaîne passée à un shell. `index.sh` tient l'index du contenu et y cherche ; `bac.sh`
est le bac à sable commun aux deux scripts. `VideoPreview.qml` et `AudioPreview.qml` sont
chargés à la demande. Hormis une mise à jour de l'index qui se termine, rien ne tourne en
arrière-plan quand le panneau est fermé, le greffon lui-même
n'accède pas au réseau, et aucun privilège élevé n'est nécessaire.

## Tests

```sh
node --test tests/
tests/test_script.sh
tests/test_index.sh
```

## Licence

[MIT](LICENSE)

---

[English version](README.md)
