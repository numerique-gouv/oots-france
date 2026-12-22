#!/bin/sh
# Rejoue `five_hour_window.sh` sur des prévisions écrites à la main, dans toutes
# leurs formes : « aucun lancement » (À SEC ou non, avec un payload vieux), des
# lancements admis de nouveau, un payload illisible, et le rafraîchissement en
# arrière-plan quand la prévision est périmée. Un faux `python3` remplace
# `prevision.py`, qui lit les transcripts de la machine.
#
# Usage : .claude/hooks/tests/five_hour_window_test.sh   (rend 0 si tout passe)

ICI=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$ICI/../five_hour_window.sh"
BANC=$(mktemp -d) || exit 1
trap 'rm -rf "$BANC"' EXIT

mkdir -p "$BANC/bin" || exit 1
export TZ=UTC
export FIVE_HOUR_FORECAST="$BANC/prevision.txt"
export HOOK_NO_REFRESH=1
# 2027-01-15 08:00:00 UTC ; la prévision date de 07:57:30, soit 150 s.
export HOOK_NOW=1800000000
PREVU=$(( HOOK_NOW - 150 ))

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

# Dépose la prévision (le texte en entrée standard), datée de $1 secondes avant HOOK_NOW.
prevision() {
  cat > "$FIVE_HOUR_FORECAST"
  touch -d "@$(( HOOK_NOW - $1 ))" "$FIVE_HOUR_FORECAST"
}
# Le contexte ajouté au tour : rien, ou la phrase seule.
dit() { printf '%s' "$1" | sh "$SCRIPT" | jq -r '.hookSpecificOutput.additionalContext // empty'; }
evenement() { printf '%s' "$1" | sh "$SCRIPT" | jq -r '.hookSpecificOutput.hookEventName // empty'; }
reinitialiser() { rm -f "$FIVE_HOUR_FORECAST" "$FIVE_HOUR_FORECAST.dit"; rm -rf "$FIVE_HOUR_FORECAST.lock"; }

SANS_AGENT='{"hook_event_name":"UserPromptSubmit"}'

AUCUN_TIENT='verdict  TIENT : 87 % à la remise, à ce rythme
lancer   aucun ; la fenêtre tient mais la cible est atteinte'
AUCUN_SEC='verdict  À SEC vers 09:41, 52 min avant la remise
lancer   aucun ; rien ne tient'
ADMIS='verdict  TIENT : 80 % à la remise, à ce rythme
lancer   3 agent(s) de plus : la fenêtre en tient trois'

# --- qui est écouté ---
reinitialiser; printf '%s\n' "$AUCUN_TIENT" | prevision 150
verifier "un sous-agent (agent_id posé) n'entend rien" \
  "" "$(dit '{"hook_event_name":"UserPromptSubmit","agent_id":"a1"}')"
verifier "un sous-agent n'écrit pas non plus l'état « aucun »" \
  "absent" "$([ -e "$FIVE_HOUR_FORECAST.dit" ] && echo présent || echo absent)"
verifier "une entrée qui n'est pas du JSON est traitée comme venant de la session principale" \
  "Fenêtre de cinq heures, prévue à 07:57 : TIENT : 87 % à la remise, à ce rythme ; aucun lancement, la fenêtre tient mais la cible est atteinte. Donc ne lance plus d’agent avant la remise ; ce qui tourne continue, comme le dit \`regisseur/depense.md\`." \
  "$(dit 'pas du json')"
verifier "sans nom d'événement, l'événement rendu est PostToolUse" \
  "PostToolUse" "$(evenement '{}')"
verifier "l'événement reçu est repris tel quel dans la réponse" \
  "UserPromptSubmit" "$(evenement "$SANS_AGENT")"

# --- aucun lancement ---
reinitialiser; printf '%s\n' "$AUCUN_TIENT" | prevision 150
verifier "aucun lancement et la fenêtre tient : la règle, la raison, et ce qui tourne continue" \
  "Fenêtre de cinq heures, prévue à 07:57 : TIENT : 87 % à la remise, à ce rythme ; aucun lancement, la fenêtre tient mais la cible est atteinte. Donc ne lance plus d’agent avant la remise ; ce qui tourne continue, comme le dit \`regisseur/depense.md\`." \
  "$(dit "$SANS_AGENT")"
