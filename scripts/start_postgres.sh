#!/bin/sh
# Starts `postgres` and waits for it, by one of the two rules of
# scripts/postgres_versions.sh.
#
# Usage: scripts/start_postgres.sh [--en-service]
#   (none)        on the tree's image, refused when the cluster is of another
#                 major version
#   --en-service  the cluster in service, on the image of its own version

set -e

cd "$(dirname "$0")/.."
. scripts/postgres_versions.sh

case "${1:-}" in
  '') demarrePostgres ;;
  --en-service) demarrePostgresEnService ;;
  *) echo "❌ Option inconnue : $1 (seule --en-service existe)." >&2; exit 1 ;;
esac
scripts/ci/wait_for_postgres.sh
