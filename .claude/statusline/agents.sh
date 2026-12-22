#!/bin/sh
# Les sous-agents d'une session, un par ligne, en TSV — ouvriers par défaut, tous avec `--tous` :
#   ticket  état  libellé  étape déclarée  secondes depuis le dernier geste  agent  activité  type
# L'état vaut `rendu` (le libellé dit le verdict, ou l'étape déclarée depuis),
# `actif` (un geste il y a moins de 45 s) ou `endormi`. Un champ vide vaut
# `-`, sans quoi `read` fondrait deux tabulations en une. Un ouvrier dont
# l'étape vaut `merged` n'est pas listé. L'agent est l'identifiant du
# sous-agent, celui de son transcript `agent-<id>.jsonl` et de `$.agent.list()`,
# par lequel le panneau ouvre sa vue. Le type est l'`agentType` que le harnais
# garde dans le `agent-<id>.meta.json` voisin du transcript : `-` sans lui,
# `?` s'il est présent mais illisible.
#
# Un ouvrier est un agent dont l'invite a une ligne qui commence par
# « OOTS-<n> » et dont le type, quand `meta.json` le donne, est l'un des trois
# rôles qui portent un ticket — `planner`, `ouvrier`, `nettoyeur` : un
# `harness-engineer` lancé sur un ticket ouvre lui aussi son invite par
# l'identifiant.
#
# L'activité est le dernier outil que l'agent a appelé, par la description
# qu'il lui a donnée, ou à défaut son nom et sa cible ; elle n'est affichée
# qu'avec `--tous`, et pour un agent qui a agi dans l'heure. `-` sinon. C'est une
# approximation du résumé que le panneau natif affiche : Claude Code l'écrit
# par une requête à part et ne le range ni dans le transcript ni dans ce qu'il
# expose à un mod.
#
# Avec `--tous`, les autres sous-agents sont listés aussi, mêlés aux
# ouvriers : ticket celui qui ouvre leur invite ou `-`, état `actif` ou
# `endormi`, et pour libellé le `description` que le lanceur a passé à l'appel
# `Agent`.
#
# Les agents nommés après le répertoire du dépôt sont les seuls lus, à
# n'importe quel niveau : le mod `ouvriers`, qui en fait un panneau, nomme ceux
# qu'il affiche. Sans agent nommé, seuls ceux du premier niveau sont lus. Quand
# on en nomme, une session ou un répertoire de sous-agents introuvables se
# disent sur la sortie d'erreur, avec un code non nul.
#
# Usage : agents.sh [--tous] <transcript de la session, ou son identifiant> [répertoire du dépôt [agent…]]

