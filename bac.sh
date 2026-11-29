# Bac à sable des outils qui lisent le contenu des fichiers (miniatures, extraction du texte
# pour l'index). Fichier sourcé par open-file.sh et index.sh, qui fixent $cache (dossier du
# greffon dans le cache) et $delai (secondes accordées à un outil).

# Bac à sable préparé par cloisonner ; vide s'il n'y en a pas.
cloison=()

# Enferme les outils avec bubblewrap : pas de réseau, le système en lecture seule, et du
# dossier personnel rien d'autre que le fichier $1 (en lecture) et, s'il est donné, le dossier
# $2 où l'outil écrit. L'index du contenu, rangé dans le cache, reste hors de portée. Un
# fichier piégé qui prendrait la main sur un décodeur n'atteint ni les autres fichiers ni
# l'extérieur. Sans bwrap, ou s'il ne peut pas tourner ici, les outils sont lancés tels quels.
cloisonner() {
  local fichier=$1 inscriptible=${2:-} dossier
  local essai=(bwrap --unshare-all --die-with-parent --new-session --cap-drop ALL
    --ro-bind /usr /usr --ro-bind /etc /etc --ro-bind-try /nix /nix
    --proc /proc --dev /dev --tmpfs /tmp)

  cloison=()
  command -v bwrap >/dev/null || return 0
  for dossier in /bin /sbin /lib /lib32 /lib64; do
    if [[ -L $dossier ]]; then
      essai+=(--symlink "$(readlink "$dossier")" "$dossier")
    elif [[ -d $dossier ]]; then
      essai+=(--ro-bind "$dossier" "$dossier")
    fi
  done
  if [[ -n ${MAGICK_CONFIGURE_PATH:-} ]]; then
    essai+=(--ro-bind "$MAGICK_CONFIGURE_PATH" "$MAGICK_CONFIGURE_PATH")
  fi
  essai+=(--ro-bind "$fichier" "$fichier")
  if [[ -n $inscriptible ]]; then
    essai+=(--bind "$inscriptible" "$inscriptible")
    # Le texte de tous les documents n'a rien à faire sous les yeux d'un outil de miniature.
    if [[ -d $inscriptible/index ]]; then
      essai+=(--tmpfs "$inscriptible/index")
    fi
  fi
  if "${essai[@]}" true 2>/dev/null; then
    cloison=("${essai[@]}")
  fi
}

# Lance un outil dans le bac à sable, avec arrêt forcé s'il ignore le délai.
borner() {
  timeout -k 2 "$delai" "${cloison[@]}" "$@"
}
