#!/bin/sh
# Waits for the application's database to accept connections.
#
# Usage: scripts/ci/wait_for_postgres.sh [timeout in seconds; 120 by default]

set -e

TIMEOUT="${1:-120}"

echo "Attente de PostgreSQL (au plus ${TIMEOUT} s)…"

START=$(date +%s)
while true; do
  # The owner as the container knows it, `POSTGRES_USER` being read where the
  # image reads it rather than written a second time here.
  if docker compose exec -T postgres sh -c 'pg_isready -U "$POSTGRES_USER"' >/dev/null 2>&1; then
    echo "PostgreSQL répond après $(($(date +%s) - START)) s."
    exit 0
  fi

  if [ $(($(date +%s) - START)) -gt "$TIMEOUT" ]; then
    # See wait_for_mysql.sh: the probe silences its own error on every round, so
    # the service state is the only way to tell a slow database from a container
    # that died in the first second.
    echo "❌ PostgreSQL n'a pas répondu après ${TIMEOUT} s. État du service :" >&2
    docker compose ps postgres >&2
    docker compose logs --tail 20 postgres >&2
    exit 1
  fi

  sleep 2
done
