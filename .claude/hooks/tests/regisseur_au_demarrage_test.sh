#!/bin/sh
# Rejoue `regisseur_au_demarrage.sh` sur des fichiers d'état du régisseur : aucune
# session au poste, la session elle-même, une autre vivante ou morte, le seuil
# d'une heure, le réveil unique, une entrée ou un état mal formés.
#
# Usage : .claude/hooks/tests/regisseur_au_demarrage_test.sh   (rend 0 si tout passe)

ICI=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$ICI/../regisseur_au_demarrage.sh"
BANC=$(mktemp -d) || exit 1
trap 'rm -rf "$BANC"' EXIT

export TZ=UTC
unset CLAUDE_PROJECT_DIR
export REGISSEUR_ETAT="$BANC/regisseur"
# 2027-01-15 08:00:00 UTC
export HOOK_NOW=1800000000
mkdir -p "$REGISSEUR_ETAT" || exit 1
ETAT="$REGISSEUR_ETAT/etat.json"

ECHECS=0
verifier() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "ÉCHEC $1"
    printf '  attendu : %s\n  obtenu  : %s\n' "$2" "$3"
    ECHECS=$((ECHECS + 1))
  fi
}

dit() { printf '%s' "$1" | sh "$SCRIPT" | jq -r '.hookSpecificOutput | "\(.hookEventName)|\(.additionalContext)"'; }
SESSION='{"session_id":"moi"}'
etat() { printf '%s\n' "$1" > "$ETAT"; }

AUCUN="SessionStart|Aucun régisseur vivant sur ce poste : invoque le skill \`regisseur\` dès ce premier tour et prends le service avec la session moi (\`regisseur\` § 1)."
MOI="SessionStart|Tu es le régisseur de ce poste (session moi) : invoque le skill \`regisseur\` et reprends au § 2, sans redémarrer."

rm -f "$ETAT"
verifier "sans fichier d'état, personne ne tient le rôle : on le prend" "$AUCUN" "$(dit "$SESSION")"
etat 'pas du json'
verifier "un fichier d'état illisible vaut un poste vide" "$AUCUN" "$(dit "$SESSION")"
etat '{"actif":false,"session":"autre","battement":1799999990}'
verifier "un état inactif ne retient personne, même avec un battement récent" "$AUCUN" "$(dit "$SESSION")"
etat '{"actif":true,"battement":1799999990}'
verifier "un état actif sans session ne retient personne" "$AUCUN" "$(dit "$SESSION")"

etat '{"actif":true,"session":"moi","battement":1}'
verifier "la session qui tient le rôle le reprend, quel que soit l'âge de son battement" "$MOI" "$(dit "$SESSION")"
etat '{"actif":false,"session":"moi","battement":1799999990}'
verifier "mais seulement si l'état est actif" "$AUCUN" "$(dit "$SESSION")"

etat '{"actif":true,"session":"autre","battement":1799999400}'
verifier "une autre session vivante : on n'en lance pas un second, dernier réveil en minutes entières" \
  "SessionStart|Un régisseur tourne déjà sur ce poste (session autre, dernier réveil il y a 10 min) : n'en lance pas un second." "$(dit "$SESSION")"
etat '{"actif":true,"session":"autre","battement":1799999941}'
verifier "un dernier réveil à 59 s : 0 min" \
  "SessionStart|Un régisseur tourne déjà sur ce poste (session autre, dernier réveil il y a 0 min) : n'en lance pas un second." "$(dit "$SESSION")"
etat '{"actif":true,"session":"autre","battement":1799996400}'
verifier "un battement de 3600 s tient encore (le seuil est inclus)" \
  "SessionStart|Un régisseur tourne déjà sur ce poste (session autre, dernier réveil il y a 60 min) : n'en lance pas un second." "$(dit "$SESSION")"
