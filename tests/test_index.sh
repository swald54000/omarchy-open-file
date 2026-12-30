#!/bin/bash

# Tests de index.sh (index du contenu) sur un dossier personnel factice.
# Lancer : tests/test_index.sh

set -uo pipefail

ici=$(cd "$(dirname "$0")" && pwd)
script="$ici/../index.sh"
echecs=0

verifier() {
  local titre=$1
  shift
  if "$@"; then
    echo "ok   $titre"
  else
    echo "ÉCHEC $titre"
    echecs=$((echecs + 1))
  fi
}

if ! command -v sqlite3 >/dev/null; then
  echo "saut : sqlite3 absent, pas d'index du contenu"
  exit 0
fi

maison=$(mktemp -d)
trap 'rm -rf "$maison"' EXIT
export HOME="$maison" XDG_CACHE_HOME="$maison/.cache" XDG_CONFIG_HOME="$maison/.config" XDG_STATE_HOME="$maison/.etat"
base="$XDG_CACHE_HOME/swald.files/index/index.db"

# Réponse de la base à une requête ; rien si la base n'existe pas.
q() { [[ -f $base ]] && sqlite3 "$base" "$1"; }
# Nombre de fichiers dont le texte contient le mot $1.
trouve() { q "SELECT count(*) FROM textes WHERE textes MATCH '\"$1\"'"; }
# Nom du fichier dont le texte contient le mot $1.
ou() { q "SELECT nom FROM fichiers WHERE id IN (SELECT rowid FROM textes WHERE textes MATCH '\"$1\"')"; }

mkdir -p "$maison"/{Documents,Downloads,.secret,projet/node_modules/x}
echo "Le rhododendron fleurit au printemps." >"$maison/Documents/jardin.md"
echo "Événement prévu à Épinal." >"$maison/Documents/agenda.txt"
echo "motcache" >"$maison/.secret/prive.txt"
echo "motexclu" >"$maison/projet/node_modules/x/index.js"
bizarre="$maison/Documents/l'été \"à 100%\" \$x.txt"
echo "Un coquelicot dans un nom bizarre." >"$bizarre"
printf 'binaire\0\1\2 motbinaire\n' >"$maison/Documents/faux.txt"
{ yes "lexique ordinaire" | head -c 3000000; echo " motdelafin"; } >"$maison/Documents/gros.txt"

# PDF minimal avec une ligne de texte (pdftotext reconstruit la table des objets).
cat >"$maison/Documents/facture.pdf" <<'PDF'
%PDF-1.4
1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj
3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 300 100] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj
4 0 obj << /Length 52 >>
stream
BT /F1 18 Tf 20 50 Td (Facture hippocampe) Tj ET
endstream
endobj
5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj
trailer << /Root 1 0 R >>
%%EOF
PDF

# Documents bureautiques : des archives zip avec leur XML.
if command -v zip >/dev/null; then
  atelier=$(mktemp -d)
  mkdir -p "$atelier/word"
  printf '<office:document-content><text:p>Un <text:span>ornithorynque</text:span> &amp; son ami</text:p></office:document-content>' >"$atelier/content.xml"
  (cd "$atelier" && zip -q "$maison/Documents/lettre.odt" content.xml)
  printf '<w:document><w:p><w:t>Contrat du tamanoir</w:t></w:p></w:document>' >"$atelier/word/document.xml"
  (cd "$atelier" && zip -q "$maison/Documents/contrat.docx" word/document.xml)
  # « Bombe » : 50 Mo de zéros dans quelques kilo-octets.
  head -c 50000000 /dev/zero | tr '\0' 'a' >"$atelier/content.xml"
  (cd "$atelier" && zip -q "$maison/Downloads/bombe.odt" content.xml)
  rm -rf "$atelier"
fi

# Image de texte pour l'OCR.
ocr=non
if command -v magick >/dev/null && command -v tesseract >/dev/null &&
  tesseract --list-langs 2>/dev/null | grep -qxE 'fra|eng'; then
  magick -size 1600x400 xc:white -attenuate 0.2 +noise Gaussian -fill black -pointsize 120 \
    -gravity center -annotate 0 "elephant" "$maison/Documents/scan.png" 2>/dev/null &&
    (($(stat -c %s "$maison/Documents/scan.png") >= 20000)) && ocr=oui
  magick -size 60x20 xc:white -fill black -pointsize 12 -annotate +2+14 "girafe" "$maison/Documents/icone.png" 2>/dev/null
fi

