#!/bin/sh
# Rejoue apres-fusion.sh sur un dépôt d'essai monté pour chaque cas : une
# origine bare, un checkout principal resté avant la fusion, le worktree
# d'OOTS-7 avec une clé des credentials, la branche, sa copie pr-12 et un tag de
# sauvegarde, la PR 12 fusionnée sur l'origine. gh et docker sont des faux : gh
# passe le JSON du cas par le --jq du script, docker journalise ses appels.
#
# Usage : sh .claude/agents/nettoyeur/scripts/tests/apres-fusion_test.sh   (rend 0 si tout passe)

ICI=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$ICI/../apres-fusion.sh"
DEPOT=$(git -C "$ICI" rev-parse --show-toplevel) || exit 1
BANC=$(mktemp -d) || exit 1
trap 'rm -rf "$BANC"' EXIT

# Ni la configuration git de la machine (signature, safe.bareRepository), ni son identité.
: > "$BANC/gitconfig"
export GIT_CONFIG_GLOBAL="$BANC/gitconfig" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=essai GIT_AUTHOR_EMAIL=essai@example.org
export GIT_COMMITTER_NAME=essai GIT_COMMITTER_EMAIL=essai@example.org

mkdir -p "$BANC/bin"
cat > "$BANC/bin/gh" <<'FAUX'
#!/bin/sh
while [ $# -gt 0 ]; do
  if [ "$1" = --jq ]; then jq -r "$2" "$FAUX_PR"; exit; fi
  shift
done
exit 1
FAUX
cat > "$BANC/bin/docker" <<'FAUX'
#!/bin/sh
echo "docker $*" >> "$FAUX_JOURNAL"
case "$*" in *"ps -a -q"*) printf '%s' "${FAUX_CONTENEURS:-}" ;; esac
exit 0
FAUX
chmod +x "$BANC/bin/gh" "$BANC/bin/docker"
export PATH="$BANC/bin:$PATH"

# La PR telle que gh la rend : son état, sa branche, sa tête, ses checks.
pr() {
  case $4 in
    vert) CHECKS='[{"name":"RSpec","status":"COMPLETED","conclusion":"SUCCESS"},{"name":"CodeQL","status":"COMPLETED","conclusion":"NEUTRAL"},{"name":"e2e","status":"COMPLETED","conclusion":"SKIPPED"},{"context":"externe","state":"SUCCESS"}]' ;;
    rouge) CHECKS='[{"name":"RSpec","status":"COMPLETED","conclusion":"FAILURE"},{"name":"CodeQL","status":"COMPLETED","conclusion":"SUCCESS"}]' ;;
    en-cours) CHECKS='[{"name":"RSpec","status":"IN_PROGRESS","conclusion":""},{"name":"CodeQL","status":"COMPLETED","conclusion":"SUCCESS"}]' ;;
    statut-en-attente) CHECKS='[{"name":"RSpec","status":"COMPLETED","conclusion":"SUCCESS"},{"context":"externe","state":"PENDING"}]' ;;
    aucun) CHECKS='[]' ;;
  esac
  printf '{"state":"%s","headRefName":"%s","headRefOid":"%s","statusCheckRollup":%s}\n' "$1" "$2" "$3" "$CHECKS" > "$FAUX_PR"
}

# Un dépôt neuf pour le cas $1, dans $P ; la PR est fusionnée au vert.
monter() {
  R="$BANC/$1"
  P="$R/p"
  WT="$P/.worktrees/oots-7-essai"
  export FAUX_PR="$R/pr.json" FAUX_JOURNAL="$R/docker.log" FAUX_CONTENEURS=
  mkdir -p "$R"
  git init -q --bare "$R/origin.git"
  git clone -q "$R/origin.git" "$P" 2>/dev/null
  cd "$P" || exit 1
  git checkout -q -b main
  mkdir -p scripts/ci
  cp "$DEPOT/scripts/check_environment.sh" scripts/
  printf 'CLE_GENEREE=$(openssl rand -hex 32)\n' > scripts/ci/prepare_environment.sh
  printf 'check-env:\n\t@scripts/check_environment.sh\n' > Makefile
  printf 'A=1 # a\nB=deux\nPRIVATE_KEY_JWK_BASE64= # clé\n' > .env.template
  printf '.env\n.claude/\nconfig/master.key\nconfig/credentials/*.key\n.worktrees/\n' > .gitignore
  git add -A && git commit -qm init && git push -q origin main
  printf 'A=1\nB=deux\nPRIVATE_KEY_JWK_BASE64=x\n' > .env
  git worktree add -q -b oots-7-essai "$WT"
  (cd "$WT" && echo w > w.txt && git add w.txt && git commit -qm w && git push -q origin oots-7-essai 2>/dev/null)
  mkdir -p "$WT/config/credentials" && echo cle > "$WT/config/credentials/development.key"
  git tag sauvegarde-oots-7 oots-7-essai
  git branch pr-12 oots-7-essai
  TETE=$(git rev-parse oots-7-essai)
  git merge -q --no-ff -m fusion oots-7-essai && git push -q origin main
  git reset -q --hard HEAD~1   # le checkout principal en retard sur origin/main
  pr MERGED oots-7-essai "$TETE" vert
}

