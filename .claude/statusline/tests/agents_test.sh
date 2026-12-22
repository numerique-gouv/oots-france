#!/bin/sh
# Rejoue `agents.sh` sur des transcripts réels du 2026-12-22, réduits
# (invites tronquées, blocs superflus retirés) : un ouvrier qui a rendu ÉCRAN (OOTS-497), un
# ouvrier qui a rendu INTERROMPU puis dit « Rangé. » (OOTS-486), un
# `harness-engineer` dont l'invite s'ouvre sur « OOTS-506 », et un `tdd-nerd`
# sans ticket. Le planner et le nettoyeur sont faits du transcript d'OOTS-497.
#
# Usage : .claude/statusline/tests/agents_test.sh   (rend 0 si tout passe)

ICI=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$ICI/../agents.sh"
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
export XDG_CACHE_HOME="$BANC/cache"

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

# Le tdd-nerd a été lancé par un spec-nerd : sans agent nommé, il n'est pas lu.
verifier "avec --tous, chaque agent du premier niveau sauf l'ouvrier merged, avec son type, et le ticket d'un agent qui n'est pas un ouvrier" \
  "$(printf '%s\n' "$OOTS_506" "$OOTS_497")" \
  "$(lancer --tous session-essai "$BANC/depot")"

verifier "un agent d'un niveau plus bas est lu quand on le nomme" \
  "$TDD" \
  "$(lancer --tous session-essai "$BANC/depot" aaaed3a26ce4dfe4c)"

# Un transcript qui n'a pas bougé n'est pas relu : la garde fait foi, même fausse.
GARDE=$(ls "$BANC"/cache/oots-agents/*/session-essai/a81df8643a5e0e8b0)
sed -i '2s/.*/OOTS-1/' "$GARDE"
verifier "un transcript qui n'a pas bougé depuis l'appel précédent n'est pas relu" \
  "OOTS-1" \
  "$(lancer --tous session-essai "$BANC/depot" a81df8643a5e0e8b0 | cut -f1)"
printf '\n' >> "$SOUS_AGENTS/agent-a81df8643a5e0e8b0.jsonl"
verifier "un transcript qui a bougé est relu" \
  "OOTS-497" \
  "$(lancer --tous session-essai "$BANC/depot" a81df8643a5e0e8b0 | cut -f1)"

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
  "agents.sh : session inconnue introuvable
4" \
  "$("$SCRIPT" --tous inconnue "$BANC/depot" a22316fa3d8a66540 2>&1; echo "$?")"

: > "$PROJET/sans-sous-agents.jsonl"
verifier "une session sans répertoire de sous-agents, quand on nomme des agents : un code non nul, et pourquoi" \
  "agents.sh : $PROJET/sans-sous-agents/subagents absent
4" \
  "$("$SCRIPT" --tous sans-sous-agents "$BANC/depot" a22316fa3d8a66540 2>&1; echo "$?")"

verifier "une session sans répertoire de sous-agents, sans agent nommé : rien, et 0" \
  "0:" \
  "$("$SCRIPT" --tous sans-sous-agents "$BANC/depot" 2>&1; echo "$?:")"

verifier "sans jq, un code non nul, et pourquoi" \
  "agents.sh : jq introuvable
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

# Une session dont aucun agent n'en a lancé un autre.
mkdir -p "$PROJET/premier-niveau/subagents"
cp "$SOUS_AGENTS"/agent-a22316fa3d8a66540.* "$PROJET/premier-niveau/subagents/"
: > "$PROJET/premier-niveau.jsonl"
verifier "sans agent d'un niveau plus bas, chaque agent du premier niveau est lu" \
  "a22316fa3d8a66540" \
  "$("$SCRIPT" --tous premier-niveau "$BANC/depot" | cut -f6)"

# L'activité ne sort qu'avec --tous, même pour un ouvrier qui vient d'agir.
touch "$SOUS_AGENTS/agent-a81df8643a5e0e8b0.jsonl"
verifier "l'activité d'un ouvrier qui vient d'agir : affichée avec --tous, - sans" \
  "SendMessage|-" \
  "$("$SCRIPT" --tous session-essai "$BANC/depot" a81df8643a5e0e8b0 | cut -f7)|$("$SCRIPT" session-essai "$BANC/depot" a81df8643a5e0e8b0 | cut -f7)"

# Un outil sans description : son nom et la première ligne de sa cible.
cp "$SOUS_AGENTS/agent-aaaed3a26ce4dfe4c.jsonl" "$SOUS_AGENTS/agent-a00000000000000f2.jsonl"
printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"/a/b\nc"}}]}}' >> "$SOUS_AGENTS/agent-a00000000000000f2.jsonl"
verifier "l'activité d'un outil sans description : son nom et la première ligne de sa cible" \
  "Read /a/b" \
  "$("$SCRIPT" --tous session-essai "$BANC/depot" a00000000000000f2 | cut -f7)"

