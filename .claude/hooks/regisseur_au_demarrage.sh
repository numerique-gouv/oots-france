#!/bin/sh
# SessionStart hook of the main session: puts one line before the first turn saying whether this
# session must take the regisseur's role (`regisseur` § 1). A hook cannot invoke a skill; the line
# asks the model to. One regisseur per machine: the session that holds the role is written in
# .claude/regisseur/etat.json with a heartbeat that each wake-up refreshes, and a heartbeat older
# than two wake-up intervals means that session is gone, so this one takes over — unless it sleeps on
# a single wake-up, set for the reset of a full window or for the end of a rest when nothing can be
# launched (`regisseur` § 2), which counts as its heartbeat. After an ARRÊT the regisseur deletes every
# wake-up, so its heartbeat ages and the next session the user opens takes the role over.
# Subagents (agent_id set) are left alone.
STALE_AFTER_S=3600

INPUT=$(cat)
[ -n "$(printf '%s' "$INPUT" | jq -r '.agent_id // empty' 2>/dev/null)" ] && exit 0
SESSION=$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
[ -n "$SESSION" ] || exit 0
STATE="${REGISSEUR_ETAT:-${CLAUDE_PROJECT_DIR:-.}/.claude/regisseur}/etat.json"
NOW=${HOOK_NOW:-$(date +%s)}

HOLDER=$(jq -r 'select(.actif) | .session // empty' "$STATE" 2>/dev/null)
BEAT=$(jq -r 'select(.actif) | [.battement // 0, .reveil_unique // 0] | max | floor' "$STATE" 2>/dev/null)
BEAT=${BEAT:-0}

if [ "$HOLDER" = "$SESSION" ]; then
  LINE="Tu es le régisseur de ce poste (session $SESSION) : invoque le skill \`regisseur\` et reprends au § 2, sans redémarrer."
elif [ -n "$HOLDER" ] && [ $((NOW - BEAT)) -le $STALE_AFTER_S ]; then
  if [ "$BEAT" -gt "$NOW" ]; then WHEN="prochain réveil à $(date -d "@$BEAT" +%H:%M)"; else WHEN="dernier réveil il y a $(( (NOW - BEAT) / 60 )) min"; fi
  LINE="Un régisseur tourne déjà sur ce poste (session $HOLDER, $WHEN) : n'en lance pas un second."
else
  LINE="Aucun régisseur vivant sur ce poste : invoque le skill \`regisseur\` dès ce premier tour et prends le service avec la session $SESSION (\`regisseur\` § 1)."
fi
jq -nc --arg line "$LINE" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $line}}'
exit 0
