#!/bin/sh
# Déclarée par `.claude/settings.json`.
#
# Statusline : une ligne disant ce que la session fait, indices du pied de
# page compris — et une seconde, seulement quand des ouvriers dorment.
#
# Le panneau d'agents masque une ligne inactive 30 s après que *tout* le
# panneau s'est endormi, et un ouvrier passe l'essentiel d'une passe de revue
# endormi à attendre ses relecteurs. Cette ligne-là, elle, ne se cache jamais.
#
# Les ouvriers et leur état, `ouvriers.sh` les lit ; cette ligne-ci ne fait
# que les mettre en forme.

# Une statusline personnalisée éteint les indices du pied de page (`esc to
# interrupt`, `? for shortcuts`…) et aucun réglage ne les rallume : on les
# réimprime donc soi-même, au bout de la première ligne. Libellés verbatim,
# ce sont ceux que Claude Code affiche — à éditer ici pour en ajouter ou en
# retirer (`shift+tab for permission modes` est le troisième).
INDICES='? for shortcuts · esc to interrupt'

ENTREE=$(cat)

# Diagnostic : tant que le fichier témoin existe, on garde la dernière entrée
# reçue — c'est la seule façon de savoir ce que le harnais passe vraiment.
[ -f ~/.claude/.statusline-debug ] \
  && printf '%s\n' "$ENTREE" > ~/.claude/.statusline-derniere-entree.json
lire() { printf '%s' "$ENTREE" | jq -r "$1 // empty" 2>/dev/null; }

# Les pourcentages arrivent en flottants — `44.381909…` —, et l'arrondi n'est
# pas qu'une affaire d'affichage : `[ 44.38 -ge 90 ]` n'est pas une comparaison
# valide en shell, si bien que la teinte d'alerte ne s'allumait jamais.
lire_pourcent() { printf '%s' "$ENTREE" | jq -r "($1 // empty) | round" 2>/dev/null; }

MODELE=$(lire '.model.display_name')
CONTEXTE=$(lire_pourcent '.context_window.used_percentage')
TRANSCRIPT=$(lire '.transcript_path')
RACINE=$(lire '.workspace.current_dir')
SEMAINE=$(lire_pourcent '.rate_limits.seven_day.used_percentage')
REMISE_A=$(lire '.rate_limits.seven_day.resets_at')
FENETRE=$(lire_pourcent '.rate_limits.five_hour.used_percentage')
FENETRE_REMISE_A=$(lire '.rate_limits.five_hour.resets_at')

BRANCHE=$(git -C "${RACINE:-.}" branch --show-current 2>/dev/null)

# --- première ligne : où l'on est ---
LIGNE1="${MODELE:-?}"
[ -n "$BRANCHE" ] && LIGNE1="$LIGNE1 · $BRANCHE"
[ -n "$CONTEXTE" ] && LIGNE1="$LIGNE1 · ${CONTEXTE}% context"

# Two usage windows, five hours and a week, each shown only when the harness
# passes it. The colour carries the alert, so the number need not be read.
#
# The harness gives what has been *used*; the line shows what is *left*, which
# is the question one asks before launching a batch. Keep the two apart: read
# `used_percentage` as a remainder and a 31 reads as a window nearly gone when
# two thirds of it are still there.
teinte() {
  if [ "$1" -le 10 ]; then printf '\033[31m'
  elif [ "$1" -le 25 ]; then printf '\033[33m'
  fi
}

# Rounded up to the minute: "0 min" during the last fifty seconds would
# announce a reset that has already happened.
remise() {
  [ -n "$1" ] || return 0
  SECONDES=$(( $1 - $(date +%s) ))
  MINUTES=$(( (SECONDES + 59) / 60 ))
  if [ "$SECONDES" -le 0 ]; then :
  elif [ "$MINUTES" -lt 60 ]; then printf ', %s min left' "$MINUTES"
  elif [ "$MINUTES" -lt 1440 ]; then printf ', %sh %smin left' $(( MINUTES / 60 )) $(( MINUTES % 60 ))
  else printf ', %sd %sh left' $(( MINUTES / 1440 )) $(( MINUTES % 1440 / 60 ))
  fi
}

# The five-hour window goes green, yellow, orange, red as it fills, so the eye
# reads how much is left without the number; the week keeps the alert-only
# colours above, red in its last tenth.
teinte_fenetre() {
  if [ "$1" -le 10 ]; then printf '\033[31m'
  elif [ "$1" -le 25 ]; then printf '\033[38;5;208m'
  elif [ "$1" -le 50 ]; then printf '\033[33m'
  else printf '\033[32m'
  fi
}

credit() {
  CREDIT=$(( 100 - $1 ))
  TEINTE=$(teinte "$CREDIT")
  [ -n "$4" ] && [ "$CREDIT" -gt 10 ] && TEINTE="$4"
  [ -n "$TEINTE" ] && NEUTRE=$(printf '\033[0m') || NEUTRE=''
  printf '%s%s%%%s%s%s' "$TEINTE" "$CREDIT" "${2:+ $2}" "$(remise "$3")" "$NEUTRE"
}

