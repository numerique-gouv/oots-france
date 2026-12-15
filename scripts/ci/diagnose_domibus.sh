#!/bin/sh
# Queries Domibus after an end-to-end failure, to learn what the gateway did
# with the message.
#
# The Tomcat logs are drowned under the listener's calls (one a second): this
# script goes for the useful information where it is structured — the message
# log, the error log, and the certificates actually loaded.
#
# Usage: scripts/ci/diagnose_domibus.sh
# Never fails: it only documents a failure already observed.

DOMIBUS_URL="${DOMIBUS_URL:-http://localhost:${PORT_DOMIBUS:-8180}/domibus}"
DOMIBUS_ADMIN="${DOMIBUS_ADMIN:-admin}"
DOMIBUS_ADMIN_PASSWORD="${DOMIBUS_ADMIN_PASSWORD:-123456}"

COOKIE_JAR=$(mktemp)
trap 'rm -f "$COOKIE_JAR"' EXIT

curl -sS -c "$COOKIE_JAR" -o /dev/null \
  -X POST "$DOMIBUS_URL/rest/public/security/authentication" \
  -H 'Content-Type: application/json' \
  -d "{\"username\":\"$DOMIBUS_ADMIN\",\"password\":\"$DOMIBUS_ADMIN_PASSWORD\"}" || exit 0

XSRF_TOKEN=$(awk '/XSRF-TOKEN/ { print $7 }' "$COOKIE_JAR")

show() {
  echo
  echo "───────── $1"
  # Angular's `)]}',` prefix is dropped before display; `python3` reformats what
  # is JSON and lets the rest through as it is.
  curl -sS -b "$COOKIE_JAR" -H "X-XSRF-TOKEN: $XSRF_TOKEN" "$DOMIBUS_URL/$2" \
    | tail -c +7 \
    | python3 -c "
import json, sys
raw = sys.stdin.read()
try:
    print(json.dumps(json.loads(raw), indent=2, ensure_ascii=False)[:4000])
except ValueError:
    print(raw[:2000])
" || echo "(illisible)"
}

show "Journal des messages" "rest/internal/user/messagelog?page=0&pageSize=20&orderBy=received&asc=false"
show "Journal des erreurs" "rest/internal/user/errorlogs?page=0&pageSize=20&orderBy=timestamp&asc=false"

# Both stores are read through the same API since Domibus 5.2: no need to open
# the file with `keytool` inside the container, as 5.0.4 required for want of a
# keystore route.
#
# The aliases are what to look at first: the gateway runs without security
# profiles, so it wants its own key under `domibus.security.key.private.alias`
# (AP_FR_01) and a peer's certificate under that peer's party name, no suffix.
# An alias that departs from this makes signing or encryption fail with no
# symptom other than a message never acknowledged.
show "Clés de la passerelle (keystore)" "rest/internal/admin/keystore/list"
show "Certificats de confiance (truststore)" "rest/internal/admin/truststore/list"

# The one failure this stack has no other way of showing. The gateway pushes at
# the port `web` listens on, which is PORT_OOTS_FRANCE and shifts with a
# worktree; configured on another, it pushes where nothing answers. Its own
# retries then exhaust and raise an alert in its console — but no call ever
# reaches OOTS-France, which therefore has nothing to log, and the page
# following the exchange waits for ever. Comparing the two is the only place
# that drift becomes visible from this side.
DOMIBUS_COMMAND="${DOMIBUS_COMMAND:-docker compose exec -T domibus}"
DOMIBUS_CONFIG_DIR="${DOMIBUS_CONFIG_DIR:-/data/tomcat/conf/domibus}"

echo
echo "───────── Adresse de notification vers le dorsal"

# Le statut et la sortie d'erreur sont gardés, et non jetés dans `/dev/null` :
# une propriété absente et une passerelle qu'on ne peut pas interroger — conteneur
# tombé, chemin de configuration différent — donneraient sinon la même chaîne
# vide, et ce script affirmerait « jamais écrite » d'un fichier qu'il n'a pas lu.
# Il ne tourne qu'après un échec, c'est-à-dire au moment où un conteneur mort est
# le plus probable.
if OUTPUT=$($DOMIBUS_COMMAND sed -n 's/^wsplugin.push.rules.oots.endpoint=//p' \
  "$DOMIBUS_CONFIG_DIR/plugins/config/ws-plugin.properties" 2>&1); then
  CONFIGURED=$(printf '%s' "$OUTPUT" | tr -d '\r')
  echo "  configurée sur la passerelle : ${CONFIGURED:-(absente : la notification n'a jamais été écrite)}"
else
  echo "  passerelle non interrogeable : $OUTPUT"
  echo "  Rien à comparer : c'est cette panne-là qu'il faut lever d'abord."
  exit 0
fi

if [ -z "$PORT_OOTS_FRANCE" ]; then
  echo "  PORT_OOTS_FRANCE n'est pas dans l'environnement : comparaison impossible."
  echo "  La relancer ainsi : set -a; . ./.env; set +a; scripts/ci/diagnose_domibus.sh"
else
  EXPECTED="http://web:$PORT_OOTS_FRANCE/domibus/notifications"
  echo "  attendue d'après .env         : $EXPECTED"

  if [ "$CONFIGURED" != "$EXPECTED" ]; then
    echo "  ⚠️  Écart : la passerelle pousse là où l'application n'écoute pas."
    echo "     Rejouer scripts/configure_domibus.sh notification, puis docker compose restart domibus."
  fi
fi

exit 0