# PDF numérisé, PDF mêlant une page de texte et une page numérisée, PDF de 230 pages.
echo "Le cachalot remonte l'avocat du rendez-vous ; un ﬁlament, un cœur." >"$maison/Documents/mots.md"
mkdir -p "$maison/Documents/Zanzibar"
echo "Compte rendu avec le mot pangolin." >"$maison/Documents/Zanzibar/reunion.txt"
pdf_ocr=non
if [[ $ocr == oui ]] && command -v pdftoppm >/dev/null && command -v pdfunite >/dev/null; then
  page() { magick -size 1240x1754 xc:white -fill black -pointsize 90 -gravity center -annotate 0 "$1" -density 150 "$2"; }
  page "Decision numerisee\nkangourou" "$maison/Documents/numerise.pdf"
  page "Annexe signee\nchameau" "$maison/scan2.pdf"
  { for ((n = 1; n <= 30; n++)); do echo "ligne ordinaire du courrier $n avec le mot albatros"; done; } >"$maison/t.txt"
  python3 - "$maison/texte.pdf" "$maison/Documents/long.pdf" <<'PY'
import sys
def pdf(chemin, pages):
    objets = ["<< /Type /Catalog /Pages 2 0 R >>", None, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    refs = []
    for texte in pages:
        flux = "BT /F1 9 Tf 20 700 Td 12 TL " + " ".join(f"({l}) Tj T*" for l in texte) + " ET"
        objets.append(f"<< /Length {len(flux)} >>\nstream\n{flux}\nendstream")
        objets.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 800] /Contents {len(objets)} 0 R /Resources << /Font << /F1 3 0 R >> >> >>")
        refs.append(f"{len(objets)} 0 R")
    objets[1] = f"<< /Type /Pages /Kids [{' '.join(refs)}] /Count {len(refs)} >>"
    s, places = "%PDF-1.4\n", []
    for i, o in enumerate(objets, 1):
        places.append(len(s)); s += f"{i} 0 obj\n{o}\nendobj\n"
    x = len(s)
    s += f"xref\n0 {len(objets)+1}\n0000000000 65535 f \n" + "".join(f"{p:010d} 00000 n \n" for p in places)
    s += f"trailer << /Root 1 0 R /Size {len(objets)+1} >>\nstartxref\n{x}\n%%EOF\n"
    open(chemin, "w").write(s)
corps = [f"ligne ordinaire du courrier numero {n}, avec le mot albatros" for n in range(20)]
pdf(sys.argv[1], [corps])
pdf(sys.argv[2], [corps] * 229 + [corps + ["la derniere page parle du narval"]])
PY
  pdfunite "$maison/texte.pdf" "$maison/scan2.pdf" "$maison/Documents/mixte.pdf" && pdf_ocr=oui
  rm -f "$maison/scan2.pdf" "$maison/texte.pdf" "$maison/t.txt"
fi

debut=$(date +%s)
"$script" --update
code=$?
duree=$(($(date +%s) - debut))

verifier "update : réussit" test "$code" -eq 0
verifier "update : texte d'un fichier Markdown" test "$(ou rhododendron)" = "jardin.md"
verifier "update : accents et casse ignorés" test "$(ou evenement)" = "agenda.txt"
verifier "update : dossiers cachés et exclus absents" test "$(trouve motcache)$(trouve motexclu)" = "00"
verifier "update : nom à apostrophe, guillemets, dollar et pour-cent" test "$(ou coquelicot)" = "$(basename "$bizarre")"
verifier "update : binaire nommé .txt → traité, sans texte" test "$(q "SELECT fait FROM fichiers WHERE nom='faux.txt'")$(trouve motbinaire)" = "10"
verifier "update : fichier texte lu sur 1 Mo au plus" test "$(q "SELECT length(contenu) <= 1048576 FROM textes WHERE rowid=(SELECT id FROM fichiers WHERE nom='gros.txt')")$(trouve motdelafin)" = "10"
if command -v pdftotext >/dev/null; then
  verifier "update : texte d'un PDF" test "$(ou hippocampe)" = "facture.pdf"
else
  echo "saut update : PDF (pdftotext absent)"
fi
if command -v zip >/dev/null && command -v unzip >/dev/null; then
  verifier "update : texte d'un .odt, balises retirées" test "$(ou ornithorynque)" = "lettre.odt"
  verifier "update : texte d'un .docx" test "$(ou tamanoir)" = "contrat.docx"
  verifier "update : les noms de balises ne sont pas du texte" test "$(trouve span)" = "0"
  verifier "update : bombe zip → traitée, bornée, sans blocage" test "$(q "SELECT fait FROM fichiers WHERE nom='bombe.odt'")" = "1" -a "$duree" -lt 60
  verifier "update : bombe zip → son début est gardé, 1 Mo de texte au plus" test "$(q "SELECT length(contenu) BETWEEN 1 AND 1048576 FROM textes WHERE rowid=(SELECT id FROM fichiers WHERE nom='bombe.odt')")" = "1"
