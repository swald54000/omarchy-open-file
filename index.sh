#!/bin/bash

# Index du contenu des fichiers pour le greffon swald.files : le texte des documents, rangé
# dans une base SQLite (FTS5) du cache, pour retrouver un fichier par ce qu'il contient.
# Appelé par OpenFile.qml, jamais directement par l'utilisateur.
#
#   index.sh --update   met l'index à jour d'après « open-file.sh --list » : retire les
#                       fichiers disparus ou modifiés, lit le texte des nouveaux. Une seule
#                       mise à jour à la fois ; elle peut finir après la fermeture du panneau.
#   index.sh --search <mot>…
#   index.sh --search-in <extensions> <date> <mot>…
#                        la même recherche, parmi les fichiers de ces extensions (séparées par
#                        des virgules ; vide : toutes) modifiés depuis cette date (secondes)
#                       cherche les mots (déjà en minuscules et sans accents) dans le texte
#                       des fichiers. Première ligne : « # TAB fichiers restant à indexer » ;
#                       puis, par pertinence, « nom TAB dossier (~/…) TAB extrait ».
#
# Sans sqlite3, rien n'est fait et rien n'échoue.

set -euo pipefail

ici=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cache="${XDG_CACHE_HOME:-$HOME/.cache}/swald.files"
# Le dossier de l'index est à part dans le cache : le bac à sable des miniatures le masque.
dossier_index="$cache/index"
base="$dossier_index/index.db"
delai=30
# L'OCR d'un document numérisé prend une à deux secondes ; une photo ou un fond d'écran peut
# en prendre trente pour ne rien donner.
delai_ocr=10
octets_texte=1048576
octets_xml=8388608
octets_image=20000
lot=200
lot_images=20
# Les fichiers que l'OCR lit, reconnus à leur nom (condition SQL).
sont_images="(lower(nom) GLOB '*.jpg' OR lower(nom) GLOB '*.jpeg' OR lower(nom) GLOB '*.png'
  OR lower(nom) GLOB '*.webp' OR lower(nom) GLOB '*.tif' OR lower(nom) GLOB '*.tiff'
  OR lower(nom) GLOB '*.bmp')"

# shellcheck source=bac.sh
source "$ici/bac.sh"

# Langues de l'OCR : celles qui sont installées parmi le français et l'anglais (« fra+eng »),
# cherchées à la première image. Vide : pas d'OCR.
langues=""
langues_cherchees=non

chercher_langues() {
  langues_cherchees=oui
  command -v tesseract >/dev/null || return 0
  langues=$(tesseract --list-langs 2>/dev/null | grep -xE 'fra|eng' | paste -sd+ || true)
}

# Texte d'un document bureautique : le XML $2 de l'archive $1, sans ses balises. La sortie
# de unzip est bornée avant tout traitement : une archive de quelques kilo-octets peut en
# contenir des giga-octets.
texte_xml() {
  command -v unzip >/dev/null || return 0
  cloisonner "$1"
  borner unzip -p "$1" "$2" 2>/dev/null | head -c "$octets_xml" |
    sed -e 's/<[^>]*>/ /g' -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&quot;/"/g' -e "s/&apos;/'/g" -e 's/&amp;/\&/g'
}