# The five-hour window cuts every agent mid-turn when it runs dry, so the line
# says when it will, if that comes before the reset. Not in the first twenty
# minutes, when one review pass sets any pace.
#
# The pace is an exponential moving average: each point spent weighs half as
# much every thirty minutes, normalised over the time since the window opened,
# so it starts as the plain mean and then leans on the present. Replayed on the
# windows of 2026-11-16 to 2026-12-17, it forecast better than the mean since
# opening and than the last half hour alone.
# `.claude/skills/mesurer-les-jetons/prevision.py` applies the same formula to
# the transcripts: change one, change the other. It also drops the spend of
# agents that have stopped, which a percentage cannot tell apart: reading the
# transcripts takes five seconds, too long for a tick, so the line can still
# say "dry at" for a fleet that has paused.
#
# The payload gives only the percentage, so the rises are kept in a file
# outside the repository, emptied when the reset time changes: at most one
# line per point of the window, shared by every session of the account. What
# the first reading of a window found already spent is spread evenly since the
# opening, the only assumption that adds no pace of its own.
RELEVES="${TMPDIR:-/tmp}/statusline-cinq-heures-$(id -u).tsv"
DEMI_VIE=1800

a_sec() {
  [ -n "$2" ] && [ "$1" -gt 0 ] || return 0
  MAINTENANT=$(date +%s)
  OUVERTURE=$(( $2 - 18000 ))
  if [ "$(head -n 1 "$RELEVES" 2>/dev/null)" != "$2" ]; then
    printf '%s\n%s\t%s\n' "$2" "$MAINTENANT" "$1" > "$RELEVES.$$" && mv "$RELEVES.$$" "$RELEVES"
  elif [ "$1" -gt "$(tail -n 1 "$RELEVES" | cut -f 2)" ] 2>/dev/null; then
    printf '%s\t%s\n' "$MAINTENANT" "$1" >> "$RELEVES"
  fi
  [ $(( MAINTENANT - OUVERTURE )) -ge 1200 ] || return 0
  A_SEC=$(awk -F '\t' -v t="$MAINTENANT" -v o="$OUVERTURE" -v d="$DEMI_VIE" -v p="$1" '
    function poids(s) { return 2 ^ (-(t - s) / d) }
    NR == 2 && $1 > o { somme = $2 / ($1 - o) * d / log(2) * (poids($1) - poids(o)); avant = $2; next }
    NR > 1 && $2 > avant { somme += ($2 - avant) * poids($1); avant = $2 }
    END {
      rythme = somme / (d / log(2) * (1 - 2 ^ (-(t - o) / d)))
      if (rythme > 0) printf "%.0f", t + (100 - p) / rythme
    }' "$RELEVES")
  [ -n "$A_SEC" ] && [ "$A_SEC" -lt "$2" ] || return 0
  printf '\033[31m, dry at %s\033[0m' "$(date -d "@$A_SEC" +%H:%M 2>/dev/null || date -r "$A_SEC" +%H:%M)"
}

[ -n "$FENETRE" ] && LIGNE1="$LIGNE1 · $(credit "$FENETRE" '' "$FENETRE_REMISE_A" "$(teinte_fenetre $(( 100 - FENETRE )))")$(a_sec "$FENETRE" "$FENETRE_REMISE_A")"
[ -n "$SEMAINE" ] && LIGNE1="$LIGNE1 · $(credit "$SEMAINE" week "$REMISE_A")"

# Les indices ferment la ligne, en gris : ils sont toujours vrais, donc ne
# doivent jamais concurrencer ce qui change.
[ -n "$INDICES" ] && LIGNE1="$LIGNE1 $(printf '\033[2m')· ${INDICES}$(printf '\033[0m')"

printf '%s\n' "$LIGNE1"

# --- seconde ligne, s'il y a lieu : les ouvriers rendus ou endormis ---
[ -n "$TRANSCRIPT" ] || exit 0

RENDUS=""
ENDORMIS=""
UN_ACTIF=""
TAB=$(printf '\t')

while IFS="$TAB" read -r TICKET ETAT LIBELLE ETAPE DEPUIS_S AGENT ACTIVITE; do
  case "$ETAT" in
    rendu)   RENDUS="$RENDUS  ⚒ $TICKET ($LIBELLE)" ;;
    # Celui qui vient d'agir est affiché par le panneau d'agents : ne pas le
    # redoubler ici. Et tant qu'un seul travaille, le panneau ne masque aucune
    # ligne — c'est sa règle, il n'escamote qu'une fois *tout* endormi. Les
    # endormis ne servent donc qu'au cas où plus rien n'est affiché en dessous.
    actif)   UN_ACTIF=1 ;;
    endormi) ENDORMIS="$ENDORMIS  ⚒ $TICKET (asleep $(( DEPUIS_S / 60 )) min)" ;;
  esac
done <<FIN
$("$(dirname "$0")/ouvriers.sh" "$TRANSCRIPT" "${RACINE:-.}")
FIN

[ -n "$UN_ACTIF" ] && ENDORMIS=""
OUVRIERS="$RENDUS$ENDORMIS"
[ -n "$OUVRIERS" ] && printf '%s\n' "$(printf '%s' "$OUVRIERS" | sed 's/^  //')"

exit 0
