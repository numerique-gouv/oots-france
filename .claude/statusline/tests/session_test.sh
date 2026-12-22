#!/bin/sh
# Rejoue `session.sh` sur des entrées de la statusline : la ligne (modèle, branche,
# contexte, fenêtres de cinq heures et de la semaine), leurs teintes, leurs
# compteurs de remise, la prévision « dry at », le fichier témoin.
# Le temps est figé par un faux `date` ; HOME et TMPDIR sont ceux du banc.
#
# Usage : .claude/statusline/tests/session_test.sh   (rend 0 si tout passe)

ICI=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$ICI/../session.sh"
BANC=$(mktemp -d) || exit 1
trap 'rm -rf "$BANC"' EXIT

VRAI_DATE=$(command -v date)
mkdir -p "$BANC/bin" "$BANC/home/.claude" "$BANC/tmp" "$BANC/depot" || exit 1
cat > "$BANC/bin/date" <<FAUX
#!/bin/sh
[ "\$1" = "+%s" ] && { cat "$BANC/maintenant"; exit 0; }
exec "$VRAI_DATE" "\$@"
FAUX
chmod +x "$BANC/bin/date"
export PATH="$BANC/bin:$PATH" HOME="$BANC/home" TMPDIR="$BANC/tmp" TZ=UTC
unset XDG_CACHE_HOME

MAINTENANT=1800000000
echo "$MAINTENANT" > "$BANC/maintenant"
RELEVES="$BANC/tmp/statusline-cinq-heures-$(id -u).tsv"

git -C "$BANC/depot" init -q -b essai || exit 1

E=$(printf '\033')
FIN="${E}[2m· ? for shortcuts · esc to interrupt${E}[0m"

lancer() { (cd "$BANC" && printf '%s' "$1" | sh "$SCRIPT"); }

ECHECS=0
verifier() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "ÉCHEC $1"
    printf '  attendu : %s\n  obtenu  : %s\n' "$(printf '%s' "$2" | sed "s/$E/<ESC>/g")" "$(printf '%s' "$3" | sed "s/$E/<ESC>/g")"
    ECHECS=$((ECHECS + 1))
  fi
}

# Une fenêtre de cinq heures à $1 % dépensés, dont la remise est dans $2 secondes.
fenetre() { echo "{\"rate_limits\":{\"five_hour\":{\"used_percentage\":$1,\"resets_at\":$(( MAINTENANT + $2 ))}}}"; }

verifier "une entrée vide donne un modèle inconnu et les indices" \
  "? $FIN" "$(lancer '{}')"
verifier "une entrée qui n'est pas du JSON donne la même ligne, sans erreur" \
  "? $FIN" "$(lancer 'pas du json' 2>&1)"
verifier "une entrée vide donne la même ligne" \
  "? $FIN" "$(lancer '' 2>&1)"
verifier "le script rend toujours 0" \
  "0" "$(lancer 'pas du json' >/dev/null 2>&1; echo $?)"

verifier "le modèle ouvre la ligne" \
  "Opus $FIN" "$(lancer '{"model":{"display_name":"Opus"}}')"
verifier "la branche du répertoire courant du workspace suit le modèle" \
  "Opus · essai $FIN" "$(lancer "{\"model\":{\"display_name\":\"Opus\"},\"workspace\":{\"current_dir\":\"$BANC/depot\"}}")"
verifier "hors d'un dépôt, pas de branche" \
  "Opus $FIN" "$(lancer "{\"model\":{\"display_name\":\"Opus\"},\"workspace\":{\"current_dir\":\"$BANC\"}}")"
verifier "le pourcentage de contexte flottant est arrondi" \
  "Opus · 44% context $FIN" "$(lancer '{"model":{"display_name":"Opus"},"context_window":{"used_percentage":44.381909}}')"
verifier "le pourcentage de contexte s'arrondit vers le haut à partir de .5" \
  "Opus · 45% context $FIN" "$(lancer '{"model":{"display_name":"Opus"},"context_window":{"used_percentage":44.5}}')"
verifier "un pourcentage de contexte non numérique est ignoré" \
  "Opus $FIN" "$(lancer '{"model":{"display_name":"Opus"},"context_window":{"used_percentage":"beaucoup"}}' 2>&1)"

verifier "sans répertoire dans l'entrée, la branche est celle du répertoire courant" \
  "? · essai $FIN" "$(cd "$BANC/depot" && printf '{}' | sh "$SCRIPT")"
verifier "une tête détachée n'a pas de branche" \
  "? $FIN" "$(git -C "$BANC/depot" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m x && git -C "$BANC/depot" checkout -q --detach && lancer "{\"workspace\":{\"current_dir\":\"$BANC/depot\"}}")"
git -C "$BANC/depot" checkout -q essai