TOUS=''
[ "$1" = --tous ] && { TOUS=1; shift; }
SESSION=$1
RACINE=${2:-.}
[ $# -ge 2 ] && shift 2 || shift $#

# Sans jq, aucun ticket ni type ne serait lu, sans un mot.
command -v jq >/dev/null || { echo 'agents.sh : jq introuvable' >&2; exit 127; }

# Un identifiant de session se résout en son transcript, quel que soit le
# projet sous lequel le harnais l'a rangé.
TRANSCRIPT=$SESSION
if [ ! -f "$TRANSCRIPT" ]; then
  TRANSCRIPT=$(ls "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$SESSION".jsonl 2>/dev/null | head -1)
fi
introuvable() {
  [ $# -le 1 ] && exit 0
  echo "agents.sh : $1" >&2
  exit 4
}
[ -n "$TRANSCRIPT" ] || introuvable "session $SESSION introuvable" "$@"
# Le transcript est <projet>/<session>.jsonl, ses sous-agents <projet>/<session>/subagents.
SOUS_AGENTS="${TRANSCRIPT%.jsonl}/subagents"
[ -d "$SOUS_AGENTS" ] || introuvable "$SOUS_AGENTS absent" "$@"

# Le checkout principal, où l'étape se déclare : `.claude/` est git-ignored
# donc absent des worktrees. `--git-common-dir` vaut la même chose depuis
# n'importe lequel d'entre eux.
PRINCIPAL=$(git -C "$RACINE" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
[ -n "$PRINCIPAL" ] && PRINCIPAL=$(dirname "$PRINCIPAL")

MAINTENANT=$(date +%s)
TAB=$(printf '\t')

# Ce que le script tire d'un transcript ne change qu'avec lui : il le garde,
# par agent, sous la date et la taille du transcript et de son `meta.json`, et
# ne relit que ceux qui ont bougé depuis l'appel précédent.
# La somme du script entre dans le chemin : un script modifié ne sert pas ce
# que l'ancien a tiré des transcripts qui ne bougent plus.
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/oots-agents/$(cksum < "$0" | cut -d' ' -f1)/$(basename "$TRANSCRIPT" .jsonl)"
mkdir -p "$CACHE" 2>/dev/null && [ -w "$CACHE" ] || { echo "agents.sh : cache $CACHE non inscriptible, chaque transcript est relu" >&2; CACHE=''; }

activite() {
  [ -n "$TOUS" ] && [ "$2" -lt 3600 ] || { printf -- '-'; return; }
  printf '%s' "${ACTIVITE:--}"
}
# Ligne à ligne et `fromjson?` : la dernière ligne d'un transcript peut être
# en cours d'écriture, et un `-s` mourrait dessus.
lire_activite() {
  tail -20 "$1" 2>/dev/null | jq -rR 'fromjson? | select(.type=="assistant") | .message.content[]?
        | select(.type=="tool_use")
        | (.input.description // ([.name, ((.input.file_path // .input.pattern // .input.command // .input.skill // .input.url // "") | tostring | split("\n")[0])] | map(select(. != null and . != "")) | join(" ")))
        | gsub("[\t\r\n]"; " ") | .[0:200]' 2>/dev/null \
    | tail -1
}

# TICKET, META, LIGNE (le dernier verdict) et ACTIVITE d'un transcript,
# relus seulement s'il a changé depuis l'appel précédent.
relire() {
  CLE=$(stat -c '%Y %s' "$1" "${1%.jsonl}.meta.json" 2>/dev/null | tr '\n' ' ')
  GARDE="$CACHE/$AGENT"
  if [ -n "$CACHE" ] && [ -f "$GARDE" ]; then
    { IFS= read -r K; IFS= read -r TICKET; IFS= read -r META; IFS= read -r LIGNE; IFS= read -r ACTIVITE; } < "$GARDE"
    [ "$K" = "$CLE" ] && return
  fi
  # Premier tour = l'invite qu'on lui a passée. Une invite de plusieurs lignes
  # peut nommer d'autres tickets : seul compte le premier qui commence une ligne.
  TICKET=$(head -1 "$1" 2>/dev/null \
    | jq -r 'select(.type=="user") | (.message.content | if type=="string" then . else "" end)' 2>/dev/null \
    | grep -oE '^OOTS-[0-9]+' | head -1)
  META=$(jq -r '[.agentType // "", .description // ""] | map(gsub("[\t\r\n]"; " ")) | join("\t")' "${1%.jsonl}.meta.json" 2>/dev/null)
  # Un `meta.json` présent mais illisible (en cours d'écriture) ne fait pas
  # un ouvrier : le type reste inconnu, et l'agent sort de la liste des ouvriers.
  [ -z "$META" ] && [ -f "${1%.jsonl}.meta.json" ] && META="?$TAB"
  # Dernier bloc de texte : un des huit verdicts s'il a rendu la main, avec
  # l'instant où il l'a prononcé.
  LIGNE=$(tail -6 "$1" 2>/dev/null \
    | jq -rc 'select(.type=="assistant") | .timestamp as $t | .message.content[]? | select(.type=="text") | (($t // "") + "\t" + (.text | split("\n")[0]))' 2>/dev/null \
    | grep -E "$TAB(LIVRÉ|ÉCRAN|PLANIFIÉ|PLAN|ARBITRAGE|INTERROMPU|BLOQUÉ|RANGÉ)$" | tail -1)
  ACTIVITE=$(lire_activite "$1")
  # Écrit à côté puis renommé : un appel concurrent ne lit jamais une garde à moitié écrite.
  [ -n "$CACHE" ] || return 0
  { printf '%s\n' "$CLE" "$TICKET" "$META" "$LIGNE" "$ACTIVITE" > "$GARDE.$$" && mv -f "$GARDE.$$" "$GARDE"; } || rm -f "$GARDE.$$"
}

if [ $# -gt 0 ]; then
  TRANSCRIPTS=$(for A in "$@"; do printf '%s/agent-%s.jsonl\n' "$SOUS_AGENTS" "$A"; done)
else
  # Sans agent nommé, seuls ceux du premier niveau : les autres sont l'affaire
  # de l'agent qui les a lancés, et en sont les trois quarts (287 sur 379 le
  # 2026-12-22). Un seul grep les écarte, avant toute lecture.
  TRANSCRIPTS=$(ls "$SOUS_AGENTS"/agent-*.jsonl 2>/dev/null)
  SOUS=$(grep -l '"parentAgentId"' "$SOUS_AGENTS"/agent-*.meta.json 2>/dev/null | sed 's/\.meta\.json$/.jsonl/')
  # Sans agent d'un niveau plus bas, rien à écarter.
  [ -n "$SOUS" ] && TRANSCRIPTS=$(printf '%s\n' "$TRANSCRIPTS" | grep -vxF "$SOUS")
fi

printf '%s\n' "$TRANSCRIPTS" | while IFS= read -r F; do
  [ -f "$F" ] || continue
  AGENT=${F##*/agent-}
  AGENT=${AGENT%.jsonl}

  relire "$F"
  TYPE=${META%%"$TAB"*}
  DESCRIPTION=${META#*"$TAB"}

  case ${TYPE:-ouvrier} in planner | ouvrier | nettoyeur) ROLE_TICKET=1 ;; *) ROLE_TICKET='' ;; esac
  if [ -z "$ROLE_TICKET" ] || [ -z "$TICKET" ]; then
    [ -n "$TOUS" ] || continue
    DEPUIS_S=$(( MAINTENANT - $(stat -c %Y "$F" 2>/dev/null || echo "$MAINTENANT") ))
    if [ "$DEPUIS_S" -lt 45 ]; then ETAT=actif; else ETAT=endormi; fi
    printf '%s\t%s\t%s\t-\t%s\t%s\t%s\t%s\n' "${TICKET:--}" "$ETAT" "${DESCRIPTION:--}" "$DEPUIS_S" "$AGENT" "$(activite "$F" "$DEPUIS_S")" "${TYPE:--}"
    continue
  fi
  TYPE=${TYPE:--}

  ETAPE="$PRINCIPAL/.claude/etapes/$TICKET"
  DECLAREE=$(head -1 "$ETAPE" 2>/dev/null | tr -d '\r\n\t')

  # « merged » retire l'ouvrier de l'affichage : sa PR est fusionnée et ses
  # affaires rangées, il n'a plus rien à dire et sa ligne prendrait la place
  # de celle d'un vivant. Le script du nettoyeur l'écrit en dernier, après
  # `cleaning`.
  [ "$DECLAREE" = merged ] && continue

  DEPUIS_S=$(( MAINTENANT - $(stat -c %Y "$F" 2>/dev/null || echo "$MAINTENANT") ))

  VERDICT=''
  PRONONCE=''
  # Le test porte sur la ligne, jamais sur ce que `date` en tire : `date -d ""`
  # ne rend pas la main vide, GNU date lit la chaîne vide comme « aujourd'hui à
  # minuit ». Un ouvrier n'ayant rendu aucun verdict héritait donc de minuit,
  # que toute étape déclarée depuis dépasse — et il s'affichait en permanence,
  # sans jamais passer par la garde qui suit.
  if [ -n "$LIGNE" ]; then
    VERDICT=${LIGNE#*$TAB}
    PRONONCE=$(date -d "${LIGNE%%$TAB*}" +%s 2>/dev/null)
  fi

  # Une étape déclarée *après* que le verdict a été prononcé prime sur lui :
  # c'est la parole la plus fraîche, et c'est ce qui fait apparaître
  # « resolving conflicts » sur un ouvrier qui a rendu LIVRÉ et dont la PR a
  # divergé depuis. Comme un verdict, elle s'affiche sans délai.
  #
  # On compare à l'horodatage de la ligne du verdict, jamais à la date du
  # transcript : celle-ci avance au moindre outil, donc l'ouvrier qui reprend
  # son travail effacerait la déclaration qu'on vient d'écrire.
  DECLARE_A=$(stat -c %Y "$ETAPE" 2>/dev/null)
  if [ -n "$DECLAREE" ] && [ -n "$PRONONCE" ] && [ "${DECLARE_A:-0}" -gt "$PRONONCE" ]; then
    printf '%s\trendu\t%s\t%s\t%s\t%s\t%s\t%s\n' "$TICKET" "$DECLAREE" "$DECLAREE" "$DEPUIS_S" "$AGENT" "$(activite "$F" "$DEPUIS_S")" "$TYPE"
    continue
  fi

  # Un verdict, c'est l'ouvrier qui rend la main — et l'instant précis où on
  # le cherche des yeux. Il s'affiche donc sans délai.
  LIBELLE=''
  case "$VERDICT" in
    LIVRÉ)      LIBELLE='delivered' ;;
    ÉCRAN)      LIBELLE='screen to review' ;;
    PLANIFIÉ)   LIBELLE='plan to implement' ;;
    PLAN)       LIBELLE='plan to approve' ;;
    ARBITRAGE)  LIBELLE='waiting for answer' ;;
    INTERROMPU) LIBELLE='to resume' ;;
    BLOQUÉ)     LIBELLE='blocked' ;;
    RANGÉ)      LIBELLE='cleaned' ;;
  esac
  if [ -n "$LIBELLE" ]; then
    printf '%s\trendu\t%s\t%s\t%s\t%s\t%s\t%s\n' "$TICKET" "$LIBELLE" "${DECLAREE:--}" "$DEPUIS_S" "$AGENT" "$(activite "$F" "$DEPUIS_S")" "$TYPE"
    continue
  fi

  # Sans verdict, il travaille encore.
  if [ "$DEPUIS_S" -lt 45 ]; then ETAT=actif; else ETAT=endormi; fi
  printf '%s\t%s\t-\t%s\t%s\t%s\t%s\t%s\n' "$TICKET" "$ETAT" "${DECLAREE:--}" "$DEPUIS_S" "$AGENT" "$(activite "$F" "$DEPUIS_S")" "$TYPE"
done

exit 0