# Un autre ticket fusionné après : il change le template sur l'origine.
template_sur_origine() {
  AVANT=$(git rev-parse HEAD)
  git merge -q --ff-only origin/main
  printf "$1" > .env.template
  git commit -qam template && git push -q origin main && git reset -q --hard "$AVANT"
}

jouer() {
  "$SCRIPT" OOTS-7 '#12' > "$R/sortie" 2>&1
  CODE=$?
}

etat() {
  printf 'code %s ; étape %s ; worktrees %s ; branches %s ; distantes %s ; tags %s' \
    "$CODE" "$(cat .claude/etapes/OOTS-7 2>/dev/null || echo -)" "$(git worktree list | wc -l | tr -d ' ')" \
    "$(git branch --format='%(refname:short)' | tr '\n' ' ')" \
    "$(git ls-remote --heads origin | sed 's/.*heads.//' | tr '\n' ' ')" "$(git tag | tr '\n' ' ')"
}

ECHECS=0
verifier() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "ÉCHEC $1"
    printf '  attendu : %s\n  obtenu  : %s\n' "$2" "$3"
    sed 's/^/  | /' "$R/sortie"
    ECHECS=$((ECHECS + 1))
  fi
}
# Le cas s'arrête sur un écart qui contient $2, et l'état du dépôt est alors $3.
refuse() {
  jouer
  if grep -q "^ÉCART : .*$2" "$R/sortie"; then E="écart « $2 »"; else E="pas d'écart « $2 »"; fi
  verifier "$1" "écart « $2 » ; $3" "$E ; $(etat)"
}
RIEN="code 1 ; étape - ; worktrees 2 ; branches main oots-7-essai pr-12  ; distantes main oots-7-essai  ; tags sauvegarde-oots-7 "
A_MOITIE="code 1 ; étape cleaning ; worktrees 2 ; branches main oots-7-essai pr-12  ; distantes main oots-7-essai  ; tags sauvegarde-oots-7 "
RANGE="code 0 ; étape merged ; worktrees 1 ; branches main  ; distantes main  ; tags "

monter heureux
jouer
verifier "une PR fusionnée au vert : worktree, branches locales et distante, tag supprimés, merged écrit" "$RANGE" "$(etat)"
verifier "la clé des credentials du worktree est recopiée au checkout principal" "cle" "$(cat config/credentials/development.key 2>/dev/null)"
verifier "la pile du worktree est arrêtée avec ses volumes" "docker compose down -v --remove-orphans" "$(head -n 1 "$R/docker.log" 2>/dev/null)"
verifier "le checkout principal avance sur origin/main" "$(git rev-parse origin/main)" "$(git rev-parse HEAD)"
verifier "le SHA du tag supprimé est écrit pour le recréer" "1" "$(grep -c "git tag sauvegarde-oots-7 $TETE" "$R/sortie")"
jouer
verifier "rejoué, il constate ce qui est fait et rend 0" "$RANGE" "$(etat)"

monter ouverte
pr OPEN oots-7-essai "$TETE" vert
refuse "une PR ouverte n'est pas rangée" "pas MERGED" "$RIEN"

monter ci-rouge
pr MERGED oots-7-essai "$TETE" rouge
refuse "une PR fusionnée avec un check rouge n'est pas rangée" "sans CI verte (RSpec : FAILURE)" "$RIEN"

monter ci-en-cours
pr MERGED oots-7-essai "$TETE" en-cours
refuse "une PR fusionnée avant la fin de sa CI n'est pas rangée" "sans CI verte (RSpec : IN_PROGRESS)" "$RIEN"

monter statut-en-attente
pr MERGED oots-7-essai "$TETE" statut-en-attente
refuse "un statut externe encore en attente compte comme un check" "sans CI verte (externe : PENDING)" "$RIEN"

monter aucun-check
pr MERGED oots-7-essai "$TETE" aucun
refuse "une PR fusionnée sans aucun check n'est pas rangée" "sans CI verte (aucun check)" "$RIEN"

