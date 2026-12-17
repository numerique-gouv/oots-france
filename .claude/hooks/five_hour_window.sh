#!/bin/sh
# Hook on the main session's agent launches (PostToolUse on Agent) and on what wakes it while a batch
# runs (UserPromptSubmit, which a background subagent's report also fires). It reads the five-hour
# window from the payload the status line leaves on disk, and says nothing unless the window is in
# danger; then one line goes into the model's context, pointing at `regisseur/depense.md` for what to do.
# The spending happens in the subagents, outside the orchestrator's transcript: on 2026-12-15 it had
# launched fourteen agents and reached 63 % at 10:35, four hours before the reset, without one look.
# Subagents (agent_id set) are left alone: the decision to launch belongs to the main session.
#
# Danger, the only place these numbers live:
#   - FLOOR % used or more, and more used than elapsed: at this pace the window runs dry before its reset;
#   - CEILING % used or more, whatever the pace.
FLOOR=50
CEILING=85
PAYLOAD="${STATUSLINE_PAYLOAD:-$HOME/.claude/.statusline-derniere-entree.json}"
STALE_AFTER_S=600

INPUT=$(cat)
[ -n "$(printf '%s' "$INPUT" | jq -r '.agent_id // empty' 2>/dev/null)" ] && exit 0
EVENT=$(printf '%s' "$INPUT" | jq -r '.hook_event_name // "PostToolUse"' 2>/dev/null)
if [ ! -r "$PAYLOAD" ]; then
  jq -nc --arg event "$EVENT" '{hookSpecificOutput: {hookEventName: $event, additionalContext:
    "Fenêtre de cinq heures illisible : la statusline ne dépose pas son payload. `touch ~/.claude/.statusline-debug`, puis `mesurer-les-jetons` § 2 avant de lancer."}}'
  exit 0
fi

NOW=${HOOK_NOW:-$(date +%s)}
AGE=$(( NOW - $(stat -c %Y "$PAYLOAD") ))

jq -c --arg event "$EVENT" --argjson now "$NOW" --argjson age "$AGE" --argjson stale "$STALE_AFTER_S" \
   --argjson floor "$FLOOR" --argjson ceiling "$CEILING" '
  .rate_limits.five_hour // empty
  | (.used_percentage | floor) as $used
  | ((18000 - (.resets_at - $now)) * 100 / 18000 | floor | if . < 0 then 0 else . end) as $elapsed
  | select($used >= $ceiling or ($used >= $floor and $used > $elapsed))
  | (.resets_at | localtime | strftime("%H:%M")) as $reset
  | "Fenêtre de cinq heures : \($used) % dépensés pour \($elapsed) % du temps écoulé, remise à \($reset)."
    + " Ne lance plus d’agent : conduite à tenir dans `regisseur/depense.md`."
    + (if $age > $stale then " Lecture vieille de \($age / 60 | floor) min : la statusline ne dépose plus le payload, relis-le avant de décider." else "" end)
  | {hookSpecificOutput: {hookEventName: $event, additionalContext: .}}
' "$PAYLOAD" 2>/dev/null
exit 0
