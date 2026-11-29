#!/bin/bash

# Index du contenu des fichiers pour le greffon swald.files : le texte des documents, rangé
# dans une base SQLite (FTS5) du cache, pour retrouver un fichier par ce qu'il contient.
# Appelé par OpenFile.qml, jamais directement par l'utilisateur.
#
#   index.sh --update   met l'index à jour d'après « open-file.sh --list » : retire les
#                       fichiers disparus ou modifiés, lit le texte des nouveaux. Une seule
#                       mise à jour à la fois ; elle peut finir après la fermeture du panneau.
#
# Sans sqlite3, rien n'est fait et rien n'échoue.

set -euo pipefail

ici=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cache="${XDG_CACHE_HOME:-$HOME/.cache}/swald.files"
# Le dossier de l'index est à part dans le cache : le bac à sable des miniatures le masque.
dossier_index="$cache/index"
base="$dossier_index/index.db"
delai=30
octets_texte=1048576
octets_xml=8388608
octets_image=20000
lot=200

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
      borner tesseract "$fichier" stdout -l "$langues" 2>/dev/null | head -c "$octets_texte" >"$sortie"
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

  # Les plus récents d'abord : ce sont ceux qu'on cherche le plus.
  while :; do
    mapfile -t a_faire < <(sqlite3 -separator $'\t' "$base" \
      "SELECT id, dossier, nom FROM fichiers WHERE fait = 0 ORDER BY date DESC LIMIT $lot")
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

case ${1:-} in
  --update)
    mettre_a_jour
    ;;
  *)
    echo "Usage: index.sh --update" >&2
    exit 2
    ;;
esac