else
  echo "saut update : bureautique (zip ou unzip absent)"
fi
if [[ $ocr == oui ]]; then
  verifier "update : texte d'une image (OCR)" test "$(ou elephant)" = "scan.png"
  verifier "update : petite image (icône) non lue" test "$(trouve girafe)" = "0"
else
  echo "saut update : OCR (magick, tesseract ou ses langues absents)"
fi
verifier "update : tout est traité" test "$(q "SELECT count(*) FROM fichiers WHERE fait=0")" = "0"
verifier "update : base réservée à l'utilisateur" test "$(stat -c '%a' "$base")" = "600" -a "$(stat -c '%a' "$(dirname "$base")")" = "700"
verifier "update : aucun extrait provisoire laissé" test -z "$(find "$(dirname "$base")" -mindepth 1 -type d)"

# Sans changement : rien n'est refait.
avant=$(q "SELECT group_concat(id || ':' || nom, ',') FROM (SELECT id, nom FROM fichiers ORDER BY id)")
textes=$(q "SELECT count(*) FROM textes")
"$script" --update
verifier "seconde mise à jour : mêmes fichiers, mêmes identifiants" test "$(q "SELECT group_concat(id || ':' || nom, ',') FROM (SELECT id, nom FROM fichiers ORDER BY id)")" = "$avant"

# Langues de l'OCR changées (paquet de langue installé après coup) : les images sont relues.
if [[ $ocr == oui ]]; then
  q "DELETE FROM textes WHERE rowid=(SELECT id FROM fichiers WHERE nom='scan.png')"
  q "UPDATE reglages SET valeur='autre' WHERE cle='langues'" 2>/dev/null
  "$script" --update
  verifier "langues de l'OCR changées : les images sont relues" test "$(ou elephant)" = "scan.png"
  verifier "langues de l'OCR changées : les autres fichiers ne bougent pas" test "$(q "SELECT group_concat(id || ':' || nom, ',') FROM (SELECT id, nom FROM fichiers ORDER BY id)")" = "$avant"
fi

# Fichier modifié, fichier supprimé, fichier nouveau.
echo "Le camélia remplace l'autre fleur." >"$maison/Documents/jardin.md"
touch -d '2030-01-01 10:00' "$maison/Documents/jardin.md"
rm "$maison/Documents/agenda.txt"
echo "Une pivoine toute neuve." >"$maison/Documents/nouveau.txt"
"$script" --update
verifier "fichier modifié : nouveau texte trouvé, ancien oublié" test "$(ou camelia)$(trouve rhododendron)" = "jardin.md0"
verifier "fichier supprimé : retiré de l'index" test "$(trouve evenement)$(q "SELECT count(*) FROM fichiers WHERE nom='agenda.txt'")" = "00"
verifier "fichier nouveau : indexé" test "$(ou pivoine)" = "nouveau.txt"

# Mise à jour interrompue : les fichiers restés « à faire » sont repris, sans doublon.
textes=$(q "SELECT count(*) FROM textes")
q "UPDATE fichiers SET fait=0 WHERE nom IN ('jardin.md', 'nouveau.txt')"
"$script" --update
verifier "reprise : tout est de nouveau traité" test "$(q "SELECT count(*) FROM fichiers WHERE fait=0")" = "0"
verifier "reprise : pas de doublon" test "$(q "SELECT count(*) FROM textes")" = "$textes" -a "$(trouve camelia)" = "1"

# Une seule mise à jour à la fois : la seconde sort tout de suite, sans erreur.
echo "Un dahlia pendant le verrou." >"$maison/Documents/verrou.txt"
flock "$(dirname "$base")/verrou" sleep 3 &
sleep 0.3
"$script" --update
code=$?
verifier "verrou pris : sortie immédiate, code 0, rien d'indexé" test "$code" -eq 0 -a "$(trouve dahlia)" = "0"
wait
"$script" --update
verifier "verrou libéré : la mise à jour suivante rattrape" test "$(ou dahlia)" = "verrou.txt"

