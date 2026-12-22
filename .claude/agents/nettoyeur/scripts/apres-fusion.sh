#!/bin/sh
# Range un ticket après la fusion de sa PR : les gestes d'après-merge de
# CLAUDE.md § Git conventions, chacun vérifié, dans cet ordre :
#
#   1. la PR est MERGED, chaque check de sa tête est vert, sa branche est
#      celle du ticket, sa tête est dans origin/main ;
#   2. le worktree de la branche, s'il est sous .worktrees/ : rien de non
#      commité, rien qui ne soit fusionné, config/master.key et les clés de
#      config/credentials recopiées au checkout principal, la pile arrêtée avec
#      ses volumes, puis le worktree supprimé ;
#   3. la branche locale, sa copie pr-<n> et la branche distante supprimées,
#      chacune après avoir vérifié qu'elle est dans origin/main ; les tags
#      sauvegarde-oots-<n>… supprimés, leur SHA écrit pour qui voudrait les
#      recréer ;
#   4. le checkout principal avancé sur origin/main, puis `make check-env` et ses
#      deux réponses : une variable manquante reçoit la valeur de son template,
#      une variable que le template ne déclare plus est supprimée ;
#   5. `merged` dans .claude/etapes/OOTS-<n>.
#
# Au premier écart, il s'arrête sans rien faire de plus, dit lequel sur la
# sortie d'erreur (« ÉCART : … ») et rend 1 : ce qui reste est à un humain ou à
# l'orchestrateur. Rejoué après correction, il reprend où il s'était arrêté, ce
# qui est déjà fait étant constaté et sauté. Il ne force rien : ni
# `git worktree remove --force`, ni `rm -rf`, ni `git push --force`. L'étape
# `cleaning` reste écrite après un écart : le ticket est à moitié rangé.
#
# Le statut Linear `Done` n'est pas ici : l'agent `nettoyeur` le pose quand ce
# script a rendu 0.
#
# Usage : apres-fusion.sh OOTS-<n> <numéro de PR>

set -eu

ecart() {
  printf 'ÉCART : %s\n' "$*" >&2
  exit 1
}
fait() {
  printf '✓ %s\n' "$*"
}

[ $# -eq 2 ] || ecart "usage : apres-fusion.sh OOTS-<n> <numéro de PR>"
TICKET=$1
PR=${2#\#}
case $TICKET in OOTS-[0-9]*) ;; *) ecart "ticket illisible : $TICKET" ;; esac
N=${TICKET#OOTS-}
case $N in *[!0-9]*) ecart "ticket illisible : $TICKET" ;; esac
case $PR in '' | *[!0-9]*) ecart "numéro de PR illisible : $2" ;; esac

PRINCIPAL=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || ecart "pas de dépôt git sous $(pwd)"
PRINCIPAL=$(dirname "$PRINCIPAL")
cd "$PRINCIPAL"

# 1. La fusion, avant tout le reste : le 2026-12-22, le worktree d'OOTS-503 a
# été supprimé dans la même commande que le merge, sans regarder s'il avait réussi.
INFO=$(gh pr view "$PR" --json state,headRefName,headRefOid --jq '[.state, .headRefName, .headRefOid] | @tsv') \
  || ecart "gh pr view $PR a échoué"