# Écrit dans $2 le texte du fichier $1, d'après son extension ; $2 reste vide s'il n'y a pas
# de texte à en tirer. Les décodeurs (PDF, archives, OCR) tournent dans le bac à sable.
extraire() {
  local fichier=$1 sortie=$2 nom extension=""
  : >"$sortie"
  [[ -f $fichier && -r $fichier ]] || return 0
  nom=${fichier##*/}
  [[ $nom == *.* ]] && extension=${nom##*.}
  extension=${extension,,}

  case $extension in
    pdf)
      command -v pdftotext >/dev/null || return 0
      cloisonner "$fichier"
      borner pdftotext -q -l 200 "$fichier" - 2>/dev/null | head -c "$octets_texte" >"$sortie"
      ;;
    odt | ods | odp)
      texte_xml "$fichier" content.xml | head -c "$octets_texte" >"$sortie"
      ;;
    docx)
      texte_xml "$fichier" word/document.xml | head -c "$octets_texte" >"$sortie"
      ;;
    xlsx)
      texte_xml "$fichier" xl/sharedStrings.xml | head -c "$octets_texte" >"$sortie"
      ;;
    pptx)
      texte_xml "$fichier" 'ppt/slides/slide*.xml' | head -c "$octets_texte" >"$sortie"
      ;;
    jpg | jpeg | png | webp | tif | tiff | bmp)
      # Les petites images sont des icônes, pas des documents numérisés.
      (($(stat -c %s -- "$fichier") >= octets_image)) || return 0
      [[ $langues_cherchees == oui ]] || chercher_langues
      [[ -n $langues ]] || return 0
      cloisonner "$fichier"
      delai=$delai_ocr borner tesseract "$fichier" stdout -l "$langues" 2>/dev/null | head -c "$octets_texte" >"$sortie"
      ;;
    gif | svg | heic | heif | avif | jxl | ico | xcf | psd | mp4 | mov | mkv | webm | avi | m4v | \
      opus | mp3 | flac | ogg | oga | m4a | aac | wav | wma | mka | \
      zip | gz | xz | zst | bz2 | tar | 7z | rar | iso | img | bin | dll | so | exe | o | a | db | sqlite)
      ;;
    *)
      # Tout le reste est lu tel quel s'il s'agit de texte (aucun octet nul dans le début).
      head -c "$octets_texte" -- "$fichier" >"$sortie"
      LC_ALL=C grep -Iq . "$sortie" || : >"$sortie"
      ;;
  esac
  # Un outil coupé par la borne ou le délai a déjà écrit le début du texte : il est gardé.
  return 0
}

# Chemin absolu d'un dossier noté « ~ » ou « ~/… », comme dans la liste.
absolu() {
  if [[ $1 == "~" ]]; then
    printf '%s' "$HOME"
  else
    printf '%s' "$HOME/${1#\~/}"
  fi
}

