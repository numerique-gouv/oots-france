#!/bin/sh
# Waits for the application to answer 200 on /up.
#
# `assume_ssl` is what lets a plain HTTP probe through `force_ssl`: Rails takes
# the request for an HTTPS one and answers 200 instead of redirecting.
#
# Usage: scripts/ci/wait_for_web.sh [timeout in seconds; 120 by default]

set -e

# Read from `.env` with `sed`, as wait_for_domibus.sh does and for its reasons.
RACINE=$(cd "$(dirname "$0")/../.." && pwd)
[ -n "$PORT_OOTS_FRANCE" ] || [ ! -f "$RACINE/.env" ] || \
  PORT_OOTS_FRANCE=$(sed -n 's/^PORT_OOTS_FRANCE=//p' "$RACINE/.env" | head -n 1)
PORT_OOTS_FRANCE="${PORT_OOTS_FRANCE%% #*}"

# Empty, the probe would knock on port 80, where a server's front answers.
if [ -z "$PORT_OOTS_FRANCE" ]; then
  echo "❌ PORT_OOTS_FRANCE introuvable, ni dans l'environnement ni dans $RACINE/.env." >&2
  exit 1
fi

DELAI_MAX="${1:-120}"

echo "Attente de l'application sur le port $PORT_OOTS_FRANCE (au plus ${DELAI_MAX} s)…"

DEBUT=$(date +%s)
while true; do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$PORT_OOTS_FRANCE/up" || true)
  if [ "$code" = 200 ]; then
    echo "L'application répond après $(($(date +%s) - DEBUT)) s."
    exit 0
  fi

  if [ $(($(date +%s) - DEBUT)) -gt "$DELAI_MAX" ]; then
    echo "❌ L'application ne répond pas après ${DELAI_MAX} s (dernier code : $code). État des services :" >&2
    docker compose ps web worker >&2
    docker compose logs --tail 50 web >&2
    exit 1
  fi

  sleep 2
done