# --- fenêtre de cinq heures : le reste, la teinte, la remise ---
VERT="${E}[32m"; JAUNE="${E}[33m"; ORANGE="${E}[38;5;208m"; ROUGE="${E}[31m"; NEUTRE="${E}[0m"
# Ouverte depuis 10 minutes : trop tôt pour une prévision, seule la teinte parle.
teinte_a() {
  rm -f "$RELEVES"
  verifier "$1 % restants : $3" \
    "? · ${2}${1}%, 4h 50min left${NEUTRE} $FIN" "$(lancer "$(fenetre "$((100 - $1))" 17400)")"
}
verifier "la fenêtre montre ce qu'il reste, non ce qui est dépensé" \
  "? · ${VERT}60%, 4h 50min left${NEUTRE} $FIN" "$(rm -f "$RELEVES"; lancer "$(fenetre 40 17400)")"
teinte_a 100 "$VERT" "vert"
teinte_a 51 "$VERT" "vert, juste au-dessus de la moitié"
teinte_a 50 "$JAUNE" "jaune, la moitié"
teinte_a 26 "$JAUNE" "jaune, juste au-dessus du quart"
teinte_a 25 "$ORANGE" "orange, le quart"
teinte_a 11 "$ORANGE" "orange, juste au-dessus du dixième"
teinte_a 10 "$ROUGE" "rouge, le dixième"
teinte_a 0 "$ROUGE" "rouge, plus rien"
rm -f "$RELEVES"
verifier "un pourcentage de fenêtre flottant est arrondi avant de se teindre (49,6 dépensés : 50 % restants, jaune)" \
  "? · ${JAUNE}50%, 4h 50min left${NEUTRE} $FIN" "$(lancer "$(fenetre 49.6 17400)")"
rm -f "$RELEVES"

# --- le compteur de remise ---
compteur() {
  rm -f "$RELEVES"
  verifier "$1" "? · ${VERT}51%${2}${NEUTRE} $FIN" "$(lancer "$(fenetre 49 "$3")")"
}
compteur "la remise s'arrondit à la minute supérieure" ", 2 min left" 61
compteur "à 59 secondes de la remise : 1 min, jamais 0 min" ", 1 min left" 59
compteur "à 59 min exactement : des minutes" ", 59 min left" 3540
compteur "à 59 min 1 s : 60 minutes, donc des heures" ", 1h 0min left" 3541
compteur "à 23 h 59 min : des heures" ", 23h 59min left" 86340
compteur "à 23 h 59 min 1 s : 1440 minutes, donc des jours" ", 1d 0h left" 86341
compteur "une remise passée n'affiche aucun compteur" "" -10
compteur "une remise à l'instant n'affiche aucun compteur" "" 0
rm -f "$RELEVES"
verifier "sans remise dans le payload, pas de compteur" \
  "? · ${VERT}51%${NEUTRE} $FIN" "$(lancer '{"rate_limits":{"five_hour":{"used_percentage":49}}}')"
rm -f "$RELEVES"

# --- la semaine ---
semaine() { lancer "{\"rate_limits\":{\"seven_day\":{\"used_percentage\":$1,\"resets_at\":$(( MAINTENANT + $2 ))}}}"; }
verifier "la semaine confortable : sans teinte, avec son compteur en jours et heures" \
  "? · 69% week, 2d 3h left $FIN" "$(semaine 31 183600)"
verifier "la semaine à 26 % restants : sans teinte" \
  "? · 26% week, 1d 0h left $FIN" "$(semaine 74 86400)"
verifier "la semaine à 25 % restants : jaune" \
  "? · ${JAUNE}25% week, 23h 59min left${NEUTRE} $FIN" "$(semaine 75 86340)"
verifier "la semaine à 11 % restants : jaune" \
  "? · ${JAUNE}11% week, 5h 0min left${NEUTRE} $FIN" "$(semaine 89 18000)"
verifier "la semaine à 10 % restants : rouge" \
  "? · ${ROUGE}10% week, 5h 0min left${NEUTRE} $FIN" "$(semaine 90 18000)"
verifier "les deux fenêtres, la semaine après celle de cinq heures" \
  "? · ${VERT}60%, 30 min left${NEUTRE} · 70% week, 3d 0h left $FIN" \
  "$(rm -f "$RELEVES"; lancer "{\"rate_limits\":{\"five_hour\":{\"used_percentage\":40,\"resets_at\":$(( MAINTENANT + 1800 ))},\"seven_day\":{\"used_percentage\":30,\"resets_at\":$(( MAINTENANT + 259200 ))}}}")"
rm -f "$RELEVES"

# --- « dry at » : la prévision de la fenêtre de cinq heures ---
# La fenêtre s'ouvre à resets_at - 18000. Les rythmes sont calculés à la main.
heure() { "$VRAI_DATE" -u -d "@$1" +%H:%M; }
SEC() { printf '%s%s, dry at %s%s' "$NEUTRE" "$ROUGE" "$(heure "$1")" "$NEUTRE"; }

# Premier relevé de la fenêtre : ce qui est déjà dépensé s'étale depuis l'ouverture, donc le rythme moyen.
# 70 % en 3 h : un point par 154,29 s, les 30 restants durent 4629 s.
verifier "70 % dépensés en 3 h : vide dans 1 h 17, 43 min avant la remise, l'heure s'ajoute en rouge" \
  "? · ${JAUNE}30%, 2h 0min left$(SEC $(( MAINTENANT + 4629 ))) $FIN" "$(lancer "$(fenetre 70 7200)")"
