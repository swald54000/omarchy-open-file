# Contenu, fautes de frappe, usage — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Le lanceur trouve un fichier par son contenu, malgré une faute de frappe, et fait remonter les fichiers dont on se sert (version 1.4.0).

**Architecture:** La logique pure (distance d'édition, scores d'usage, fusion des résultats) reste dans `Search.js`, testée sous node. Un nouveau script `index.sh` tient un index SQLite FTS5 dans le cache et y cherche ; il partage le bac à sable de `open-file.sh` par un fichier commun `bac.sh`. `OpenFile.qml` lance la mise à jour de l'index à l'ouverture (détachée) et la recherche de contenu après un court délai de frappe, sans jamais bloquer le filtre par nom.

**Tech Stack:** QML (Quickshell), JavaScript ES5 (`Search.js`), bash, `sqlite3` (FTS5), `pdftotext`, `unzip`, `tesseract`, `bwrap`, node --test.

**Spec:** `docs/superpowers/specs/2026-11-29-contenu-fautes-usage-design.md`

## Global Constraints

- Tolérance : 0 faute sous 4 lettres, 1 pour 4 à 7, 2 à partir de 8 ; insertion, suppression, substitution, inversion de voisines. Résultats tolérés après les exacts.
- Index : `${XDG_CACHE_HOME:-~/.cache}/swald.files/index.db`, dossier 700, fichiers 600. Usage : `${XDG_STATE_HOME:-~/.local/state}/swald.files/usage`, mêmes droits.
- Demi-vie du score d'usage : 30 jours.
- Texte : 1 Mo lu au plus par fichier, binaire ignoré. Images de moins de 20 000 octets non OCRisées. OCR : langues installées parmi `fra`, `eng`.
- Outil manquant = sa part en moins, jamais d'erreur visible ; sans `sqlite3`, comportement de la 1.3.0.
- Extraction PDF, bureautique et OCR dans le bac à sable (`cloisonner` / `borner`), délai 30 s.
- Le filtre par nom ne ralentit pas : le contenu arrive après, en plus.
- Mêmes exclusions que `open-file.sh --list` (l'index part de cette liste).
- Commentaires et identifiants en français, comme le reste ; aucune trace personnelle (`tests/traces.test.mjs`).
- Appels de processus par tableaux d'arguments, jamais par chaîne de shell ; aucune valeur venue d'un nom de fichier ou de la recherche n'est collée dans du SQL.

## Review Focus

1. Nom de fichier avec apostrophe, guillemet, `$`, `%` : indexé et retrouvé, sans erreur SQL (tâche 3).
2. Recherche contenant `"`, `*`, `-`, `AND`, `(` : traitée comme du texte, aucune erreur FTS, aucun résultat forgé (tâche 4).
3. Mise à jour interrompue puis relancée : reprend où elle en était, sans doublon ; deux mises à jour simultanées : la seconde sort tout de suite (tâche 3).
4. Fichier hostile ou énorme : document bureautique « bombe zip », journal texte de 500 Mo, binaire nommé `.txt` : borné, pas de blocage, pas de texte binaire indexé (tâche 3).
5. Fichier supprimé ou modifié depuis l'indexation : pas de ligne fantôme dans le panneau ; l'index se corrige à la mise à jour suivante (tâches 3 et 4).

---

### Task 1: Fautes de frappe sur les noms (`Search.js`)

**Files:** Modify `Search.js` ; Test `tests/search.test.js`

**Interfaces — Produces:**
- `tolerance(mot) -> 0|1|2`
- `distance(a, b, max) -> entier` : distance d'édition avec inversion de voisines (OSA) ; renvoie `max + 1` dès qu'elle dépasse `max`.
- `proche(mot, cle) -> bool` : vrai si un jeton de `cle` (découpée sur ce qui n'est ni lettre ni chiffre), ou le début d'un jeton sur `mot.length - 1` à `mot.length + 1` caractères, est à `tolerance(mot)` au plus de `mot`.
- `filtrer(entrees, recherche, limite[, scores])` : inchangé pour les correspondances exactes. Un mot qu'aucune entrée ne contient (nom ou dossier) est repris par `proche` sur `cleNom` puis `cleDossier` ; une entrée gardée grâce à un mot toléré va dans un quatrième groupe (rang 3).

- [ ] **Tests** (échouent d'abord) :
  - `tolerance('abc') === 0`, `tolerance('fact') === 1`, `tolerance('factures') === 2`.
  - `distance('facture','factrue',2) === 1`, `distance('rapport','raport',2) === 1`, `distance('abc','xyz',1) === 2`.
  - `filtrer(entrees,'raport',10)` → `['rapport.pdf']` ; `filtrer(entrees,'evenemnt',10)` → `['Événement.odt']` ; `filtrer(entrees,'rapp',10)` → `['rapport.pdf']` (exact, pas de tolérance) ; `filtrer(entrees,'xyzw',10).total === 0`.
  - Un exact reste devant : avec `notes.txt` et `motes.txt`, `filtrer(…,'notes')` ne rend que `notes.txt` (le mot existe tel quel, pas de tolérance).
  - Mot court : `filtrer(entrees,'imh',10).total === 0`.
  - Frappe en cours : `filtrer(entrees,'rapor',10)` → `['rapport.pdf']`.
- [ ] Implémenter ; `node --test tests/` vert ; commit.

### Task 2: Classement par usage (`Search.js`, `open-file.sh`)

**Files:** Modify `Search.js`, `open-file.sh` ; Test `tests/search.test.js`, `tests/test_script.sh`

**Interfaces — Produces:**
- Journal d'usage : une ligne `secondes TAB chemin absolu` par ouverture, ajoutée par `open-file.sh --open` (fichier existant seulement, chemin sans tabulation ni saut de ligne). Au-delà de 2000 lignes, seules les 1000 dernières sont gardées.
- `open-file.sh --usage` : écrit le journal sur la sortie (rien s'il n'existe pas).
- `usage(texte, maintenant, maison) -> { "<dossier ~/…>/<nom>": score }` ; score = somme de `0.5^((maintenant - t) / 2592000)` ; lignes mal formées ou hors du dossier personnel ignorées.
- `filtrer(…, scores)` : dans chaque groupe, les entrées qui ont un score passent devant, par score décroissant, puis les autres dans l'ordre de la liste ; les entrées utilisées ne sont pas coupées par `limite` avant le tri. Recherche vide : même règle sur toute la liste.
- `cle(entree) -> "<dossier>/<nom>"`.

- [ ] **Tests node :** `usage` (deux ouvertures récentes > une ; une ouverture d'il y a 30 jours vaut 0,5 ; ligne hors du dossier personnel ignorée) ; `filtrer(entrees,'img',10,{ '~/Pictures/img_ancien.jpg': 2 })` met `img_ancien.jpg` avant `IMG_0042.HEIC` ; recherche vide avec score sur `rapport.pdf` → premier ; un fichier utilisé au-delà de la limite apparaît quand même.
- [ ] **Tests script :** `--open` ajoute une ligne `^[0-9]+\t<chemin>$` ; fichier absent → aucune ligne ; fichier d'usage en 600, dossier en 700 ; `--usage` rend le journal ; 2001 lignes → 1001 après une ouverture.
- [ ] Implémenter ; les deux suites vertes ; commit.

### Task 3: Index du contenu (`bac.sh`, `index.sh --update`)

**Files:** Create `bac.sh`, `index.sh`, `tests/test_index.sh` ; Modify `open-file.sh` (source `bac.sh`, plus de copie de `cloisonner` / `borner`)

**Interfaces — Produces:**
- `bac.sh` (sourcé) : `cloisonner <fichier>`, `borner <commande…>` tels qu'aujourd'hui ; lit `$cache`, `$delai`, `$MAGICK_CONFIGURE_PATH` (ce dernier seulement s'il est défini).
- Base : `fichiers(id INTEGER PRIMARY KEY, nom, dossier, date, taille, fait INTEGER DEFAULT 0, UNIQUE(nom, dossier))` ; `textes` FTS5 `(contenu, tokenize="unicode61 remove_diacritics 2")`, `rowid = fichiers.id` ; `mots` = `fts5vocab(textes, 'row')`. Mode WAL.
- `index.sh --update` :
  1. sort sans rien faire si `sqlite3` manque ou si le verrou `index.lock` (`flock -n`) est pris ;
  2. charge `open-file.sh --list` dans une table temporaire (`.mode ascii`, séparateurs TAB et saut de ligne : aucun guillemet interprété) ;
  3. retire de `fichiers` et `textes` ce qui a disparu ou changé (date ou taille), ajoute les nouveaux avec `fait = 0` ;
  4. pour chaque `fait = 0`, par lots de 200 : extrait le texte dans `$cache/.extraits.$$/<id>`, puis une transaction `INSERT INTO textes(rowid, contenu) VALUES(<id>, CAST(readfile('<chemin du lot>/<id>') AS TEXT))` + `fait = 1`. Seuls l'identifiant numérique et le dossier du lot entrent dans le SQL.
  5. tourne en `nice -n 19` et `ionice -c 3` (s'ils existent), `OMP_THREAD_LIMIT=1`.
- Extraction selon l'extension (texte borné à 1 Mo, repassé par `iconv -f utf-8 -t utf-8 -c`) :
  - `pdf` : `borner pdftotext -q -l 200 <f> -` ;
  - `odt ods odp` : `unzip -p <f> content.xml` ; `docx` : `word/document.xml` ; `xlsx` : `xl/sharedStrings.xml` ; `pptx` : `ppt/slides/slide*.xml` ; sortie bornée à 8 Mo avant retrait des balises (`sed`), dans le bac à sable ;
  - `jpg jpeg png webp tif tiff bmp` d'au moins 20 000 octets : `borner tesseract <f> stdout -l <langues>` ; sans langue `fra` ni `eng`, pas d'OCR ;
  - vidéo, audio, autres images : rien ;
  - tout le reste : les 1 Mo de tête si `grep -Iq .` les dit texte.
  Un fichier sans texte garde `fait = 1` (pas de nouvel essai tant qu'il ne change pas).

- [ ] **Tests** (`tests/test_index.sh`, dossier personnel factice, mêmes aides que `test_script.sh`) :
  - un `.md`, un PDF (fabriqué avec `magick`… ou `soffice`/texte PostScript selon ce qui existe : saut si aucun moyen), un `.odt` fabriqué avec `zip`/`python`‑sans : `printf` + `zip` (saut si `zip` absent), une image de texte (`magick` + `tesseract`, saut si absents) → chacun a une ligne dans `textes` contenant le mot planté ;
  - nom `l'été "à 100%" $x.txt` indexé, base intacte (Review Focus 1) ;
  - binaire nommé `faux.txt` → `fait = 1`, aucun texte ; fichier texte de 3 Mo → 1 Mo au plus indexé ; « bombe » : `.odt` dont `content.xml` fait 50 Mo de zéros → terminé en moins de 30 s, texte borné (Review Focus 4) ;
  - seconde mise à jour sans changement : aucun `fait = 0`, mêmes identifiants ; fichier modifié → texte remplacé ; fichier supprimé → ligne retirée (Review Focus 5) ;
  - `fait` remis à 0 à la main sur deux lignes puis relance → de nouveau 1, pas de doublon dans `textes` ; verrou tenu par un autre processus → sortie immédiate, code 0 (Review Focus 3) ;
  - base en 600 ; `PATH` sans `sqlite3` → code 0, pas de base ;
  - `tests/test_script.sh` toujours vert après l'extraction de `bac.sh`.
- [ ] Implémenter ; commit.

### Task 4: Recherche dans l'index (`index.sh --search`, `Search.js`)

**Files:** Modify `index.sh`, `Search.js` ; Test `tests/test_index.sh`, `tests/search.test.js`

**Interfaces — Produces:**
- `index.sh --search <mot>…` (mots déjà normalisés par `Search.normaliser`) :
  - première ligne : `#` TAB nombre de fichiers `fait = 0` ;
  - puis au plus 50 lignes `nom TAB dossier TAB extrait`, par pertinence (`bm25`) ; extrait = `snippet(textes, 0, '', '', '…', 12)`, tabulations et sauts de ligne remplacés par des espaces ;
  - chaque mot est réduit à ses lettres et chiffres (un mot vide est écarté) puis cherché en préfixe : `"mot"*`, tous exigés ;
  - un mot de tolérance > 0 sans aucun terme en préfixe dans `mots` est remplacé par les 3 termes les plus proches (distance ≤ tolérance, calculée en `awk` sur les termes de longueur voisine ; à distance égale, le plus fréquent), réunis par `OR` ; aucun terme proche → aucun résultat ;
  - pas de base, pas de `sqlite3`, pas de mot utilisable → seulement `#\t0`, code 0.
- `motsContenu(recherche) -> [mots normalisés]` ; vide si aucun mot n'a au moins 3 caractères (pas de recherche de contenu lancée).
- `fusionner(lignesNom, texte, parCle, limite) -> { lignes, restants, ajoutes }` : lit la sortie de `--search` ; ajoute après `lignesNom` les fichiers absents de celles-ci et présents dans `parCle` (objet `cle → entrée`), copiés avec un champ `extrait` ; s'arrête à `limite`.
- `indexer(entrees) -> { cle: entrée }`.

- [ ] **Tests script :** mot planté retrouvé avec extrait ; préfixe (`factu` → `facture`) ; accents et casse (`evenement` trouve « Événement ») ; faute (`factrue` → document contenant « facture ») ; deux mots exigés ; recherches `"`, `a"b*`, `AND`, `-x (`, `'; DROP TABLE fichiers;--` → code 0, base intacte, pas de sortie parasite (Review Focus 2) ; première ligne `#\t0` après indexation complète.
- [ ] **Tests node :** `motsContenu('ab cd') → []`, `motsContenu('La Facture') → ['la','facture']` ; `fusionner` : dédoublonne, ignore un fichier absent de `parCle` (Review Focus 5), respecte `limite`, lit `restants`, ignore les lignes mal formées.
- [ ] Implémenter ; commit.

### Task 5: Panneau (`OpenFile.qml`, `i18n/`)

**Files:** Modify `OpenFile.qml`, `i18n/fr.json`, `i18n/en.json`

**Interfaces — Consumes:** tout ce qui précède.

- [ ] À l'ouverture : lire l'usage (`--usage`, puis `Recherche.usage`), lancer `index.sh --update` détaché une fois la liste lue.
- [ ] `rebuildDisplay` passe les scores à `filtrer` ; puis, si `motsContenu` n'est pas vide, relance un délai de 150 ms qui exécute `index.sh --search` ; à l'arrivée, si la recherche n'a pas changé, `fusionner` et ajout des lignes au modèle sans toucher à la sélection. Une réponse arrivée pour une recherche dépassée est jetée ; une recherche demandée pendant qu'une autre tourne est relancée à la fin (même schéma que `miniature`).
- [ ] Ligne de contenu : seconde ligne = extrait (en italique) au lieu du dossier. Le volet d'aperçu montre toujours le dossier.
- [ ] En-tête : pendant l'indexation, le décompte est suivi de « · indexation : N restants » (`index.pending`, pluriel), d'après la première ligne de `--search`.
- [ ] `activateIndex` inchangé côté QML (l'usage est noté par `--open`).
- [ ] Vérification : `omarchy agent look plugin` si disponible, sinon rechargement du shell et essai réel (recherche par contenu, faute de frappe, fichier ouvert deux fois qui remonte) ; `node --test tests/`, `tests/test_script.sh`, `tests/test_index.sh` verts ; commit.

### Task 6: Documentation, version, fenêtres

**Files:** Modify `README.md`, `README.fr.md`, `manifest.json` (1.4.0, description) ; hors dépôt : `~/.config/hypr/hyprland.lua`

- [ ] README (fr et en) : recherche par contenu, tolérance, usage ; nouveaux prérequis facultatifs (`sqlite`, `poppler`, `unzip`, `tesseract` + `tesseract-data-fra`) ; section « Index » : ce qu'il contient, où il est, droits, mise à jour à l'ouverture et en tâche de fond, comment le supprimer ; retirer « no index to maintain » et « Nothing runs in the background » ; « Remove » cite `~/.local/state/swald.files` ; « Tests » cite `tests/test_index.sh` ; note « fenêtres flottantes d'Omarchy » avec la règle à ajouter.
- [ ] `hyprland.lua` : remplacer la règle Evince par Papers (`tag = "-floating-window"`) et Omaview (`tile = true`) ; recharger ; ouvrir un PDF et une image, vérifier `floating: false` avec `hyprctl clients -j`.
- [ ] Commit « Version 1.4.0 » ; proposer l'installation de `tesseract-data-fra`.
