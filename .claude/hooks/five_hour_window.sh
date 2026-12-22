#!/bin/sh
# Hook on the main session's agent launches (PostToolUse on Agent) and on what wakes it while a batch
# runs (UserPromptSubmit, which a background subagent's report also fires). It repeats, in one line of
# the model's context, the forecast of `mesurer-les-jetons/prevision.py` when that forecast admits no
# launch, and once more when a later forecast admits launches again, so that a line saying "no launch"
# never outlives the forecast it came from; otherwise it says nothing. The spending rule is the script's
# alone, and a threshold of the hook's own would contradict it. `reveil.py` writes the forecast it read
# into the same file, so the hook repeats what the last wake-up decided.
# Subagents (agent_id set) are left alone: the decision to launch belongs to the main session.
#
# The forecast reads every transcript of the window, eight seconds on 2026-12-21: too long to block a
# prompt. The hook answers from the last forecast if it is fresh enough, and refreshes it in the
# background when it is not, so the line may come one wake late, never a stale one.
FORECAST="${FIVE_HOUR_FORECAST:-${TMPDIR:-/tmp}/five-hour-forecast-$(id -u).txt}"
FRESH_S=300
SAID="$FORECAST.dit"   # what the hook last told the session: "aucun", or nothing
PREVISION="$(dirname "$0")/../skills/mesurer-les-jetons/prevision.py"

INPUT=$(cat)
[ -n "$(printf '%s' "$INPUT" | jq -r '.agent_id // empty' 2>/dev/null)" ] && exit 0
EVENT=$(printf '%s' "$INPUT" | jq -r '.hook_event_name // "PostToolUse"' 2>/dev/null)

NOW=${HOOK_NOW:-$(date +%s)}
AGE=$(( NOW - $(stat -c %Y "$FORECAST" 2>/dev/null || echo 0) ))
if [ "$AGE" -gt "$FRESH_S" ]; then
  # One refresh at a time; a lock older than two minutes belongs to a refresh that died.
  find "$FORECAST.lock" -maxdepth 0 -mmin +2 -exec rmdir {} \; 2>/dev/null
  if [ -z "$HOOK_NO_REFRESH" ] && mkdir "$FORECAST.lock" 2>/dev/null; then
    $(command -v setsid) sh -c 'python3 "$1" > "$2.$$" 2>&1; mv "$2.$$" "$2"; rmdir "$2.lock"' _ "$PREVISION" "$FORECAST" \
      </dev/null >/dev/null 2>&1 &
  fi
  exit 0
fi

if grep -q '^payload illisible' "$FORECAST"; then
  jq -nc --arg event "$EVENT" --arg line "Fenêtre de cinq heures illisible : $(head -n 1 "$FORECAST"). Lis-la par \`mesurer-les-jetons\` § 2 avant de lancer." \
    '{hookSpecificOutput: {hookEventName: $event, additionalContext: $line}}'
  exit 0
fi
AT=$(date -d "@$(stat -c %Y "$FORECAST")" +%H:%M)
LAUNCH=$(grep -m 1 '^lancer   aucun' "$FORECAST")
if [ -z "$LAUNCH" ]; then
  N=$(sed -n 's/^lancer *\([0-9][0-9]*\) agent.*/\1/p' "$FORECAST" | head -n 1)
  if [ -n "$N" ] && [ "$(cat "$SAID" 2>/dev/null)" = aucun ]; then
    rm -f "$SAID"
    LINE="Fenêtre de cinq heures, prévue à $AT : $N lancement(s) admis de nouveau ; la ligne « aucun lancement » d’avant ne vaut plus, la décision du dernier \`reveil.py\` fait foi."
    jq -nc --arg event "$EVENT" --arg line "$LINE" '{hookSpecificOutput: {hookEventName: $event, additionalContext: $line}}'
  fi
  exit 0
fi
echo aucun > "$SAID"
VERDICT=$(grep -m 1 '^verdict' "$FORECAST" | sed 's/^verdict *//')
STALE=$(grep -m 1 '^! payload vieux' "$FORECAST" | sed 's/^! //')
case "$VERDICT" in
  "À SEC"*) DO="ne lance plus d’agent et arrête ceux qui tournent à la fin de leur étape" ;;
  *) DO="ne lance plus d’agent avant la remise ; ce qui tourne continue" ;;
esac
LINE="Fenêtre de cinq heures, prévue à $AT : ${VERDICT:+$VERDICT ; }aucun lancement, $(printf '%s' "$LAUNCH" | sed 's/^lancer *aucun *[;:] *//'). Donc $DO, comme le dit \`regisseur/depense.md\`.${STALE:+ $STALE.}"
jq -nc --arg event "$EVENT" --arg line "$LINE" '{hookSpecificOutput: {hookEventName: $event, additionalContext: $line}}'
exit 0
