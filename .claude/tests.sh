#!/bin/sh
# Joue les essais des scripts du harnais, et échoue sur un script qui n'en a pas.
#
# Un script versionné sous .claude/ (.sh, .py, .rb) a ses essais à côté de lui :
# tests/<son nom sans extension>_test.sh ou _test.py, qui rend 0 quand tout passe.
# Un essai dont le script a disparu est un échec aussi. Chaque essai est
# autonome : il monte ce qu'il lit dans un répertoire temporaire, remplace par
# des faux ce qu'il appelle hors du dépôt (gh, docker, date, python3…), et ne
# touche ni au réseau, ni à ~/.claude, ni au dépôt. La CI le joue sur chaque PR
# (job « Essais du harnais »), et review-loop après chaque correctif d'une PR
# qui touche .claude/.
#
# Usage : sh .claude/tests.sh   (depuis n'importe où dans le dépôt ; rend 0 si tout passe)

RACINE=$(git -C "$(dirname "$0")" rev-parse --show-toplevel) || exit 1
cd "$RACINE" || exit 1

# Ce qui n'a pas d'essai, et pourquoi. Un script s'ajoute ici seulement si son
# essai ne peut pas tourner sur la CI ; la raison est relue en revue.
sans_essai() {
  case $1 in
    .claude/skills/adresse-ecran/capturer.rb) echo "tourne dans le conteneur web, avec Chromium et Ferrum" ;;
    *) return 1 ;;
  esac
}

ECHECS=0
JOUES=0
SORTIE=$(mktemp) || exit 1
LISTE=$(mktemp) || exit 1
trap 'rm -f "$SORTIE" "$LISTE"' EXIT

git ls-files --cached --others --exclude-standard -- '.claude/*.sh' '.claude/*.py' '.claude/*.rb' > "$LISTE" || exit 1

for ESSAI in $(grep '/tests/[^/]*_test\.\(sh\|py\)$' "$LISTE" | sort -u); do
  NOM=$(basename "$ESSAI")
  NOM=${NOM%_test.*}
  DIR=$(dirname "$(dirname "$ESSAI")")
  [ -f "$ESSAI" ] || continue
  if [ ! -f "$DIR/$NOM.sh" ] && [ ! -f "$DIR/$NOM.py" ] && [ ! -f "$DIR/$NOM.rb" ]; then
    echo "ÉCHEC       $ESSAI n'a plus de script : $DIR/$NOM.sh, .py ou .rb"
    ECHECS=$((ECHECS + 1))
  fi
done

for SCRIPT in $(sort -u "$LISTE"); do
  case $SCRIPT in
    */tests/*) continue ;;
  esac
  [ -f "$SCRIPT" ] || continue
  if RAISON=$(sans_essai "$SCRIPT"); then
    echo "sans essai  $SCRIPT : $RAISON"
    continue
  fi
  NOM=$(basename "$SCRIPT")
  BASE="$(dirname "$SCRIPT")/tests/${NOM%.*}_test"
  if [ -f "$BASE.sh" ]; then
    ESSAI="$BASE.sh"
    set -- sh "$ESSAI"
  elif [ -f "$BASE.py" ]; then
    ESSAI="$BASE.py"
    set -- python3 -B "$ESSAI"
  else
    echo "ÉCHEC       $SCRIPT n'a pas d'essai : $BASE.sh ou $BASE.py"
    ECHECS=$((ECHECS + 1))
    continue
  fi
  JOUES=$((JOUES + 1))
  if "$@" >"$SORTIE" 2>&1 </dev/null; then
    echo "ok          $ESSAI"
  else
    echo "ÉCHEC       $ESSAI"
    sed 's/^/    /' "$SORTIE"
    ECHECS=$((ECHECS + 1))
  fi
done

echo "$JOUES essai(s) joué(s), $ECHECS échec(s)"
if [ "$JOUES" -eq 0 ]; then
  echo "ÉCHEC       aucun essai trouvé sous .claude/"
  exit 1
fi
[ "$ECHECS" -eq 0 ]
