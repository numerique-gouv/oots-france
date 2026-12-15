#!/bin/sh
# Brings the application's database from the cluster in service to a new
# cluster of the major version docker-compose.yml names, in the same volume:
# exported by the new version's pg_dump, loaded in one transaction, compared
# table by table, then switched over. The old cluster stays in the volume, out
# of every image's path, until the operator removes it.
#
# Not pg_upgrade, which needs the binaries of both versions in one image. The
# new version's pg_dump rather than the old one's, as
# https://www.postgresql.org/docs/19/upgrading.html recommends.
#
# `web`, `worker` and `fake-france-connect` are stopped first and left so.
# A failure before the switchover leaves the old cluster in service and
# removes what was begun of the new one: the run is replayed as it is.
#
# Usage: make upgrade-postgres   (or scripts/upgrade_postgres.sh)
# Exits 1 on a failure before the switchover, 2 on one after it.

set -e

cd "$(dirname "$0")/.."
. scripts/postgres_versions.sh

RERUN="${RERUN:-make upgrade-postgres}"

TREE=$(treeVersion)
CLUSTER=$(clusterVersion)
if [ -z "$CLUSTER" ]; then
  echo "Rien à monter : le volume ne porte encore aucun cluster."
  exit 0
fi
if [ "$CLUSTER" = "$TREE" ]; then
  echo "Rien à monter : la base de l'application est déjà en PostgreSQL $TREE."
  exit 0
fi
if [ "$CLUSTER" -gt "$TREE" ]; then
  echo "❌ La base de l'application est en PostgreSQL $CLUSTER, et docker-compose.yml nomme PostgreSQL $TREE : l'arbre est en retard sur la base, rien n'a été touché." >&2
  exit 1
fi

VOLUME_ROOT=/var/lib/postgresql
UPGRADE_DIR="$VOLUME_ROOT/$TREE/montee"
NEW="$VOLUME_ROOT/$TREE/docker"
OLD="$VOLUME_ROOT/$CLUSTER/docker"
KEPT_CLUSTER="$VOLUME_ROOT/$CLUSTER/avant-montee"
PROJECT=$(docker compose config | sed -n 's/^name: //p' | head -n 1)
CONTAINER="${PROJECT:-oots-france}-postgres-montee"

# A container of the tree's image on the volume, as root: what lies in the
# volume belongs to the image's `postgres` account.
volume() {
  docker compose run --rm --no-deps -T --entrypoint sh postgres -c "$1"
}

# Captured rather than tested: a `docker compose run` that fails must stop the
# run, not pass for an absent copy.
COPY=$(volume "if [ -e '$KEPT_CLUSTER' ]; then echo presente; else echo absente; fi")
if [ "$COPY" != absente ]; then
  echo "❌ $KEPT_CLUSTER existe déjà dans le volume : la copie d'une montée précédente. La retirer d'abord, rien n'a été touché :" >&2
  echo "     docker compose run --rm --no-deps --entrypoint rm postgres -rf $KEPT_CLUSTER" >&2
  exit 1
fi

echo "→ Montée de la base de l'application, de PostgreSQL $CLUSTER à $TREE"

echo "→ Arrêt de web et worker"
docker compose stop web worker fake-france-connect

echo "→ PostgreSQL $CLUSTER, le cluster en service"
startPostgresInService
scripts/ci/wait_for_postgres.sh > /dev/null

# The image of the new version, started once on this volume, creates its empty
# `<version>/docker` before refusing to run: left there, the switchover's `mv`
# would move the new cluster inside it rather than in its place. Removed only
# while it holds no cluster.
cleanUp() {
  docker rm -f "$CONTAINER" > /dev/null 2>&1 || true
  volume "rm -rf '$UPGRADE_DIR' && { [ -s '$NEW/PG_VERSION' ] || rm -rf '$NEW'; }"
}