verifier "le premier relevé écrit l'en-tête (la remise) et le point" \
  "$(( MAINTENANT + 7200 ))
$MAINTENANT	70" "$(cat "$RELEVES")"

rm -f "$RELEVES"
verifier "60 % en 3 h : vide pile à la remise, donc rien n'est annoncé" \
  "? · ${JAUNE}40%, 2h 0min left${NEUTRE} $FIN" "$(lancer "$(fenetre 60 7200)")"
rm -f "$RELEVES"
verifier "59 % en 3 h : vide après la remise, rien n'est annoncé" \
  "? · ${JAUNE}41%, 2h 0min left${NEUTRE} $FIN" "$(lancer "$(fenetre 59 7200)")"
rm -f "$RELEVES"
verifier "ouverte depuis 19 min 59 s : pas de prévision, même à 90 %" \
  "? · ${ROUGE}10%, 4h 41min left${NEUTRE} $FIN" "$(lancer "$(fenetre 90 $(( 18000 - 1199 )))")"
rm -f "$RELEVES"
verifier "ouverte depuis 20 min : la prévision paraît (90 % en 1200 s, 10 restants : 133 s)" \
  "? · ${ROUGE}10%, 4h 40min left$(SEC $(( MAINTENANT + 133 ))) $FIN" "$(lancer "$(fenetre 90 $(( 18000 - 1200 )))")"
rm -f "$RELEVES"
verifier "à 0 % dépensé, le rythme est nul : pas de prévision" \
  "? · ${VERT}100%, 2h 0min left${NEUTRE} $FIN" "$(lancer "$(fenetre 0 7200)")"
rm -f "$RELEVES"

# Le rythme se penche vers le présent : 30 points dans la première heure, puis 40 dans la dernière
# demi-heure, depuis une ouverture à -3 h. La moyenne simple (70 % en 3 h) dirait 4629 s ;
# la formule (demi-vie de 30 min, relevé initial étalé) en dit 1870 s, intégrée à part.
OUVERTURE=$(( MAINTENANT + 7200 - 18000 ))
printf '%s\n%s\t%s\n%s\t%s\n' "$(( MAINTENANT + 7200 ))" "$(( OUVERTURE + 3600 ))" 30 "$(( MAINTENANT - 1800 ))" 30 > "$RELEVES"
verifier "un relevé en hausse est ajouté au fichier" \
  "$(( MAINTENANT + 7200 ))
$(( OUVERTURE + 3600 ))	30
$(( MAINTENANT - 1800 ))	30
$MAINTENANT	70" "$(lancer "$(fenetre 70 7200)" >/dev/null; cat "$RELEVES")"
ATTENDU=$(lancer "$(fenetre 70 7200)")
case $ATTENDU in
  *", dry at "*) AVANT=${ATTENDU#*dry at }; AVANT=${AVANT%%${E}*} ;;
  *) AVANT=aucune ;;
esac
verifier "le rythme pèse plus sur le présent que sur le passé : vide à 08:31 (dans 1870 s), pas à 09:17 (dans 4629 s)" \
  "08:31" "$AVANT"
verifier "un relevé égal au dernier n'est pas ajouté" \
  "4" "$(wc -l < "$RELEVES" | tr -d ' ')"
rm -f "$RELEVES"
printf '%s\n%s\t%s\n' "$(( MAINTENANT + 7200 ))" "$(( MAINTENANT - 100 ))" 80 > "$RELEVES"
lancer "$(fenetre 70 7200)" >/dev/null
verifier "un relevé en baisse n'est pas ajouté" \
  "2" "$(wc -l < "$RELEVES" | tr -d ' ')"
rm -f "$RELEVES"

printf '%s\n%s\t%s\n' "99" "$(( MAINTENANT - 100 ))" 80 > "$RELEVES"
lancer "$(fenetre 70 7200)" >/dev/null
verifier "quand la remise change, le fichier repart d'un en-tête neuf" \
  "$(( MAINTENANT + 7200 ))
$MAINTENANT	70" "$(cat "$RELEVES")"
rm -f "$RELEVES"

# --- le fichier témoin ---
rm -f "$BANC/home/.claude/.statusline-derniere-entree.json"
lancer '{"model":{"display_name":"Opus"}}' >/dev/null
verifier "sans fichier témoin, l'entrée n'est pas gardée" \
  "absent" "$([ -e "$BANC/home/.claude/.statusline-derniere-entree.json" ] && echo présent || echo absent)"
touch "$BANC/home/.claude/.statusline-debug"
lancer '{"model":{"display_name":"Opus"}}' >/dev/null
verifier "avec le fichier témoin, la dernière entrée reçue est gardée" \
  '{"model":{"display_name":"Opus"}}' "$(cat "$BANC/home/.claude/.statusline-derniere-entree.json")"
rm -f "$BANC/home/.claude/.statusline-debug"

exit "$ECHECS"
