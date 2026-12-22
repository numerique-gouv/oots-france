#!/bin/sh
# Rejoue `attendre.sh` avec un faux `gh` : chaque verdict (verte, rouge, encore en
# cours, tête changée, aucun check enregistré) et son code de sortie, le tri du
# résumé d'un échec, la borne passée à `timeout`. Le faux `gh` répond aussitôt ;
# seul le cas « les checks s'enregistrent après un tour d'attente » dort cinq secondes.
#
# Usage : .claude/skills/ci-en-fond/scripts/tests/attendre_test.sh   (rend 0 si tout passe)

ICI=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$ICI/../attendre.sh"
BANC=$(mktemp -d) || exit 1
trap 'rm -rf "$BANC"' EXIT

mkdir -p "$BANC/bin" || exit 1
VRAI_TIMEOUT=$(command -v timeout)
# gh pr checks <n>           : cat $BANC/liste  (ou « no checks reported » tant que $BANC/avant existe et que ses appels ne sont pas épuisés)
# gh pr checks <n> --watch … : affiche $BANC/suivi, rend le code de $BANC/code_suivi
cat > "$BANC/bin/gh" <<FAUX
#!/bin/sh
echo "gh \$*" >> "$BANC/appels"
case "\$*" in
  *--watch*)
    cat "$BANC/suivi"
    exit "\$(cat "$BANC/code_suivi")"
    ;;
  *)
    if [ -f "$BANC/avant" ]; then
      n=\$(cat "$BANC/avant")
      if [ "\$n" -gt 0 ]; then
        echo \$((n - 1)) > "$BANC/avant"
        echo 'no checks reported on the 42 branch'
        exit 1
      fi
    fi
    cat "$BANC/liste"
    ;;
esac
FAUX
cat > "$BANC/bin/timeout" <<FAUX
#!/bin/sh
echo "\$1" > "$BANC/borne"
shift
exec "\$@"
FAUX
chmod +x "$BANC/bin/gh" "$BANC/bin/timeout"
export PATH="$BANC/bin:$PATH"

ECHECS=0
verifier() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "ÉCHEC $1"
    printf '  attendu :\n%s\n  obtenu  :\n%s\n' "$2" "$3"
    ECHECS=$((ECHECS + 1))
  fi
}

# Joue le script et rend « <sortie>|<code> ».
# Une boucle sans fin dans le script fait échouer le cas (code 124 de timeout) au lieu de bloquer l'essai.
jouer() { SORTIE=$("$VRAI_TIMEOUT" 30 sh "$SCRIPT" "$@" 2>&1); CODE=$?; printf '%s|%s' "$SORTIE" "$CODE"; }
remise_a_zero() { rm -f "$BANC/avant" "$BANC/appels" "$BANC/borne" "$BANC/suivi" "$BANC/code_suivi" "$BANC/liste"; : > "$BANC/suivi"; echo 0 > "$BANC/code_suivi"; echo 'tests	pass	1m	https://x' > "$BANC/liste"; }

TABLE='lint	pass	10s	https://x/1
tests	fail	2m	https://x/2
codeql	skipping	0	https://x/3
e2e	pending	0	https://x/4
build	pass	1m	https://x/5'

remise_a_zero
verifier "tous les checks passent : « verte », code 0" "verte|0" "$(jouer 42)"
verifier "le numéro de PR est passé à gh" "gh pr checks 42
gh pr checks 42 --watch --interval 20" "$(cat "$BANC/appels")"

remise_a_zero; printf '%s\n' "$TABLE" > "$BANC/liste"; echo 1 > "$BANC/code_suivi"
verifier "un check rouge : le résumé ne garde ni les pass ni les skipping, code 1" \
  "tests	fail	2m	https://x/2
e2e	pending	0	https://x/4|1" "$(jouer 42)"

remise_a_zero; echo 8 > "$BANC/code_suivi"; printf 'e2e\tpending\t0\thttps://x/4\n' > "$BANC/liste"
verifier "tout code de gh autre que 0 et 124 est un échec, et le résumé est donné" \
  "e2e	pending	0	https://x/4|1" "$(jouer 42)"

remise_a_zero; echo 124 > "$BANC/code_suivi"
verifier "la surveillance qui dépasse sa borne : « en cours », code 124" "en cours|124" "$(jouer 42)"

remise_a_zero; echo 1 > "$BANC/code_suivi"; echo 'no checks reported on the 42 branch' > "$BANC/suivi"
verifier "la tête a changé pendant la surveillance : 124, pas un échec" \
  "en cours : la tête de la PR a changé pendant la surveillance|124" "$(jouer 42)"

remise_a_zero; echo 99 > "$BANC/avant"
DEBUT=$(date +%s)
SORTIE=$(jouer 42 5)
FIN=$(date +%s)
verifier "aucun check enregistré et la borne presque épuisée : 124, sans attendre" \
  "en cours : aucun check enregistré encore|124|oui" "$SORTIE|$([ $((FIN - DEBUT)) -le 2 ] && echo oui || echo "non : $((FIN - DEBUT)) s")"
verifier "une borne de 5 s ou moins ne dort pas du tout (aucun appel à --watch)" \
  "0" "$(grep -c -- '--watch' "$BANC/appels")"

remise_a_zero; echo 1 > "$BANC/avant"
DEBUT=$(date +%s)
SORTIE=$(jouer 42 60)
FIN=$(date +%s)
verifier "les checks s'enregistrent au deuxième essai : le script attend 5 s puis rend « verte »" \
  "verte|0" "$SORTIE"
verifier "…et a bien dormi entre les deux (entre 5 et 9 s)" \
  "oui" "$([ $((FIN - DEBUT)) -ge 5 ] && [ $((FIN - DEBUT)) -le 9 ] && echo oui || echo "non : $((FIN - DEBUT)) s")"

# --- la borne passée à timeout ---
remise_a_zero
jouer 42 2 >/dev/null
verifier "une borne de 2 s est relevée à 10 s pour la surveillance" "10" "$(cat "$BANC/borne")"
remise_a_zero
jouer 42 100 >/dev/null
BORNE=$(cat "$BANC/borne")
verifier "une borne de 100 s est passée presque entière à timeout (98 à 100)" \
  "oui" "$([ "$BORNE" -ge 98 ] && [ "$BORNE" -le 100 ] && echo oui || echo "non : $BORNE")"
remise_a_zero
jouer 42 >/dev/null
BORNE=$(cat "$BANC/borne")
verifier "sans borne donnée, 150 s (148 à 150)" \
  "oui" "$([ "$BORNE" -ge 148 ] && [ "$BORNE" -le 150 ] && echo oui || echo "non : $BORNE")"
remise_a_zero
jouer 42 100 >/dev/null
verifier "l'intervalle de la surveillance est de 20 s" "gh pr checks 42 --watch --interval 20" "$(grep -- '--watch' "$BANC/appels")"

# --- l'appel ---
SORTIE=$(sh "$SCRIPT" 2>&1 >/dev/null); CODE=$?
verifier "sans numéro de PR : l'usage, et un code non nul" "usage|oui" \
  "$(printf '%s' "$SORTIE" | grep -o 'usage' | head -n 1)|$([ "$CODE" -ne 0 ] && echo oui || echo non)"

exit "$ECHECS"