DUMP=$(mktemp)
STEP=""
SWITCHED=""
SET_ASIDE=""
finish() {
  status=$?
  # A second signal must not cut short the restart of the old cluster.
  trap '' HUP INT TERM
  rm -f "$DUMP"
  [ "$status" -ne 0 ] || return 0
  echo >&2
  if [ -z "$SET_ASIDE" ] && [ -n "$SWITCHED" ]; then
    echo "❌ La montée a échoué en pleine bascule : le cluster neuf est en $NEW, mais l'ancien n'a pas pu être écarté de $OLD, et aucune image ne démarre sur un volume qui porte les deux. L'écarter, puis démarrer postgres :" >&2
    echo "     docker compose run --rm --no-deps --entrypoint mv postgres $OLD $KEPT_CLUSTER" >&2
    echo "     docker compose up --detach --no-deps postgres" >&2
    echo "   On corrige ensuite en avant, sur PostgreSQL $TREE ; web, worker et fake-france-connect restent arrêtés." >&2
    exit 2
  fi
  if [ -n "$SWITCHED" ]; then
    echo "❌ La montée a échoué après la bascule ($STEP) : PostgreSQL $TREE porte la base, l'ancien cluster est gardé en $KEPT_CLUSTER. On corrige en avant, sur PostgreSQL $TREE ; web, worker et fake-france-connect restent arrêtés." >&2
    exit 2
  fi
  echo "❌ La montée a échoué à l'étape « $STEP », avant la bascule : PostgreSQL $CLUSTER reste en service, intact." >&2
  cleanUp || echo "   Le cluster neuf n'a pas pu être retiré : $RERUN le retirera en repartant." >&2
  startPostgresInService || echo "   PostgreSQL $CLUSTER n'a pas pu être redémarré." >&2
  echo "   web, worker et fake-france-connect restent arrêtés. Lever la cause et relancer : $RERUN" >&2
  exit 1
}
# The export holds the whole database, personal data included. A POSIX shell
# killed by a signal does not run the EXIT trap, so a dropped SSH session would
# leave it behind: each signal exits instead, and the exit runs `finish`.
trap finish EXIT
trap 'exit 1' HUP INT TERM

STEP=préparation
cleanUp

# A PGDATA outside `<version>/docker` escapes the entrypoint's refusal, and the
# same volume takes the new cluster beside the old one. The temporary server of
# the initialisation listens on the socket alone: the cluster is ready once it
# answers on TCP.
echo "→ Cluster neuf, PostgreSQL $TREE, en $UPGRADE_DIR"
docker compose run --detach --no-deps --name "$CONTAINER" -e PGDATA="$UPGRADE_DIR" postgres > /dev/null
START=$(date +%s)
until docker exec "$CONTAINER" sh -c 'pg_isready -q -h 127.0.0.1 -U "$POSTGRES_USER"' > /dev/null 2>&1; do
  if [ $(($(date +%s) - START)) -gt 120 ]; then
    echo "❌ Le cluster neuf ne répond pas après 120 s." >&2
    docker logs --tail 20 "$CONTAINER" >&2 || true
    exit 1
  fi
  sleep 2
done

oldCluster() {
  docker exec -i "$CONTAINER" sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" psql -h postgres -tA -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" "$@"' sh "$@"
}
newCluster() {
  docker exec -i "$CONTAINER" sh -c 'psql -tA -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" "$@"' sh "$@"
}

STEP=export
echo "→ Export de $APPLICATION_DATABASE"
docker exec "$CONTAINER" sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" pg_dump --no-owner --no-privileges -h postgres -U "$POSTGRES_USER" "$1"' sh "$APPLICATION_DATABASE" > "$DUMP"
if ! tail -n 5 "$DUMP" | grep -q '^-- PostgreSQL database dump complete'; then
  echo "❌ L'export est tronqué." >&2
  exit 1
fi

STEP=chargement
echo "→ Chargement dans PostgreSQL $TREE"
printf 'DROP DATABASE IF EXISTS "%s" WITH (FORCE);\nCREATE DATABASE "%s";\n' "$APPLICATION_DATABASE" "$APPLICATION_DATABASE" | newCluster -d postgres > /dev/null
newCluster -q -1 -d "$APPLICATION_DATABASE" < "$DUMP" > /dev/null