# Recherche dans l'index : « # TAB restants », puis « nom TAB dossier TAB extrait ».
s() { "$script" --search "$@"; }
resultats() { s "$@" | tail -n +2 | cut -f1 | paste -sd,; }
verifier "search : première ligne = fichiers restant à indexer" test "$(s hippocampe | head -1)" = "#"$'\t'"0"
verifier "search : nom, dossier et extrait" grep -Eq "^facture\.pdf"$'\t'"~/Documents"$'\t'".*hippocampe" <(s hippocampe)
verifier "search : trois champs par ligne" test -z "$(s lexique | tail -n +2 | awk -F'\t' 'NF != 3')"
verifier "search : début de mot" test "$(resultats hippoc)" = "facture.pdf"
verifier "search : accents ignorés" test "$(resultats camelia)" = "jardin.md"
verifier "search : faute de frappe corrigée d'après le vocabulaire" test "$(resultats hippocapme)" = "facture.pdf" -a "$(resultats factrue)" = "facture.pdf"
verifier "search : tous les mots exigés" test "$(resultats facture hippocampe)" = "facture.pdf" -a -z "$(resultats facture pivoine)"
verifier "search : mot inconnu et sans voisin → rien" test -z "$(resultats zzzzqqqq)"
if command -v zip >/dev/null && command -v unzip >/dev/null; then
  verifier "search : extrait borné même pour un mot interminable" test "$(s aaaa | tail -n +2 | wc -c)" -lt 2000
fi
for hostile in '"' 'a"b*' 'AND' '-x (' "'; DROP TABLE fichiers;--" 'NEAR(' '*' '%' '\'; do
  sortie=$(s "$hostile" 2>&1)
  code=$?
  verifier "search : « $hostile » → ni erreur ni sortie parasite" test "$code" -eq 0 -a "$(head -1 <<<"$sortie")" = "#"$'\t'"0" -a -z "$(tail -n +2 <<<"$sortie" | awk -F'\t' 'NF != 3')"
done
verifier "search : base intacte après les recherches hostiles" test "$(q "SELECT count(*) > 0 FROM fichiers")" = "1"
verifier "search : sans mot → première ligne seule" test "$(s)" = "#"$'\t'"0" -a "$(s '' ' ')" = "#"$'\t'"0"
q "UPDATE fichiers SET fait=0 WHERE nom='nouveau.txt'"
verifier "search : compte les fichiers restant à indexer" test "$(s pivoine | head -1)" = "#"$'\t'"1"
q "UPDATE fichiers SET fait=1 WHERE nom='nouveau.txt'"
verifier "search : sans base → première ligne seule, code 0" test "$(XDG_CACHE_HOME="$maison/.cache-vide" "$script" --search pivoine)" = "#"$'\t'"0"

# Le ménage des vieilles miniatures (fait par « open-file.sh --list ») ne touche pas à l'index.
vieille="$XDG_CACHE_HOME/swald.files/0000vieille.png"
touch -d '60 days ago' "$vieille" "$(dirname "$base")/verrou" "$base"
"$ici/../open-file.sh" --list >/dev/null
sleep 0.5
verifier "ménage : la vieille miniature part, l'index et son verrou restent" test ! -e "$vieille" -a -e "$base" -a -e "$(dirname "$base")/verrou"

# Une liste vide (dossier illisible, tout exclu) ne vide pas l'index.
mkdir -p "$XDG_CONFIG_HOME/swald.files"
printf 'Documents\nDownloads\nprojet\n' >"$XDG_CONFIG_HOME/swald.files/exclude"
combien=$(q "SELECT count(*) FROM fichiers")
"$script" --update
verifier "liste vide : l'index est gardé tel quel" test "$(q "SELECT count(*) FROM fichiers")" = "$combien" -a "$combien" -gt 0
rm "$XDG_CONFIG_HOME/swald.files/exclude"

# Sans sqlite3 : rien, sans erreur.
sans="$maison/.sans-sqlite"
mkdir -p "$sans"
for outil in bash dirname; do ln -s "$(command -v "$outil")" "$sans/$outil"; done
XDG_CACHE_HOME="$maison/.cache-vide" PATH="$sans" "$script" --update
code=$?
verifier "sans sqlite3 : code 0, pas de base" test "$code" -eq 0 -a ! -e "$maison/.cache-vide/swald.files/index"
if [[ $pdf_ocr == oui ]]; then
  verifier "PDF numérisé : lu par OCR" test "$(s kangourou | tail -n +2 | cut -f1)" = "numerise.pdf"
  verifier "PDF mixte : sa page numérisée est lue" test "$(s chameau | tail -n +2 | cut -f1)" = "mixte.pdf"
  verifier "PDF mixte : sa page de texte est gardée" test "$(s albatros chameau | tail -n +2 | cut -f1)" = "mixte.pdf"
  verifier "PDF de 230 pages : lu jusqu'au bout" test "$(s narval | tail -n +2 | cut -f1)" = "long.pdf"
  verifier "PDF : plus rien en attente, pas de dossier de travail" test "$(s narval | head -n 1)$(ls -A "$(dirname "$base")" | grep -c extraits)" = $'#\t00'
