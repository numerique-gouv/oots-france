#!/bin/sh
# Writes into sauvegardes/<date>/ what docs/deploiement.md, « Ce qu'il faut
# sauvegarder », lists and the repository cannot rebuild: the two databases,
# ./domibus hidden files included, and, where they exist, ./nginx and
# docker-compose.override.yml. Never a .env* file: the secrets that decrypt the
# exchange log do not travel with what they protect.
#
# Each export is checked complete before the directory takes its final name;
# a failure leaves no directory behind. Only the BACKUPS_KEPT most recent are kept,
# and always the one the last update took.
#
# Usage: make backup   (or scripts/backup_server.sh [name])
#   name  the UTC date to give the directory, AAAA-MM-JJTHHMMSS; now by default
#
# `postgres` is started on the tree's image, and refused when the cluster is of
# another major version; POSTGRES_RUNNING=1, which scripts/update_server.sh
# sets before an upgrade, starts the cluster in service on its own version.

set -e

cd "$(dirname "$0")/.."

# How many backups the machine keeps, those of `make backup` as those `make
# update` takes before migrations. Each carries a copy of the exchange log,
# which the nightly purge does not reach.
BACKUPS_KEPT=7

. scripts/postgres_versions.sh

# A date and nothing else: the retention orders backups by name.
NAME="${1:-$(date -u +%Y-%m-%dT%H%M%S)}"
if ! echo "$NAME" | grep -qxE '[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{6}'; then
  echo "❌ « $NAME » n'est pas une date AAAA-MM-JJTHHMMSS : la rétention classe les sauvegardes par leur nom." >&2
  exit 1
fi
FINAL="sauvegardes/$NAME"
IN_PROGRESS="$FINAL.en-cours"

if [ -e "$FINAL" ] || [ -e "$IN_PROGRESS" ]; then
  echo "❌ $FINAL existe déjà." >&2
  exit 1
fi

echo "→ Bases"
scripts/start_postgres.sh ${POSTGRES_RUNNING:+--en-service}
docker compose up --detach --no-deps mysql
scripts/ci/wait_for_mysql.sh

# It carries the private keys of the gateway and of the front.
umask 077
mkdir -p sauvegardes
mkdir "$IN_PROGRESS"
trap 'rm -rf "$IN_PROGRESS"' EXIT

fail() {
  echo "❌ $1 : sauvegarde abandonnée, rien n'est gardé." >&2
  exit 1
}

# The line pg_dump and mysqldump write only once everything before it is out:
# a dump cut short by a full disk or a killed process lacks it. Searched among
# the last lines, not on the last one: pg_dump follows it with the
# `\unrestrict` that closes the `\restrict` it opens the dump with.
dumpComplete() {
  tail -n 5 "$1" | grep -q "$2"
}

# Without owner nor privileges: a fresh volume holds no application role, and a
# GRANT to it would stop the import. `rails db:privileges` lays them again.
echo "→ Base de l'application"
docker compose exec -T postgres sh -c 'pg_dump --no-owner --no-privileges -U "$POSTGRES_USER" "$1"' sh "$APPLICATION_DATABASE" \
  > "$IN_PROGRESS/application.sql" || fail "l'export de la base de l'application a échoué"
dumpComplete "$IN_PROGRESS/application.sql" '^-- PostgreSQL database dump complete' \
  || fail "l'export de la base de l'application est tronqué"

# The command of « Monter la passerelle d'un serveur dont la base existe », with
# the root password the 5.2.2 image reads from a Docker secret.
echo "→ Base de la passerelle"
docker compose exec -T mysql sh -c 'MYSQL_PWD="$(cat /run/secrets/secret-database-mysql-root)" mysqldump -u root --single-transaction --routines --triggers --databases "$MYSQL_DATABASE"' \
  > "$IN_PROGRESS/passerelle.sql" || fail "l'export de la base de la passerelle a échoué"
dumpComplete "$IN_PROGRESS/passerelle.sql" '^-- Dump completed' \
  || fail "l'export de la base de la passerelle est tronqué"

# Archived inside a container of the application's image, which mounts the
# checkout, run as root rather than under the image's account: ./domibus
# belongs to the uid of the gateway's image, under a umask that leaves the
# operator unable to read it without the ACLs of docs/deploiement.md. The
# archive comes out on the standard output, so that the operator owns it.
archive() {
  docker compose run --rm --no-deps -T --user root web tar czf - -C "$1" . > "$IN_PROGRESS/$1.tgz" \
    || fail "l'archive de ./$1 a échoué"
  tar tzf "$IN_PROGRESS/$1.tgz" > /dev/null || fail "l'archive de ./$1 est illisible"
}

echo "→ ./domibus"
archive domibus

if [ -d nginx ]; then
  echo "→ ./nginx"
  archive nginx
fi

if [ -f docker-compose.override.yml ]; then
  cp -p docker-compose.override.yml "$IN_PROGRESS/"
fi

mv "$IN_PROGRESS" "$FINAL"
trap - EXIT
echo "✅ Sauvegarde écrite : $FINAL"

# The backup the last update took is the one its rollback names: kept whatever
# its rank.
PROTECTED=$(sed -n 's/^SAUVEGARDE=//p' sauvegardes/.mise-a-jour 2>/dev/null | head -n 1)

# Names are UTC dates, so the lexical order is the chronological one; a
# directory named otherwise is not this script's, and is left alone.
rank=0
for directory in $(ls -1 sauvegardes | grep -xE '[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{6}' | sort -r); do
  [ -d "sauvegardes/$directory" ] || continue
  rank=$((rank + 1))
  if [ "$rank" -gt "$BACKUPS_KEPT" ] && [ "$directory" != "$PROTECTED" ]; then
    echo "  Retirée, au-delà des $BACKUPS_KEPT dernières : $directory"
    rm -rf "sauvegardes/$directory"
  fi
done