verifier "la ligne se redit à chaque tour tant que la prévision est la même" \
  "Fenêtre de cinq heures, prévue à 07:57 : TIENT : 87 % à la remise, à ce rythme ; aucun lancement, la fenêtre tient mais la cible est atteinte. Donc ne lance plus d’agent avant la remise ; ce qui tourne continue, comme le dit \`regisseur/depense.md\`." \
  "$(dit "$SANS_AGENT")"
verifier "l'état « aucun » est retenu pour la suite" \
  "aucun" "$(cat "$FIVE_HOUR_FORECAST.dit")"

reinitialiser; printf '%s\n' "$AUCUN_SEC" | prevision 150
verifier "À SEC : on arrête aussi ce qui tourne, à la fin de son étape" \
  "Fenêtre de cinq heures, prévue à 07:57 : À SEC vers 09:41, 52 min avant la remise ; aucun lancement, rien ne tient. Donc ne lance plus d’agent et arrête ceux qui tournent à la fin de leur étape, comme le dit \`regisseur/depense.md\`." \
  "$(dit "$SANS_AGENT")"

reinitialiser; printf 'lancer   aucun ; la semaine retient\n' | prevision 150
verifier "sans ligne verdict, la phrase n'en porte pas" \
  "Fenêtre de cinq heures, prévue à 07:57 : aucun lancement, la semaine retient. Donc ne lance plus d’agent avant la remise ; ce qui tourne continue, comme le dit \`regisseur/depense.md\`." \
  "$(dit "$SANS_AGENT")"

reinitialiser; printf 'lancer   aucun : sans point-virgule\n' | prevision 150
verifier "la raison peut suivre « aucun » après deux-points" \
  "Fenêtre de cinq heures, prévue à 07:57 : aucun lancement, sans point-virgule. Donc ne lance plus d’agent avant la remise ; ce qui tourne continue, comme le dit \`regisseur/depense.md\`." \
  "$(dit "$SANS_AGENT")"

reinitialiser; printf '%s\n! payload vieux de 12 min : témoin éteint\n' "$AUCUN_TIENT" | prevision 150
verifier "un payload vieux est signalé au bout de la phrase" \
  "Fenêtre de cinq heures, prévue à 07:57 : TIENT : 87 % à la remise, à ce rythme ; aucun lancement, la fenêtre tient mais la cible est atteinte. Donc ne lance plus d’agent avant la remise ; ce qui tourne continue, comme le dit \`regisseur/depense.md\`. payload vieux de 12 min : témoin éteint." \
  "$(dit "$SANS_AGENT")"

# --- lancements admis de nouveau ---
reinitialiser; printf '%s\n' "$ADMIS" | prevision 150
verifier "des lancements admis et rien de dit avant : le hook se tait" \
  "" "$(dit "$SANS_AGENT")"

reinitialiser; printf '%s\n' "$AUCUN_TIENT" | prevision 150
dit "$SANS_AGENT" > /dev/null
printf '%s\n' "$ADMIS" | prevision 100
verifier "des lancements admis après un « aucun » : le hook annule la ligne d'avant" \
  "Fenêtre de cinq heures, prévue à 07:58 : 3 lancement(s) admis de nouveau ; la ligne « aucun lancement » d’avant ne vaut plus, la décision du dernier \`reveil.py\` fait foi." \
  "$(dit "$SANS_AGENT")"
verifier "l'annulation efface l'état « aucun »" \
  "absent" "$([ -e "$FIVE_HOUR_FORECAST.dit" ] && echo présent || echo absent)"
verifier "et ne se redit pas au tour suivant" \
  "" "$(dit "$SANS_AGENT")"

reinitialiser; printf '%s\n' "$AUCUN_TIENT" | prevision 150
dit "$SANS_AGENT" > /dev/null
printf 'verdict  TIENT : 80 %%\nlancer   1 agent(s) de plus : un seul\n' | prevision 100
verifier "un seul lancement admis suffit à annuler" \
  "Fenêtre de cinq heures, prévue à 07:58 : 1 lancement(s) admis de nouveau ; la ligne « aucun lancement » d’avant ne vaut plus, la décision du dernier \`reveil.py\` fait foi." \
  "$(dit "$SANS_AGENT")"

reinitialiser; printf '%s\n' "$AUCUN_TIENT" | prevision 150
dit "$SANS_AGENT" > /dev/null
printf 'verdict  TIENT\nautre chose\n' | prevision 100
verifier "une prévision sans ligne lancer ne dit rien et garde l'état « aucun »" \
  "aucun|" "$(cat "$FIVE_HOUR_FORECAST.dit")|$(dit "$SANS_AGENT")"