fi
for recherche in "l'avocat" "l’avocat" "rendez-vous" "filament" "coeur" "avoc"; do
  verifier "search : « $recherche »" test "$(s "$recherche" | tail -n +2 | cut -f1)" = "mots.md"
done
{ yes "remplissage banal" | head -c 400000; echo; echo "Voici le Désenclavement attendu."; yes "suite banale" | head -c 400000; } >"$maison/Documents/livre.txt"
"$script" --update
verifier "search : long texte, extrait pris autour du mot accentué" grep -q "Voici le Désenclavement attendu" <<<"$(s desenclavement)"
verifier "search : début de mot très courant dans un long texte, réponse en moins de 3 s" test "$(debut=$(date +%s%N); s ban >/dev/null; echo $((($(date +%s%N) - debut) / 1000000)))" -lt 3000
verifier "search : les mots d'une expression doivent se suivre" test "$(s "avocat-cachalot" | wc -l)" -eq 1
verifier "search : un mot dans le dossier, l'autre dans le texte" test "$(s zanzibar pangolin | tail -n +2 | cut -f1)" = "reunion.txt"
verifier "search : le dossier seul ne suffit pas" test "$(s zanzibar | wc -l)" -eq 1

# Une autre connexion tient la base trois secondes : la mise à jour attend et va au bout.
echo "Le tapir arrive pendant le verrou." >"$maison/Documents/verrou.txt"
{ echo "BEGIN IMMEDIATE;"; sleep 3; echo "COMMIT;"; } | sqlite3 "$base" &
sleep 0.5
"$script" --update
verifier "update : base occupée → attend, sans abandonner" test "$(s tapir | tail -n +2 | cut -f1)" = "verrou.txt"
wait

# Index d'une version précédente : repris sans perdre le texte déjà lu.
cp "$base" "$maison/avant.db"
sqlite3 "$base" "DROP TABLE mots; CREATE VIRTUAL TABLE v USING fts5(contenu, tokenize = \"unicode61 remove_diacritics 2\");
  INSERT INTO v(rowid, contenu) SELECT rowid, contenu FROM textes; DROP TABLE textes; ALTER TABLE v RENAME TO textes;
  CREATE VIRTUAL TABLE mots USING fts5vocab(textes, 'row'); UPDATE textes SET contenu = contenu || ' temoindereprise' WHERE rowid = (SELECT id FROM fichiers WHERE nom = 'mots.md')"
verifier "ancien index : la recherche répond encore" test "$(s cachalot | tail -n +2 | cut -f1)" = "mots.md"
"$script" --update
verifier "ancien index : repris, texte non relu" test "$(s temoindereprise | tail -n +2 | cut -f1)" = "mots.md"
verifier "ancien index : chemins ajoutés" test "$(s zanzibar pangolin | tail -n +2 | cut -f1)" = "reunion.txt"
[[ $pdf_ocr == oui ]] && verifier "ancien index : PDF relus, OCR compris" test "$(s chameau | tail -n +2 | cut -f1)" = "mixte.pdf"
cp "$maison/avant.db" "$base"

verifier "search-in : injection dans les extensions → ignorée, pas d'erreur" test "$("$script" --search-in "x') OR 1=1 --" "" pivoine | wc -l)" -ge 1
verifier "search-in : la bonne extension garde les réponses, une autre les écarte" test "$(
  nom=$(s pivoine | sed -n '2p' | cut -f1)
  "$script" --search-in "${nom##*.}" "" pivoine | cut -f1 | grep -cxF -- "$nom"
  "$script" --search-in "zzz" "" pivoine | wc -l
  "$script" --search-in "" 99999999999 pivoine | wc -l)" = $'1\n1\n1'
verifier "sans sqlite3 : la recherche rend sa première ligne seule" test "$(PATH="$sans" "$script" --search pivoine)" = "#"$'\t'"0"

"$script" --inconnu >/dev/null 2>&1
verifier "option inconnue → code 2" test $? -eq 2

echo
if ((echecs)); then
  echo "$echecs échec(s)"
  exit 1
fi
echo "Tout passe."