mettre_a_jour() {
  local ligne id dossier nom sql extraits

  command -v sqlite3 >/dev/null || return 0

  # L'index contient le texte des documents : il reste fermé aux autres utilisateurs.
  umask 077
  mkdir -p "$dossier_index"
  chmod 700 "$cache" "$dossier_index"

  exec 9>"$dossier_index/verrou"
  flock -n 9 || return 0

  # L'indexation passe après tout le reste : priorité basse, un seul fil pour l'OCR.
  renice -n 19 -p $$ >/dev/null 2>&1 || true
  ionice -c 3 -p $$ >/dev/null 2>&1 || true
  export OMP_THREAD_LIMIT=1

  # Les chemins donnés à sqlite3 sont relatifs à ce dossier : aucun nom venu d'ailleurs
  # n'entre dans le SQL.
  cd "$dossier_index"
  extraits=".extraits"
  rm -rf "$extraits" liste
  trap 'rm -rf "$dossier_index/.extraits" "$dossier_index/liste"' EXIT

  "$ici/open-file.sh" --list >liste
  # Une liste vide (dossier personnel illisible, tout exclu) ne vaut pas « tout a disparu » :
  # l'index est gardé tel quel.
  [[ -s liste ]] || return 0

  # La liste est lue en mode « ascii » : champs séparés par des tabulations, sans guillemets
  # ni échappements, donc sans surprise quel que soit le nom du fichier.
  sqlite3 "$base" >/dev/null <<'SQL'
PRAGMA journal_mode = WAL;
CREATE TABLE IF NOT EXISTS fichiers(
  id INTEGER PRIMARY KEY, nom TEXT NOT NULL, dossier TEXT NOT NULL,
  date INTEGER, taille INTEGER, fait INTEGER NOT NULL DEFAULT 0,
  UNIQUE(nom, dossier));
CREATE VIRTUAL TABLE IF NOT EXISTS textes USING fts5(contenu, tokenize = "unicode61 remove_diacritics 2");
CREATE VIRTUAL TABLE IF NOT EXISTS mots USING fts5vocab(textes, 'row');
CREATE TABLE IF NOT EXISTS reglages(cle TEXT PRIMARY KEY, valeur TEXT);
CREATE TEMP TABLE vus(date INTEGER, taille INTEGER, nom TEXT, dossier TEXT);
.mode ascii
.separator "\t" "\n"
.import liste vus
CREATE INDEX temp.vus_nom ON vus(nom, dossier);
BEGIN;
CREATE TEMP TABLE perdus AS
  SELECT id FROM fichiers f WHERE NOT EXISTS (
    SELECT 1 FROM vus v
    WHERE v.nom = f.nom AND v.dossier = f.dossier AND v.date = f.date AND v.taille = f.taille);
DELETE FROM textes WHERE rowid IN (SELECT id FROM perdus);
DELETE FROM fichiers WHERE id IN (SELECT id FROM perdus);
INSERT OR IGNORE INTO fichiers(nom, dossier, date, taille)
  SELECT nom, dossier, date, taille FROM vus;
COMMIT;
SQL
  rm -f liste
  chmod 600 "$base"

  # Un paquet de langue installé après coup change ce que l'OCR sait lire : les images sont
  # alors relues. (Les langues ne contiennent que des lettres et « + ».)
  chercher_langues
  if [[ $langues =~ ^[a-z+]*$ ]]; then
    sqlite3 "$base" >/dev/null <<SQL
BEGIN;
CREATE TEMP TABLE images AS
  SELECT id FROM fichiers
  WHERE coalesce((SELECT valeur FROM reglages WHERE cle = 'langues'), '') <> '$langues'
    AND $sont_images;
DELETE FROM textes WHERE rowid IN (SELECT id FROM images);
UPDATE fichiers SET fait = 0 WHERE id IN (SELECT id FROM images);
INSERT OR REPLACE INTO reglages(cle, valeur) VALUES('langues', '$langues');
COMMIT;
SQL
  fi

  # Les plus récents d'abord : ce sont ceux qu'on cherche le plus. Les images passent après
  # tout le reste, par petits lots : l'OCR est lent, et le texte des documents ne doit pas
  # l'attendre.
  while :; do
    mapfile -t a_faire < <(sqlite3 -separator $'\t' "$base" \
      "SELECT id, dossier, nom FROM fichiers WHERE fait = 0 AND NOT $sont_images ORDER BY date DESC LIMIT $lot")
    if ((${#a_faire[@]} == 0)); then
      mapfile -t a_faire < <(sqlite3 -separator $'\t' "$base" \
        "SELECT id, dossier, nom FROM fichiers WHERE fait = 0 ORDER BY date DESC LIMIT $lot_images")
    fi
    ((${#a_faire[@]})) || break

    mkdir -p "$extraits"
    sql="BEGIN;"
    for ligne in "${a_faire[@]}"; do
      IFS=$'\t' read -r id dossier nom <<<"$ligne"
      [[ $id =~ ^[0-9]+$ ]] || continue
      extraire "$(absolu "$dossier")/$nom" "$extraits/$id" || true
      # Une reprise après interruption ne doit pas laisser deux textes pour un fichier.
      sql+="DELETE FROM textes WHERE rowid = $id;"
      if [[ -s $extraits/$id ]]; then
        # Les octets qui ne sont pas de l'UTF-8 sont retirés avant d'entrer dans la base.
        iconv -f utf-8 -t utf-8 -c "$extraits/$id" >"$extraits/$id.txt" 2>/dev/null || true
        sql+="INSERT INTO textes(rowid, contenu) VALUES($id, CAST(readfile('$extraits/$id.txt') AS TEXT));"
      fi
      sql+="UPDATE fichiers SET fait = 1 WHERE id = $id;"
    done
    sqlite3 "$base" "$sql COMMIT;" >/dev/null || break
    rm -rf "$extraits"
  done
}

# Nombre de fautes de frappe pardonnées à un mot : comme tolerance dans Search.js.
tolerance() {
  if ((${#1} < 4)); then
    echo 0
  elif ((${#1} < 8)); then
    echo 1
  else
    echo 2
  fi
}

# Jusqu'à trois termes de l'index proches du mot $1 à $2 fautes près, entre guillemets et
# réunis par OR ; rien s'il n'y en a pas. Même règle que ressemble dans Search.js : la
# première lettre est la bonne (ou inversée avec la deuxième), et le mot peut ressembler au
# début d'un terme. À distance égale, le terme présent dans le plus de fichiers l'emporte.
termes_proches() {
  local mot=$1 marge=$2 premiere=${1:0:1} deuxieme=${1:1:1}
  sqlite3 -readonly -separator $'\t' "$base" \
    "SELECT term, doc FROM mots
     WHERE (term GLOB '$premiere*' OR term GLOB '$deuxieme*') AND length(term) >= ${#mot} - $marge" 2>/dev/null |
    awk -F'\t' -v mot="$mot" -v marge="$marge" '
      function min(a, b) { return a < b ? a : b }
      # Distance du mot au début le plus ressemblant du terme (voir Search.js).
      function ecart(terme,    m, b, n, i, j, cout, d, meilleur) {
        m = length(mot)
        b = substr(terme, 1, m + marge)
        n = length(b)
        for (j = 0; j <= n; j++) T[0, j] = j
        for (i = 1; i <= m; i++) {
          T[i, 0] = i
          for (j = 1; j <= n; j++) {
            cout = substr(mot, i, 1) == substr(b, j, 1) ? 0 : 1
            d = min(min(T[i - 1, j] + 1, T[i, j - 1] + 1), T[i - 1, j - 1] + cout)
            if (i > 1 && j > 1 && substr(mot, i, 1) == substr(b, j - 1, 1) && substr(mot, i - 1, 1) == substr(b, j, 1))
              d = min(d, T[i - 2, j - 2] + 1)
            T[i, j] = d
          }
        }
        meilleur = marge + 1
        for (j = (m - marge > 1 ? m - marge : 1); j <= n; j++) meilleur = min(meilleur, T[m, j])
        return meilleur
      }
      NF == 2 && $1 !~ /["\047]/ {
        p = substr(mot, 1, 1)
        if (p != substr($1, 1, 1) && !(p == substr($1, 2, 1) && substr(mot, 2, 1) == substr($1, 1, 1))) next
        # Avant le calcul, un tri rapide : presque toutes les lettres du mot doivent se
        # trouver dans le début du terme. Le vocabulaire compte des centaines de milliers
        # de termes.
        debut = substr($1, 1, length(mot) + marge)
        absentes = 0
        for (i = 1; i <= length(mot) && absentes <= marge; i++)
          if (index(debut, substr(mot, i, 1)) == 0) absentes++
        if (absentes > marge) next
        e = ecart($1)
        if (e <= marge) print e "\t" $2 "\t" $1
      }' |
    sort -t $'\t' -k1,1n -k2,2nr | head -n 3 | cut -f3 |
    awk '{ printf "%s\"%s\"", (NR > 1 ? " OR " : ""), $0 }'
}

# Condition SQL ajoutée par le filtre : vide, ou « AND … ». Elle s'applique avant la limite du
# nombre de réponses, sinon un type rare serait écarté par les autres.
filtre=""
filtrer() {
  local extension liste
  if [[ $1 =~ ^[a-z0-9,]+$ ]]; then
    for extension in ${1//,/ }; do liste+="${liste:+ OR }f.nom LIKE '%.$extension'"; done
    filtre+=" AND ($liste)"
  fi
  if [[ $2 =~ ^[0-9]+$ ]]; then filtre+=" AND f.date >= $2"; fi
}

chercher() {
  local mot requete="" marge proches

  if ! command -v sqlite3 >/dev/null || [[ ! -r $base ]]; then
    printf '#\t0\n'
    return 0
  fi
  printf '#\t%s\n' "$(sqlite3 -readonly "$base" "SELECT count(*) FROM fichiers WHERE fait = 0" 2>/dev/null || echo 0)"

  for mot in "$@"; do
    # Seuls des lettres et des chiffres entrent dans la requête : ni guillemet ni opérateur.
    mot=${mot,,}
    mot=${mot//[^[:alnum:]]/}
    [[ -n $mot ]] || continue
    marge=$(tolerance "$mot")
    if ((marge > 0)) && [[ -z $(sqlite3 -readonly "$base" \
      "SELECT 1 FROM mots WHERE term >= '$mot' AND term < '$mot' || char(1114111) LIMIT 1" 2>/dev/null) ]]; then
      # Le mot ne commence aucun terme de l'index : il est pris pour une faute de frappe.
      proches=$(termes_proches "$mot" "$marge")
      [[ -n $proches ]] || return 0
      requete+="${requete:+ AND }($proches)"
    else
      requete+="${requete:+ AND }\"$mot\"*"
    fi
  done
  [[ -n $requete ]] || return 0

  # L'extrait tient sur une ligne et reste court, même autour d'un mot interminable.
  sqlite3 -readonly -separator $'\t' "$base" \
    "SELECT f.nom, f.dossier,
       substr(replace(replace(replace(snippet(textes, 0, '', '', '…', 12), char(9), ' '), char(10), ' '), char(13), ' '), 1, 300)
     FROM textes JOIN fichiers f ON f.id = textes.rowid
     WHERE textes MATCH '$requete'$filtre ORDER BY rank LIMIT 50" 2>/dev/null || true
}

case ${1:-} in
  --update)
    mettre_a_jour
    ;;
  --search)
    shift
    chercher "$@"
    ;;
  --search-in)
    filtrer "${2?missing extensions}" "${3?missing date}"
    shift 3
    chercher "$@"
    ;;
  *)
    echo "Usage: index.sh --update | --search <word>… | --search-in <extensions> <date> <word>…" >&2
    exit 2
    ;;
esac