# --- payload illisible ---
reinitialiser; printf 'payload illisible : /home/x/.claude/.statusline-derniere-entree.json — `touch ~/.claude/.statusline-debug` et attends un tick\n' | prevision 150
verifier "un payload illisible : la première ligne de la prévision et la marche à suivre" \
  "Fenêtre de cinq heures illisible : payload illisible : /home/x/.claude/.statusline-derniere-entree.json — \`touch ~/.claude/.statusline-debug\` et attends un tick. Lis-la par \`mesurer-les-jetons\` § 2 avant de lancer." \
  "$(dit "$SANS_AGENT")"

# --- fraîcheur : 300 s ---
reinitialiser; printf '%s\n' "$AUCUN_TIENT" | prevision 300
verifier "une prévision de 300 s est encore fraîche" \
  "1" "$(dit "$SANS_AGENT" | grep -c 'aucun lancement')"
reinitialiser; printf '%s\n' "$AUCUN_TIENT" | prevision 301
verifier "une prévision de 301 s est périmée : le hook se tait (et rafraîchit, sauf ici)" \
  "" "$(dit "$SANS_AGENT")"
reinitialiser
verifier "sans prévision du tout, le hook se tait" \
  "" "$(dit "$SANS_AGENT")"

# --- le verrou du rafraîchissement ---
reinitialiser; printf '%s\n' "$AUCUN_TIENT" | prevision 1000
mkdir "$FIVE_HOUR_FORECAST.lock"
touch -d "@$(( $(date +%s) - 60 ))" "$FIVE_HOUR_FORECAST.lock"
dit "$SANS_AGENT" > /dev/null
verifier "un verrou de moins de deux minutes est respecté" \
  "présent" "$([ -d "$FIVE_HOUR_FORECAST.lock" ] && echo présent || echo absent)"
touch -d "@$(( $(date +%s) - 150 ))" "$FIVE_HOUR_FORECAST.lock"
dit "$SANS_AGENT" > /dev/null
verifier "un verrou de plus de deux minutes appartient à un rafraîchissement mort : il est retiré" \
  "absent" "$([ -d "$FIVE_HOUR_FORECAST.lock" ] && echo présent || echo absent)"

# --- le rafraîchissement en arrière-plan ---
# Un faux python3 : il note ses arguments, dure une seconde, et écrit une prévision.
cat > "$BANC/bin/python3" <<FAUX
#!/bin/sh
echo "\$@" >> "$BANC/appels"
sleep 1
printf 'verdict  TIENT : 10 %% à la remise\nlancer   aucun ; essai\n'
FAUX
chmod +x "$BANC/bin/python3"
unset HOOK_NO_REFRESH
reinitialiser; printf 'ancienne\n' | prevision 1000
: > "$BANC/appels"
PATH="$BANC/bin:$PATH" dit "$SANS_AGENT" > "$BANC/sortie1"
verifier "une prévision périmée : le tour courant n'entend rien" \
  "" "$(cat "$BANC/sortie1")"
PATH="$BANC/bin:$PATH" dit "$SANS_AGENT" > "$BANC/sortie2"
verifier "le rafraîchissement lance prevision.py, une fois, et le verrou empêche un second lancement" \
  "$ICI/../../skills/mesurer-les-jetons/prevision.py" "$(cat "$BANC/appels")"
ATTENTE=0
while [ -d "$FIVE_HOUR_FORECAST.lock" ] && [ "$ATTENTE" -lt 50 ]; do sleep 0.1; ATTENTE=$((ATTENTE + 1)); done
verifier "à la fin, la prévision est remplacée par la sortie de prevision.py et le verrou est levé" \
  "verdict  TIENT : 10 % à la remise
lancer   aucun ; essai|absent" "$(cat "$FIVE_HOUR_FORECAST")|$([ -d "$FIVE_HOUR_FORECAST.lock" ] && echo présent || echo absent)"
export HOOK_NOW=$(date +%s)
verifier "le tour suivant la lit (le fichier vient d'être écrit, donc frais)" \
  "1" "$(PATH="$BANC/bin:$PATH" dit "$SANS_AGENT" | grep -c 'aucun lancement, essai')"

exit "$ECHECS"
