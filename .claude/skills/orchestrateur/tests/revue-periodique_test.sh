#!/bin/sh
# Rejoue `revue-periodique.sh` sur un dépôt d'essai (origine nue, historique de
# fusions écrit à la plume) et des audits d'essai : l'ancre « Commit : », son
# repli sur la date, le seuil de vingt PR des deux côtés, ce qui compte comme une
# PR fusionnée, quel audit remet quel compte à zéro, et la racine trouvée depuis
# un worktree.
#
# Usage : .claude/skills/orchestrateur/tests/revue-periodique_test.sh   (rend 0 si tout passe)

ICI=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$ICI/../revue-periodique.sh"
BANC=$(mktemp -d) || exit 1
trap 'rm -rf "$BANC"' EXIT

export GIT_AUTHOR_NAME=essai GIT_AUTHOR_EMAIL=essai@example.org
export GIT_COMMITTER_NAME=essai GIT_COMMITTER_EMAIL=essai@example.org
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export TZ=UTC
unset REPERTOIRE_AUDITS GIT_DIR GIT_WORK_TREE

ORIGINE="$BANC/origine.git"
TRAVAIL="$BANC/travail"
DEPOT="$BANC/depot"
AUDITS="$BANC/audits"
git init -q --bare -b main "$ORIGINE" || exit 1
git init -q -b main "$TRAVAIL" || exit 1
git -C "$TRAVAIL" config commit.gpgsign false
mkdir -p "$AUDITS"

# Un historique linéaire de commits ordinaires, avec des fusions « Merge pull request #n » entre eux.
# Chaque fusion a pour second parent un commit de branche, hors de la première ligne d'ascendance.
VIDE=$(git -C "$TRAVAIL" hash-object -t tree -w /dev/null)
TETE=$(GIT_COMMITTER_DATE='2026-12-01T10:00:00Z' GIT_AUTHOR_DATE='2026-12-01T10:00:00Z' git -C "$TRAVAIL" commit-tree "$VIDE" -m "racine")
N=0
# fusionner <date> [sujet] : ajoute une fusion à la tête
fusionner() {
  N=$((N + 1))
  export GIT_AUTHOR_DATE="$1T10:00:00Z" GIT_COMMITTER_DATE="$1T10:00:00Z"
  COTE=$(git -C "$TRAVAIL" commit-tree "$VIDE" -p "$TETE" -m "travail de la PR $N")
  # Une PR sur deux contient elle-même une fusion de PR, hors de la première ligne d'ascendance de main.
  if [ $((N % 2)) -eq 0 ]; then
    COTE=$(git -C "$TRAVAIL" commit-tree "$VIDE" -p "$COTE" -p "$TETE" -m "Merge pull request #9$N from x/dedans")
  fi
  TETE=$(git -C "$TRAVAIL" commit-tree "$VIDE" -p "$TETE" -p "$COTE" -m "${2:-Merge pull request #$N from x/y}")
  unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE
}
# ordinaire <date> : un commit direct sur main
ordinaire() {
  export GIT_AUTHOR_DATE="$1T10:00:00Z" GIT_COMMITTER_DATE="$1T10:00:00Z"
  TETE=$(git -C "$TRAVAIL" commit-tree "$VIDE" -p "$TETE" -m "${2:-Corrige un détail}")
  unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE
}
sha() { git -C "$TRAVAIL" rev-parse --short=10 "$1"; }

# 5 fusions le 2026-12-05, une fusion de branche et un commit direct (jamais comptés), puis 25 le 2026-12-15
# et, entre elles, un commit ordinaire dont le sujet imite une fusion, qui ne compte pas non plus.
for _ in 1 2 3 4 5; do fusionner 2026-12-05; done
ANCRE_5=$TETE
fusionner 2026-12-05 "Merge branch 'main' into x"
ordinaire 2026-12-05
for _ in $(seq 1 12); do fusionner 2026-12-15; done
ordinaire 2026-12-15 "Merge pull request #999 recopiée à la main"
for _ in $(seq 1 13); do fusionner 2026-12-15; done
git -C "$TRAVAIL" update-ref refs/heads/main "$TETE"
git -C "$TRAVAIL" push -q "$ORIGINE" main || exit 1
git clone -q "$ORIGINE" "$DEPOT" 2>/dev/null || exit 1
rm -rf "$DEPOT/.git/refs/remotes/origin" "$DEPOT/.git/packed-refs"   # le script doit refaire le fetch lui-même
git -C "$DEPOT" config commit.gpgsign false

# ancre <n> : le commit de rang n (la racine est 0) sur la première ligne d'ascendance ; la tête est au rang 33.
ancre() { git -C "$TRAVAIL" rev-list --first-parent --reverse main | sed -n "$(( $1 + 1 ))p"; }