# Les trois rôles qui portent un ticket, faits du transcript d'OOTS-497 : un
# autre ticket, un autre type, un autre verdict en dernier mot.
role() {  # role <agent> <ticket> <type> <verdict>
  sed "1s/OOTS-497/$2/" "$SOUS_AGENTS/agent-a81df8643a5e0e8b0.jsonl" > "$SOUS_AGENTS/agent-$1.jsonl"
  printf '{"type":"assistant","timestamp":"2026-12-22T17:00:00Z","message":{"content":[{"type":"text","text":"%s\\nTicket : %s"}]}}\n' "$4" "$2" >> "$SOUS_AGENTS/agent-$1.jsonl"
  printf '{"agentType":"%s","description":"%s %s"}\n' "$3" "$3" "$2" > "$SOUS_AGENTS/agent-$1.meta.json"
}
role a00000000000000f3 OOTS-901 planner PLANIFIÉ
role a00000000000000f4 OOTS-902 nettoyeur RANGÉ
role a00000000000000f5 OOTS-903 nettoyeur BLOQUÉ
role a00000000000000f6 OOTS-904 contradicteur BLOQUÉ
echo cleaning > "$ETAPES/OOTS-902"
echo cleaning > "$ETAPES/OOTS-903"
touch -d '2020-01-01 00:00 UTC' "$ETAPES/OOTS-902" "$ETAPES/OOTS-903"
verifier "un planner et un nettoyeur se lisent comme un ouvrier, avec leur verdict et leur type ; un autre type sur un ticket, non" \
  "$(printf '%s\n' "OOTS-901${T}rendu${T}plan to implement${T}-${T}a00000000000000f3${T}planner" "OOTS-902${T}rendu${T}cleaned${T}cleaning${T}a00000000000000f4${T}nettoyeur" "OOTS-903${T}rendu${T}blocked${T}cleaning${T}a00000000000000f5${T}nettoyeur")" \
  "$(lancer session-essai "$BANC/depot" a00000000000000f3 a00000000000000f4 a00000000000000f5 a00000000000000f6)"

echo merged > "$ETAPES/OOTS-902"
verifier "le nettoyeur d'un ticket merged n'est plus listé" \
  "" \
  "$(lancer session-essai "$BANC/depot" a00000000000000f4)"
rm -f "$SOUS_AGENTS"/agent-a00000000000000f[3-6].*

# Un cache impossible à créer : le script le dit, et lit sans lui.
: > "$BANC/fichier"
verifier "un cache impossible à créer : la même liste, et pourquoi sur la sortie d'erreur" \
  "$(lancer --tous session-essai "$BANC/depot")|agents.sh : cache $BANC/fichier/oots-agents/" \
  "$(XDG_CACHE_HOME="$BANC/fichier" lancer --tous session-essai "$BANC/depot" 2>"$BANC/erreur")|$(sed 's|oots-agents/.*|oots-agents/|' "$BANC/erreur")"

# Un script modifié ne sert pas la garde de l'ancien, même fausse.
GARDE=$(ls "$BANC"/cache/oots-agents/*/session-essai/a22316fa3d8a66540)
sed -i '2s/.*/OOTS-1/' "$GARDE"
{ cat "$SCRIPT"; echo '# modifié'; } > "$BANC/agents.sh"
verifier "un script modifié relit les transcripts que l'ancien avait gardés" \
  "OOTS-1|OOTS-506" \
  "$("$SCRIPT" --tous session-essai "$BANC/depot" a22316fa3d8a66540 | cut -f1)|$(sh "$BANC/agents.sh" --tous session-essai "$BANC/depot" a22316fa3d8a66540 | cut -f1)"

[ "$ECHECS" -eq 0 ]