# Exact counts, not the planner's estimates: query_to_xml runs one count per
# table inside a single statement.
STEP=comparaison
echo "→ Comparaison, table par table"
COUNTS="SELECT n.nspname || '.' || c.relname || ' ' || (xpath('/row/n/text()', query_to_xml(format('SELECT count(*) AS n FROM %I.%I', n.nspname, c.relname), false, true, '')))[1]::text FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE c.relkind IN ('r', 'p') AND n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg_toast%'"
# A database no `db:prepare` ever ran on has no schema_migrations to read.
# Each reading is assigned on its own, never at the end of a pipeline: a query
# that fails must stop the run, not pass for an empty database on both sides.
migrations() {
  _table=$("$1" -d "$APPLICATION_DATABASE" -c "SELECT to_regclass('public.schema_migrations') IS NOT NULL") || return 1
  [ "$_table" = t ] || return 0
  "$1" -d "$APPLICATION_DATABASE" -c "SELECT version FROM schema_migrations ORDER BY version"
}
BEFORE=$(oldCluster -d "$APPLICATION_DATABASE" -c "$COUNTS")
AFTER=$(newCluster -d "$APPLICATION_DATABASE" -c "$COUNTS")
MIGRATIONS_BEFORE=$(migrations oldCluster)
MIGRATIONS_AFTER=$(migrations newCluster)
if [ -z "$BEFORE" ]; then
  echo "❌ L'ancien cluster ne compte aucune table dans $APPLICATION_DATABASE : rien à comparer." >&2
  exit 1
fi
BEFORE=$(echo "$BEFORE" | LC_ALL=C sort)
AFTER=$(echo "$AFTER" | LC_ALL=C sort)

DIFFERENCES=$( { echo "$BEFORE"; echo "$AFTER"; } | LC_ALL=C sort | uniq -u | awk 'NF { print $1 }' | LC_ALL=C sort -u | tr '\n' ' ')
[ "$MIGRATIONS_BEFORE" = "$MIGRATIONS_AFTER" ] || DIFFERENCES="${DIFFERENCES}schema_migrations (versions) "
if [ -n "$DIFFERENCES" ]; then
  echo "❌ Les deux clusters diffèrent : $DIFFERENCES" >&2
  echo "$BEFORE" | sed 's/^/   avant : /' >&2
  echo "$AFTER" | sed 's/^/   après : /' >&2
  exit 1
fi
echo "  $(echo "$BEFORE" | grep -c .) tables, $(echo "$BEFORE" | awk '{ s += $2 } END { print s + 0 }') lignes, identiques ; $(echo "$MIGRATIONS_BEFORE" | grep -c .) migrations."

# The instant of the switchover is the first `mv`: before it, the old cluster is
# still the one `<version>/docker` holds.
STEP=bascule
echo "→ Bascule"
docker stop "$CONTAINER" > /dev/null
docker rm "$CONTAINER" > /dev/null
docker compose stop postgres
# A signal between a move and the flag recording it would make `finish` misread
# the volume: the two moves ignore signals, and one arriving meanwhile is lost.
trap '' HUP INT TERM
volume "mv '$UPGRADE_DIR' '$NEW'"
SWITCHED=1
volume "mv '$OLD' '$KEPT_CLUSTER'"
SET_ASIDE=1
trap 'exit 1' HUP INT TERM

docker compose up --detach --no-deps postgres
scripts/ci/wait_for_postgres.sh > /dev/null

# The dump carries neither the application role nor its privileges, for the
# reason scripts/backup_server.sh gives. Laid on the tables the database holds:
# a table a pending migration creates is covered when `db:privileges` runs
# again after the migrations, as `make update` and `make database` do.
STEP="droits du rôle applicatif"
docker compose run --rm --no-deps web bundle exec rails db:privileges
trap - EXIT HUP INT TERM
rm -f "$DUMP"

cat <<FIN

✅ La base de l'application est en PostgreSQL $TREE. web, worker et
   fake-france-connect restent arrêtés.

   L'ancien cluster, PostgreSQL $CLUSTER, est gardé dans le volume de postgres,
   en $KEPT_CLUSTER, où aucune image ne démarre : une copie du journal des échanges
   que la purge nocturne n'atteint plus. Une fois PostgreSQL $TREE jugé sain,
   le retirer :
     docker compose run --rm --no-deps --entrypoint rm postgres -rf $KEPT_CLUSTER
FIN