ECHECS=0
verifier() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "ÉCHEC $1"
    printf '  attendu :\n%s\n  obtenu  :\n%s\n' "$2" "$3"
    ECHECS=$((ECHECS + 1))
  fi
}

lancer() { (cd "$DEPOT" && REPERTOIRE_AUDITS="$AUDITS" sh "$SCRIPT" 2>&1); }
audit() { printf '%s\n' "$2" > "$AUDITS/$1"; }
vider() { rm -f "$AUDITS"/*; }

# --- aucun audit ---
vider
verifier "sans aucun audit, les deux revues sont dues" \
  "harnais       aucune passe dans $AUDITS : due
architecture  aucune passe dans $AUDITS : due" "$(lancer)"

# --- l'ancre « Commit : » ---
# 30 fusions « Merge pull request » sur la première ligne d'ascendance ; l'ancre est à la fusion de rang 5.
audit 2026-12-05-harnais.md "# Harnais
Commit : $(sha "$ANCRE_5") — origin/main du jour
corps"
audit 2026-12-05-revue-architecture.md "Commit : $(sha "$ANCRE_5")"
SORTIE=$(lancer)
verifier "depuis la fusion de rang 5 : 25 PR (la fusion de branche et le commit direct ne comptent pas), due" \
  "harnais        25 PR depuis 2026-12-05-harnais.md (commit $(sha "$ANCRE_5")) : due
architecture   25 PR depuis 2026-12-05-revue-architecture.md (commit $(sha "$ANCRE_5")) : due" "$SORTIE"

ANCRE_NOUVELLE=$(ancre 13)
audit 2026-12-05-harnais.md "Commit : $(sha "$ANCRE_NOUVELLE")"
SORTIE=$(lancer | head -n 1)
verifier "19 PR depuis l'ancre : pas due (juste sous le seuil)" \
  "harnais        19 PR depuis 2026-12-05-harnais.md (commit $(sha "$ANCRE_NOUVELLE")) : pas due" "$SORTIE"

ANCRE_NOUVELLE=$(ancre 12)
audit 2026-12-05-harnais.md "Commit : $(sha "$ANCRE_NOUVELLE")"
SORTIE=$(lancer | head -n 1)
verifier "20 PR depuis l'ancre : due (le seuil est inclus)" \
  "harnais        20 PR depuis 2026-12-05-harnais.md (commit $(sha "$ANCRE_NOUVELLE")) : due" "$SORTIE"

audit 2026-12-05-harnais.md "Commit : $(git -C "$TRAVAIL" rev-parse main)"
SORTIE=$(lancer | head -n 1)
verifier "une ancre sur la tête de main : 0 PR, pas due" \
  "harnais         0 PR depuis 2026-12-05-harnais.md (commit $(git -C "$TRAVAIL" rev-parse main)) : pas due" "$SORTIE"

audit 2026-12-05-harnais.md "Commit : $(git -C "$TRAVAIL" rev-parse main) (rien d'autre)
Commit : $(sha "$ANCRE_5")"
SORTIE=$(lancer | head -n 1)
verifier "avec deux lignes « Commit : », la première fait foi" \
  "harnais         0 PR depuis 2026-12-05-harnais.md (commit $(git -C "$TRAVAIL" rev-parse main)) : pas due" "$SORTIE"

# --- le repli sur la date ---
audit 2026-12-10-harnais.md "Pas de ligne Commit dans cet audit."
SORTIE=$(lancer | head -n 1)
verifier "un audit sans ligne « Commit : » compte depuis minuit de sa date : les 25 PR du 15 décembre" \
  "harnais        25 PR depuis 2026-12-10-harnais.md (2026-12-10 00:00, l'audit n'a pas de ligne Commit) : due" "$SORTIE"

audit 2026-12-15-harnais.md "Rien."
SORTIE=$(lancer | head -n 1)
verifier "le jour même, minuit compris : les PR de ce jour comptent encore" \
  "harnais        25 PR depuis 2026-12-15-harnais.md (2026-12-15 00:00, l'audit n'a pas de ligne Commit) : due" "$SORTIE"

audit 2026-12-16-harnais.md "Rien."
SORTIE=$(lancer | head -n 1)
verifier "un audit daté après les fusions : 0 PR" \
  "harnais         0 PR depuis 2026-12-16-harnais.md (2026-12-16 00:00, l'audit n'a pas de ligne Commit) : pas due" "$SORTIE"

audit 2026-12-16-harnais.md "Commit : abcdef1234567 inconnu du dépôt"
SORTIE=$(lancer | head -n 1)
verifier "une ancre inconnue du dépôt retombe sur la date" \
  "harnais         0 PR depuis 2026-12-16-harnais.md (2026-12-16 00:00, l'audit n'a pas de ligne Commit) : pas due" "$SORTIE"

audit 2026-12-16-harnais.md "Commit : $(git -C "$TRAVAIL" rev-parse --short=6 main)"
SORTIE=$(lancer | head -n 1)
verifier "une ancre de moins de 7 chiffres n'est pas lue : repli sur la date" \
  "harnais         0 PR depuis 2026-12-16-harnais.md (2026-12-16 00:00, l'audit n'a pas de ligne Commit) : pas due" "$SORTIE"

# --- quel audit compte ---
vider
audit 2026-12-05-harnais.md "Commit : $(sha "$ANCRE_5")"
audit 2026-12-20-harnais-jetons.md "Commit : $(git -C "$TRAVAIL" rev-parse main)"
audit 2026-12-21-revue-architecture.md "Commit : $(git -C "$TRAVAIL" rev-parse main)"
SORTIE=$(lancer)
verifier "seule la passe AAAA-MM-JJ-harnais.md remet le compte du harnais à zéro : un audit sur demande n'y touche pas" \
  "harnais        25 PR depuis 2026-12-05-harnais.md (commit $(sha "$ANCRE_5")) : due
architecture    0 PR depuis 2026-12-21-revue-architecture.md (commit $(git -C "$TRAVAIL" rev-parse main)) : pas due" "$SORTIE"

vider
audit 2026-12-01-harnais.md "Commit : $(sha "$ANCRE_5")"
audit 2026-12-18-harnais.md "Commit : $(git -C "$TRAVAIL" rev-parse main)"
audit 2026-12-02-revue-architecture.md "Commit : $(sha "$ANCRE_5")"
audit 2026-12-19-revue-globale.md "Commit : $(git -C "$TRAVAIL" rev-parse main)"
SORTIE=$(lancer)
verifier "le dernier audit par le nom fait foi, et revue-globale compte comme revue d'architecture" \
  "harnais         0 PR depuis 2026-12-18-harnais.md (commit $(git -C "$TRAVAIL" rev-parse main)) : pas due
architecture    0 PR depuis 2026-12-19-revue-globale.md (commit $(git -C "$TRAVAIL" rev-parse main)) : pas due" "$SORTIE"

vider
audit 2026-12-19-revue-globale.md "Commit : $(sha "$ANCRE_5")"
audit 2026-12-02-revue-architecture.md "Commit : $(git -C "$TRAVAIL" rev-parse main)"
SORTIE=$(lancer | tail -n 1)
verifier "entre revue-globale et revue-architecture, le nom le plus récent par la date l'emporte" \
  "architecture   25 PR depuis 2026-12-19-revue-globale.md (commit $(sha "$ANCRE_5")) : due" "$SORTIE"

# --- ce que le script lit : origin/main après un fetch ---
vider
audit 2026-12-05-harnais.md "Commit : $(git -C "$TRAVAIL" rev-parse main)"
fusionner 2026-12-20
git -C "$TRAVAIL" update-ref refs/heads/main "$TETE"
git -C "$TRAVAIL" push -q "$ORIGINE" main
SORTIE=$(lancer | head -n 1)
verifier "une fusion arrivée sur l'origine depuis le dernier fetch est comptée : le script fait son fetch" \
  "harnais         1 PR depuis 2026-12-05-harnais.md (commit $(git -C "$TRAVAIL" rev-parse main~1)) : pas due" "$SORTIE"

# --- la racine : le checkout principal, même depuis un worktree ---
mkdir -p "$DEPOT/.claude/audits"
printf 'Commit : %s\n' "$(git -C "$TRAVAIL" rev-parse main)" > "$DEPOT/.claude/audits/2026-12-30-harnais.md"
git -C "$DEPOT" worktree add -q "$BANC/arbre" -b essai origin/main 2>/dev/null
SORTIE=$(cd "$BANC/arbre" && sh "$SCRIPT" 2>&1 | head -n 1)
verifier "depuis un worktree, les audits sont ceux du checkout principal" \
  "harnais         0 PR depuis 2026-12-30-harnais.md (commit $(git -C "$TRAVAIL" rev-parse main)) : pas due" "$SORTIE"

# --- un fetch qui échoue arrête le script ---
git -C "$DEPOT" remote set-url origin "$BANC/n-existe-pas.git"
SORTIE=$(lancer); CODE=$?
verifier "un fetch impossible : le script s'arrête avec un code non nul, sans verdict" \
  "oui|0" "$([ "$CODE" -ne 0 ] && echo oui || echo non)|$(printf '%s' "$SORTIE" | grep -c 'PR depuis')"

exit "$ECHECS"
