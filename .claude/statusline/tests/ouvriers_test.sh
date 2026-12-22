#!/bin/sh
# Rejoue `ouvriers.sh` sur des transcripts réels du 2026-12-22, réduits
# (invites tronquées, blocs superflus retirés) : un ouvrier qui a rendu ÉCRAN (OOTS-497), un
# ouvrier qui a rendu INTERROMPU puis dit « Rangé. » (OOTS-486), un
# `harness-engineer` dont l'invite s'ouvre sur « OOTS-506 », et un `tdd-nerd`
# sans ticket.
#
# Usage : .claude/statusline/tests/ouvriers_test.sh   (rend 0 si tout passe)

ICI=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$ICI/../ouvriers.sh"
BANC=$(mktemp -d) || exit 1
trap 'rm -rf "$BANC"' EXIT

PROJET="$BANC/config/projects/essai"
mkdir -p "$PROJET" "$BANC/depot/.claude/etapes" || exit 1
cp -R "$ICI/transcripts/session-essai" "$PROJET/" || exit 1
: > "$PROJET/session-essai.jsonl"
git -C "$BANC/depot" init -q || exit 1
SOUS_AGENTS="$PROJET/session-essai/subagents"
ETAPES="$BANC/depot/.claude/etapes"
export CLAUDE_CONFIG_DIR="$BANC/config"

# Les dates de fichier font l'état : deux heures pour tous, sauf le
# harness-engineer, qui vient d'agir.
touch -d '2 hours ago' "$SOUS_AGENTS"/*.jsonl
touch "$SOUS_AGENTS/agent-a22316fa3d8a66540.jsonl"
# Une étape déclarée bien avant le verdict d'OOTS-497, quel que soit le fuseau.
echo screen > "$ETAPES/OOTS-497"
touch -d '2020-01-01 00:00 UTC' "$ETAPES/OOTS-497"
echo merged > "$ETAPES/OOTS-486"

lancer() { "$SCRIPT" "$@" | cut -f1-4,6,8; }

ECHECS=0
verifier() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "ÉCHEC $1"
    printf '  attendu :\n%s\n  obtenu :\n%s\n' "$2" "$3"
    ECHECS=$((ECHECS + 1))
  fi
}

T=$(printf '\t')
OOTS_497="OOTS-497${T}rendu${T}screen to review${T}screen${T}a81df8643a5e0e8b0${T}ouvrier"
OOTS_506="OOTS-506${T}actif${T}Harnais : OOTS-506 analyse des jetons${T}-${T}a22316fa3d8a66540${T}harness-engineer"
TDD="-${T}endormi${T}Panorama TDD réutilisation type${T}-${T}aaaed3a26ce4dfe4c${T}tdd-nerd"

verifier "sans --tous, les seuls ouvriers, ni le merged ni le harness-engineer de son ticket" \
  "$OOTS_497" \
  "$(lancer session-essai "$BANC/depot")"

verifier "avec --tous, chaque agent sauf l'ouvrier merged, avec son type, et le ticket d'un agent qui n'est pas un ouvrier" \
  "$(printf '%s\n' "$OOTS_506" "$OOTS_497" "$TDD")" \
  "$(lancer --tous session-essai "$BANC/depot")"

verifier "les agents nommés sont les seuls lus, dans l'ordre donné, un inconnu ignoré" \
  "$(printf '%s\n' "$TDD" "$OOTS_506")" \
  "$(lancer --tous session-essai "$BANC/depot" aaaed3a26ce4dfe4c a0000000000000000 a22316fa3d8a66540)"

verifier "l'activité d'un agent qui vient d'agir, sans espace en trop, et rien pour un agent muet depuis plus d'une heure" \
  "$(printf '%s\n' "mcp__linear__PostComment" "-")" \
  "$("$SCRIPT" --tous session-essai "$BANC/depot" a22316fa3d8a66540 aaaed3a26ce4dfe4c | cut -f7)"

# Une étape déclarée après le verdict prime sur lui.
touch "$ETAPES/OOTS-497"
verifier "une étape déclarée après le verdict prend sa place" \
  "OOTS-497${T}rendu${T}screen${T}screen${T}a81df8643a5e0e8b0${T}ouvrier" \
  "$(lancer session-essai "$BANC/depot" a81df8643a5e0e8b0)"

echo plan > "$ETAPES/OOTS-486"
touch -d '2020-01-01 00:00 UTC' "$ETAPES/OOTS-486"
verifier "un verdict suivi d'un dernier mot reste lu, avec l'étape déclarée avant lui" \
  "OOTS-486${T}rendu${T}to resume${T}plan${T}a546b94404e689c9a${T}ouvrier" \
  "$(lancer session-essai "$BANC/depot" a546b94404e689c9a)"

# Un transcript sans `meta.json` à côté.
cp "$SOUS_AGENTS/agent-a22316fa3d8a66540.jsonl" "$SOUS_AGENTS/agent-a00000000000000f1.jsonl"
verifier "sans meta.json, l'invite qui s'ouvre sur un ticket fait l'ouvrier, sans verdict ni étape, de type inconnu" \
  "OOTS-506${T}actif${T}-${T}-${T}a00000000000000f1${T}-" \
  "$(lancer session-essai "$BANC/depot" a00000000000000f1)"

verifier "une session introuvable, sans agent nommé : rien, et 0" \
  "0:" \
  "$("$SCRIPT" --tous inconnue "$BANC/depot" 2>&1; echo "$?:")"

verifier "une session introuvable quand on nomme des agents : un code non nul, et pourquoi" \
  "ouvriers.sh : session inconnue introuvable
4" \
  "$("$SCRIPT" --tous inconnue "$BANC/depot" a22316fa3d8a66540 2>&1; echo "$?")"

: > "$PROJET/sans-sous-agents.jsonl"
verifier "une session sans répertoire de sous-agents, quand on nomme des agents : un code non nul, et pourquoi" \
  "ouvriers.sh : $PROJET/sans-sous-agents/subagents absent
4" \
  "$("$SCRIPT" --tous sans-sous-agents "$BANC/depot" a22316fa3d8a66540 2>&1; echo "$?")"

verifier "une session sans répertoire de sous-agents, sans agent nommé : rien, et 0" \
  "0:" \
  "$("$SCRIPT" --tous sans-sous-agents "$BANC/depot" 2>&1; echo "$?:")"

verifier "sans jq, un code non nul, et pourquoi" \
  "ouvriers.sh : jq introuvable
127" \
  "$(PATH=/nonexistent "$SCRIPT" --tous session-essai "$BANC/depot" 2>&1; echo "$?")"

# `merged` retire un ouvrier, jamais un autre agent lancé sur le même ticket.
echo merged > "$ETAPES/OOTS-506"
verifier "un agent qui n'est pas un ouvrier reste listé quand l'étape de son ticket dit merged" \
  "$OOTS_506" \
  "$(lancer --tous session-essai "$BANC/depot" a22316fa3d8a66540)"

printf '{"agentTy' > "$SOUS_AGENTS/agent-a00000000000000f1.meta.json"
verifier "un meta.json illisible ne fait pas un ouvrier : absent sans --tous, de type inconnu avec" \
  "|OOTS-506${T}actif${T}-${T}-${T}a00000000000000f1${T}?" \
  "$(lancer session-essai "$BANC/depot" a00000000000000f1)|$(lancer --tous session-essai "$BANC/depot" a00000000000000f1)"

[ "$ECHECS" -eq 0 ]