TAB=$(printf '\t')
ETAT=${INFO%%"$TAB"*}
RESTE=${INFO#*"$TAB"}
BRANCHE=${RESTE%%"$TAB"*}
TETE=${RESTE#*"$TAB"}
[ "$ETAT" = MERGED ] || ecart "la PR #$PR est $ETAT, pas MERGED : rien n'est rangé"
# Toute PR attend sa CI verte (CLAUDE.md § Git conventions) : une CI rouge,
# absente ou encore en cours au moment où le script tourne se voit ici au lieu
# de se ranger.
ROUGES=$(gh pr view "$PR" --json statusCheckRollup --jq '
  if (.statusCheckRollup | length) == 0 then "aucun check"
  else [.statusCheckRollup[]
        | ((.conclusion // "") as $c | if $c == "" then (.state // .status // "?") else $c end) as $e
        | select(["SUCCESS", "NEUTRAL", "SKIPPED"] | index($e) | not)
        | "\(.name // .context) : \($e)"] | join(", ")
  end') || ecart "gh pr view $PR a échoué"
[ -z "$ROUGES" ] || ecart "la PR #$PR a été fusionnée sans CI verte ($ROUGES) : rien n'est rangé. Une CI encore en cours se rattend, puis relancer ; un check rouge est entré dans main et revient à l'utilisateur"
case $BRANCHE in
  oots-"$N"-*) ;;
  *) ecart "la branche de la PR #$PR, $BRANCHE, n'est pas une branche de $TICKET (oots-$N-…)" ;;
esac
git fetch -q -p origin || ecart "git fetch origin a échoué"
git merge-base --is-ancestor "$TETE" origin/main 2>/dev/null \
  || ecart "la tête de la PR #$PR ($TETE) n'est pas dans origin/main"
fait "PR #$PR fusionnée, branche $BRANCHE, tête $TETE dans origin/main"

mkdir -p .claude/etapes
printf 'cleaning\n' > ".claude/etapes/$TICKET"

# Une branche, locale ou distante : supprimée seulement si ce qu'elle désigne
# est dans origin/main.
dans_main() {
  git merge-base --is-ancestor "$(git rev-parse "$1")" origin/main 2>/dev/null
}

# 2. Le worktree de la branche, s'il en reste un.
WT=$(git worktree list --porcelain | awk -v b="branch refs/heads/$BRANCHE" '/^worktree /{w=substr($0, 10)} $0 == b {print w}')
if [ -n "$WT" ] && [ ! -d "$WT" ]; then
  # Un dossier effacé à la main laisse la branche « utilisée » : git branch -D refuserait.
  git worktree prune || ecart "git worktree prune a échoué"
  fait "worktree $WT disparu, oublié de git"
elif [ -n "$WT" ]; then
  # Le checkout principal, ou un dossier hors de .worktrees/, n'est pas à ce
  # script : docker compose down -v y détruirait la pile de référence.
  case $WT in
    "$PRINCIPAL"/.worktrees/?*) ;;
    *) ecart "$BRANCHE est extraite dans $WT, hors de $PRINCIPAL/.worktrees/ : rien n'y est rangé" ;;
  esac
  ICI=$(git -C "$WT" rev-parse HEAD) || ecart "$WT illisible"
  [ "$ICI" = "$TETE" ] || ecart "$WT est sur $ICI, la PR a été fusionnée sur $TETE : des commits n'ont pas été fusionnés"
  SALE=$(git -C "$WT" status --porcelain) || ecart "git status a échoué dans $WT"
  [ -z "$SALE" ] || ecart "$WT a du travail non commité :
$SALE"

  # Les clés, dont la perte force à rechiffrer les credentials : les seuls
  # fichiers ignorés du worktree qui ne se régénèrent pas. Ses .env* sont des
  # copies aux ports décalés, à ne jamais recopier.
  for CLE in "$WT"/config/master.key "$WT"/config/credentials/*.key; do
    [ -e "$CLE" ] || continue
    ICI_CLE=${CLE#"$WT"/}
    if [ -e "$ICI_CLE" ]; then
      cmp -s "$CLE" "$ICI_CLE" || ecart "$CLE diffère de $PRINCIPAL/$ICI_CLE : laquelle garder n'est pas à ce script"
    else
      mkdir -p "$(dirname "$ICI_CLE")"
      cp -p "$CLE" "$ICI_CLE" || ecart "copie de $CLE impossible"
      fait "$ICI_CLE recopiée du worktree"
    fi
  done

  # La pile du worktree : docker compose y prend son nom de projet et ses
  # ports dans le répertoire et son .env.
  command -v docker >/dev/null || ecart "docker introuvable : la pile de $WT ne peut être ni arrêtée ni vérifiée"
  SORTIE=$(cd "$WT" && docker compose down -v --remove-orphans 2>&1) || ecart "docker compose down a échoué dans $WT :
$SORTIE"
  # Sa sortie d'erreur se tait : un avertissement de Compose y passerait pour un conteneur.
  RESTANTS=$(cd "$WT" && docker compose ps -a -q 2>/dev/null) || ecart "docker compose ps a échoué dans $WT"
  [ -z "$RESTANTS" ] || ecart "des conteneurs de $WT tournent encore : $RESTANTS"
  fait "pile de $WT arrêtée, volumes compris"

  SORTIE=$(git worktree remove "$WT" 2>&1) || ecart "git worktree remove $WT a refusé :
$SORTIE"
  fait "worktree $WT supprimé"
else
  fait "aucun worktree sur $BRANCHE"
fi

# 3. Les branches et les tags. pr-<n> est la copie qu'une revue tire de pull/<n>/head.
for B in "$BRANCHE" "pr-$PR"; do
  git show-ref -q --verify "refs/heads/$B" || continue
  dans_main "refs/heads/$B" || ecart "la branche locale $B porte des commits absents d'origin/main"
  git branch -q -D "$B" || ecart "git branch -D $B a échoué"
  fait "branche locale $B supprimée"
done

set +e
git ls-remote --exit-code origin "refs/heads/$BRANCHE" >/dev/null 2>&1
DISTANTE=$?
set -e
case $DISTANTE in
  0)
    # Un commit poussé après la fusion ne se perd pas : la suppression n'a lieu
    # que si la branche distante est encore là où le fetch l'a vue.
    SOMMET=$(git rev-parse -q --verify "refs/remotes/origin/$BRANCHE") \
      || ecart "la branche distante $BRANCHE existe mais le fetch ne l'a pas rapportée : relancer"
    dans_main "$SOMMET" || ecart "la branche distante $BRANCHE porte des commits absents d'origin/main"
    git push -q --force-with-lease="refs/heads/$BRANCHE:$SOMMET" origin --delete "$BRANCHE" \
      || ecart "suppression de la branche distante $BRANCHE refusée"
    fait "branche distante $BRANCHE supprimée"
    ;;
  2) fait "branche distante $BRANCHE déjà supprimée" ;;
  *) ecart "git ls-remote origin a échoué (code $DISTANTE)" ;;
esac

# Un tag de sauvegarde garde l'historique d'avant une refonte : ses commits ne
# sont jamais dans origin/main. La PR fusionnée, il ne sert plus ; son SHA,
# écrit ici, permet de le recréer tant que git gc n'a pas ramassé ses objets.
for T in $(git tag -l "sauvegarde-oots-$N" "sauvegarde-oots-$N-*"); do
  SHA_TAG=$(git rev-parse "refs/tags/$T^{commit}") || ecart "tag $T illisible"
  git tag -d "$T" >/dev/null || ecart "git tag -d $T a échoué"
  fait "tag $T supprimé (git tag $T $SHA_TAG pour le recréer)"
done

# 4. Les .env* du checkout principal contre ses templates, une fois le
# checkout sur origin/main : sinon les templates sont ceux d'avant la fusion.
[ "$(git branch --show-current)" = main ] || ecart "le checkout principal n'est pas sur main : make check-env lirait d'autres templates"
SORTIE=$(git merge -q --ff-only origin/main 2>&1) || ecart "le checkout principal ne peut pas avancer sur origin/main :
$SORTIE"

set +e
VERIF=$(make -s check-env 2>&1)
set -e
MANQUE=$(printf '%s\n' "$VERIF" | sed -n 's/^❌ Variables déclarées par \(.*\) et absentes de \(.*\) :\(.*\)$/\1\t\2\t\3/p')
ENTROP=$(printf '%s\n' "$VERIF" | sed -n 's/^⚠️ *Variables que \(.*\) porte et que .* ne déclare pas :\(.*\)$/\1\t\2/p')
AUTRES=$(printf '%s\n' "$VERIF" | grep '^❌' | grep -v '^❌ Variables déclarées par ' || true)
[ -z "$AUTRES" ] || ecart "make check-env :
$AUTRES"

# Dans les deux boucles qui suivent, écrites en pipe, ecart ne sort que du
# sous-shell : le pipeline rend alors 1, et set -e arrête le script.
if [ -n "$MANQUE" ]; then
  printf '%s\n' "$MANQUE" | while IFS="$TAB" read -r MODELE FICHIER VARIABLES; do
    for V in $VARIABLES; do
      # Une clé que prepare_environment.sh génère ne se recopie pas d'un template vide.
      ! grep -q "^$V=\$(" scripts/ci/prepare_environment.sh \
        || ecart "$V manque à $FICHIER et se génère (scripts/ci/prepare_environment.sh) : à faire à la main"
      VALEUR=$(sed -n "s/^$V=//p" "$MODELE" | head -n 1)
      # Une dernière ligne sans saut de ligne recevrait la variable à sa suite.
      if [ -s "$FICHIER" ] && [ -n "$(tail -c 1 "$FICHIER")" ]; then
        printf '\n' >> "$FICHIER"
      fi
      printf '%s=%s\n' "$V" "${VALEUR%% #*}" >> "$FICHIER"
      fait "$V ajoutée à $FICHIER, avec la valeur de $MODELE"
    done
  done
fi
if [ -n "$ENTROP" ]; then
  printf '%s\n' "$ENTROP" | while IFS="$TAB" read -r FICHIER VARIABLES; do
    for V in $VARIABLES; do
      sed -i "/^$V=/d" "$FICHIER"
      fait "$V retirée de $FICHIER, que son template ne déclare plus"
    done
  done
fi

set +e
VERIF=$(make -s check-env 2>&1)
CODE=$?
set -e
[ "$CODE" -eq 0 ] || ecart "make check-env échoue encore :
$VERIF"
case $VERIF in *⚠️*) ecart "make check-env avertit encore :
$VERIF" ;; esac
fait "make check-env : rien ne manque, rien n'est en trop"

# 5. Le dernier geste : il retire le ticket de la status line.
printf 'merged\n' > ".claude/etapes/$TICKET"
fait "$TICKET rangé"