monter autre-branche
pr MERGED oots-71-autre "$TETE" vert
refuse "la PR d'une autre branche que celle du ticket n'est pas rangée" "n'est pas une branche de OOTS-7" "$RIEN"

monter sale
echo x > "$WT/sale.txt"
refuse "un worktree avec du travail non commité est gardé" "travail non commité" "$A_MOITIE"

monter cle-differente
mkdir -p config/credentials && echo autre > config/credentials/development.key
refuse "une clé qui diffère de celle du checkout principal arrête tout" "diffère" "$A_MOITIE"

monter non-pousse
(cd "$WT" && echo y > y.txt && git add y.txt && git commit -qm y)
refuse "un commit du worktree que la PR n'a pas fusionné garde le worktree" "n'ont pas été fusionnés" "$A_MOITIE"

monter copie-avancee
git update-ref refs/heads/pr-12 "$(git commit-tree 'pr-12^{tree}' -p pr-12 -m 'après la revue')"
refuse "une copie pr-12 qui porte un commit absent de main est gardée" "branche locale pr-12 porte des commits absents" \
  "code 1 ; étape cleaning ; worktrees 1 ; branches main pr-12  ; distantes main oots-7-essai  ; tags sauvegarde-oots-7 "

monter conteneurs
export FAUX_CONTENEURS=abc123
refuse "des conteneurs qui tournent encore après l'arrêt gardent le worktree" "tournent encore" "$A_MOITIE"

monter dans-le-principal
git worktree remove "$WT" && git checkout -q oots-7-essai
refuse "une branche extraite hors de .worktrees/ n'est pas rangée, la pile de référence non plus" "hors de" \
  "code 1 ; étape cleaning ; worktrees 1 ; branches main oots-7-essai pr-12  ; distantes main oots-7-essai  ; tags sauvegarde-oots-7 "
verifier "… et docker n'a pas été appelé" "" "$(cat "$R/docker.log" 2>/dev/null)"

monter dossier-efface
rm -rf "$WT"
jouer
verifier "un worktree dont le dossier a disparu est oublié de git, puis tout se range" "$RANGE" "$(etat)"

monter distante-avancee
git clone -q "$R/origin.git" "$R/autre" 2>/dev/null
(cd "$R/autre" && git checkout -q oots-7-essai && echo z > z.txt && git add z.txt && git commit -qm z && git push -q origin oots-7-essai)
refuse "une branche distante qui a reçu un commit après la fusion est gardée" "branche distante oots-7-essai porte des commits absents" \
  "code 1 ; étape cleaning ; worktrees 1 ; branches main  ; distantes main oots-7-essai  ; tags sauvegarde-oots-7 "

monter pas-main
git checkout -q -b ailleurs
refuse "un checkout principal qui n'est pas sur main ne lance pas make check-env" "pas sur main" \
  "code 1 ; étape cleaning ; worktrees 1 ; branches ailleurs main  ; distantes main  ; tags "

monter env
template_sur_origine 'A=1 # a\nC=trois # c\nPRIVATE_KEY_JWK_BASE64= # clé\n'
jouer
verifier "une variable que le template gagne entre au .env avec sa valeur, celle qu'il perd en sort" \
  "$RANGE | A=1 PRIVATE_KEY_JWK_BASE64=x C=trois " "$(etat) | $(tr '\n' ' ' < .env)"

monter env-sans-saut
printf 'A=1\nB=deux\nPRIVATE_KEY_JWK_BASE64=x' > .env
template_sur_origine 'A=1 # a\nB=deux\nPRIVATE_KEY_JWK_BASE64= # clé\nC=trois # c\n'
jouer
verifier "une variable ajoutée à un .env sans saut de ligne final ne se colle pas à la dernière" \
  "$RANGE | A=1 B=deux PRIVATE_KEY_JWK_BASE64=x C=trois " "$(etat) | $(tr '\n' ' ' < .env)"

monter genere
template_sur_origine 'A=1 # a\nB=deux\nPRIVATE_KEY_JWK_BASE64= # clé\nCLE_GENEREE= # clé\n'
refuse "une clé qui se génère n'est pas recopiée vide de son template" "se génère" \
  "code 1 ; étape cleaning ; worktrees 1 ; branches main  ; distantes main  ; tags "

monter arguments
"$SCRIPT" OOTS-x 12 > "$R/sortie" 2>&1
CODE=$?
verifier "un ticket illisible est refusé avant tout" "1 ; 1" "$CODE ; $(grep -c '^ÉCART : ticket illisible' "$R/sortie")"

if [ "$ECHECS" -eq 0 ]; then echo "tout passe"; else echo "$ECHECS échec(s)"; fi
[ "$ECHECS" -eq 0 ]