etat '{"actif":true,"session":"autre","battement":1799996399}'
verifier "un battement de 3601 s est mort : on prend le service" "$AUCUN" "$(dit "$SESSION")"
etat '{"actif":true,"session":"autre"}'
verifier "sans battement, l'autre session est morte depuis toujours" "$AUCUN" "$(dit "$SESSION")"
etat '{"actif":true,"session":"autre","battement":1799999400.9}'
verifier "un battement flottant est ramené à la seconde entière" \
  "SessionStart|Un régisseur tourne déjà sur ce poste (session autre, dernier réveil il y a 10 min) : n'en lance pas un second." "$(dit "$SESSION")"

# Le réveil unique, programmé pour la remise d'une fenêtre pleine, tient lieu de battement.
etat '{"actif":true,"session":"autre","battement":1799990000,"reveil_unique":1800003600}'
verifier "un réveil unique à venir est un battement : on annonce l'heure du prochain réveil" \
  "SessionStart|Un régisseur tourne déjà sur ce poste (session autre, prochain réveil à 09:00) : n'en lance pas un second." "$(dit "$SESSION")"
etat '{"actif":true,"session":"autre","battement":1799999400,"reveil_unique":1800000000}'
verifier "un réveil unique à l'instant même : « dernier réveil il y a 0 min »" \
  "SessionStart|Un régisseur tourne déjà sur ce poste (session autre, dernier réveil il y a 0 min) : n'en lance pas un second." "$(dit "$SESSION")"
etat '{"actif":true,"session":"autre","battement":1799999400,"reveil_unique":1799990000}'
verifier "le plus récent des deux fait foi : un réveil unique ancien ne remplace pas un battement récent" \
  "SessionStart|Un régisseur tourne déjà sur ce poste (session autre, dernier réveil il y a 10 min) : n'en lance pas un second." "$(dit "$SESSION")"
etat '{"actif":true,"session":"autre","battement":1799990000,"reveil_unique":1799990100}'
verifier "un réveil unique passé depuis plus d'une heure laisse la place" "$AUCUN" "$(dit "$SESSION")"
etat '{"actif":true,"session":"autre","battement":1799990000,"reveil_unique":null}'
verifier "un réveil unique nul est ignoré" "$AUCUN" "$(dit "$SESSION")"

# --- ce qui n'est pas écouté ---
etat '{"actif":true,"session":"autre","battement":1799999400}'
verifier "un sous-agent n'entend rien" "" "$(printf '%s' '{"session_id":"moi","agent_id":"a1"}' | sh "$SCRIPT")"
verifier "sans identifiant de session, rien n'est dit" "" "$(printf '%s' '{}' | sh "$SCRIPT")"
verifier "une entrée qui n'est pas du JSON : rien n'est dit" "" "$(printf '%s' 'pas du json' | sh "$SCRIPT")"
verifier "une entrée vide : rien n'est dit" "" "$(printf '' | sh "$SCRIPT")"
verifier "le script rend 0 sur une entrée illisible" "0" "$(printf 'pas du json' | sh "$SCRIPT" >/dev/null; echo $?)"
verifier "le script rend 0 quand il parle" "0" "$(printf '%s' "$SESSION" | sh "$SCRIPT" >/dev/null; echo $?)"

# --- où est l'état ---
unset REGISSEUR_ETAT
mkdir -p "$BANC/projet/.claude/regisseur"
printf '%s\n' '{"actif":true,"session":"moi","battement":1}' > "$BANC/projet/.claude/regisseur/etat.json"
verifier "sans REGISSEUR_ETAT, l'état est lu sous CLAUDE_PROJECT_DIR/.claude/regisseur" \
  "$MOI" "$(CLAUDE_PROJECT_DIR="$BANC/projet" dit "$SESSION")"
verifier "sans l'un ni l'autre, l'état est lu sous ./.claude/regisseur du répertoire courant" \
  "$AUCUN" "$(cd "$BANC" && dit "$SESSION")"

exit "$ECHECS"
