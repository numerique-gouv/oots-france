#!/bin/sh
# Joue .claude/tests.sh sur un dépôt d'essai monté pour chaque cas, avec des
# scripts et des essais d'une ligne : ce que le lanceur joue, ce qu'il refuse,
# et le code qu'il rend.
#
# Usage : sh .claude/tests/tests_test.sh   (rend 0 si tout passe)

ICI=$(cd "$(dirname "$0")" && pwd)
LANCEUR="$ICI/../tests.sh"
BANC=$(mktemp -d) || exit 1
trap 'rm -rf "$BANC"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

ECHECS=0
verifier() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "ÉCHEC $1"
    printf '  attendu : %s\n  obtenu  : %s\n' "$2" "$3"
    ECHECS=$((ECHECS + 1))
  fi
}

# monter <nom du cas> : un dépôt neuf, au .claude/ vide ; le lanceur est posé
# hors de .claude/, pour ne pas s'y compter lui-même parmi les scripts
monter() {
  D="$BANC/$1"
  mkdir -p "$D/.claude" || exit 1
  git -C "$D" init -q || exit 1
  cp "$LANCEUR" "$D/lanceur.sh" || exit 1
}
# ecrire <chemin sous le dépôt> <contenu>
ecrire() {
  mkdir -p "$(dirname "$D/$1")" && printf '%s\n' "$2" > "$D/$1"
}
# jouer : le code rendu, puis chaque ligne qui n'est pas « ok »
jouer() {
  SORTIE=$(sh "$D/lanceur.sh" 2>&1)
  echo "rc=$?"
  printf '%s\n' "$SORTIE" | grep -v '^ok '
}

monter vert
ecrire .claude/skills/a/a.sh 'exit 0'
ecrire .claude/skills/a/tests/a_test.sh 'exit 0'
ecrire .claude/skills/a/b.py 'pass'
ecrire .claude/skills/a/tests/b_test.py 'import sys; sys.exit(0)'
verifier "un script .sh et un .py, chacun avec son essai vert : 0" \
  "rc=0
2 essai(s) joué(s), 0 échec(s)" "$(jouer)"

monter rouge
ecrire .claude/hooks/h.sh 'exit 0'
ecrire .claude/hooks/tests/h_test.sh 'echo "attendu x, obtenu y"; exit 1'
verifier "un essai rouge est un échec, et sa sortie s'affiche" \
  "rc=1
ÉCHEC       .claude/hooks/tests/h_test.sh
    attendu x, obtenu y
1 essai(s) joué(s), 1 échec(s)" "$(jouer)"

monter rouge-py
ecrire .claude/hooks/h.py 'pass'
ecrire .claude/hooks/tests/h_test.py 'import sys; print("attendu x, obtenu y"); sys.exit(1)'
verifier "un essai Python rouge est un échec aussi" \
  "rc=1
ÉCHEC       .claude/hooks/tests/h_test.py
    attendu x, obtenu y
1 essai(s) joué(s), 1 échec(s)" "$(jouer)"

monter sans-essai
ecrire .claude/hooks/h.sh 'exit 0'
ecrire .claude/hooks/tests/h_test.sh 'exit 0'
ecrire .claude/hooks/nu.sh 'exit 0'
verifier "un script sans essai est un échec" \
  "rc=1
ÉCHEC       .claude/hooks/nu.sh n'a pas d'essai : .claude/hooks/tests/nu_test.sh ou .claude/hooks/tests/nu_test.py
1 essai(s) joué(s), 1 échec(s)" "$(jouer)"

monter orphelin
ecrire .claude/hooks/h.sh 'exit 0'
ecrire .claude/hooks/tests/h_test.sh 'exit 0'
ecrire .claude/hooks/tests/parti_test.sh 'exit 0'
verifier "un essai dont le script a disparu est un échec" \
  "rc=1
ÉCHEC       .claude/hooks/tests/parti_test.sh n'a plus de script : .claude/hooks/parti.sh, .py ou .rb
1 essai(s) joué(s), 1 échec(s)" "$(jouer)"

monter rb
ecrire .claude/hooks/h.sh 'exit 0'
ecrire .claude/hooks/tests/h_test.sh 'exit 0'
ecrire .claude/skills/adresse-ecran/capturer.rb 'exit 1'
verifier "le script que sans_essai nomme est annoncé, pas exigé" \
  "rc=0
sans essai  .claude/skills/adresse-ecran/capturer.rb : tourne dans le conteneur web, avec Chromium et Ferrum
1 essai(s) joué(s), 0 échec(s)" "$(jouer)"

monter vide
verifier "un dépôt où le lanceur ne trouve aucun essai : 1" \
  "rc=1
0 essai(s) joué(s), 0 échec(s)
ÉCHEC       aucun essai trouvé sous .claude/" "$(jouer)"

monter index-casse
ecrire .claude/hooks/h.sh 'exit 0'
ecrire .claude/hooks/tests/h_test.sh 'exit 0'
printf 'cassé' > "$D/.git/index"
verifier "git ls-files en échec arrête le lanceur sur 1, avant tout bilan" \
  "rc=1" "$(jouer | grep -v '^fatal:')"

[ "$ECHECS" -eq 0 ]
