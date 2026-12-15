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

RELANCE="${RELANCE:-make upgrade-postgres}"

ARBRE=$(versionArbre)
CLUSTER=$(versionCluster)
if [ -z "$CLUSTER" ]; then
  echo "Rien à monter : le volume ne porte encore aucun cluster."
  exit 0
fi
if [ "$CLUSTER" = "$ARBRE" ]; then
  echo "Rien à monter : la base de l'application est déjà en PostgreSQL $ARBRE."
  exit 0
fi
if [ "$CLUSTER" -gt "$ARBRE" ]; then
  echo "❌ La base de l'application est en PostgreSQL $CLUSTER, et docker-compose.yml nomme PostgreSQL $ARBRE : l'arbre est en retard sur la base, rien n'a été touché." >&2
  exit 1
fi

RACINE_VOLUME=/var/lib/postgresql
MONTEE="$RACINE_VOLUME/$ARBRE/montee"
NEUF="$RACINE_VOLUME/$ARBRE/docker"
ANCIEN="$RACINE_VOLUME/$CLUSTER/docker"
GARDE="$RACINE_VOLUME/$CLUSTER/avant-montee"
PROJET=$(docker compose config | sed -n 's/^name: //p' | head -n 1)
CONTENEUR="${PROJET:-oots-france}-postgres-montee"

# A container of the tree's image on the volume, as root: what lies in the
# volume belongs to the image's `postgres` account.
volume() {
  docker compose run --rm --no-deps -T --entrypoint sh postgres -c "$1"
}

# Captured rather than tested: a `docker compose run` that fails must stop the
# run, not pass for an absent copy.
COPIE=$(volume "if [ -e '$GARDE' ]; then echo presente; else echo absente; fi")
if [ "$COPIE" != absente ]; then
  echo "❌ $GARDE existe déjà dans le volume : la copie d'une montée précédente. La retirer d'abord, rien n'a été touché :" >&2
  echo "     docker compose run --rm --no-deps --entrypoint rm postgres -rf $GARDE" >&2
  exit 1
fi

echo "→ Montée de la base de l'application, de PostgreSQL $CLUSTER à $ARBRE"

echo "→ Arrêt de web et worker"
docker compose stop web worker fake-france-connect

echo "→ PostgreSQL $CLUSTER, le cluster en service"
demarrePostgresEnService
scripts/ci/wait_for_postgres.sh > /dev/null

# The image of the new version, started once on this volume, creates its empty
# `<version>/docker` before refusing to run: left there, the switchover's `mv`
# would move the new cluster inside it rather than in its place. Removed only
# while it holds no cluster.
nettoie() {
  docker rm -f "$CONTENEUR" > /dev/null 2>&1 || true
  volume "rm -rf '$MONTEE' && { [ -s '$NEUF/PG_VERSION' ] || rm -rf '$NEUF'; }"
}

EXPORT=$(mktemp)
PAS=""
BASCULEE=""
ECARTE=""
termine() {
  status=$?
  # A second signal must not cut short the restart of the old cluster.
  trap '' HUP INT TERM
  rm -f "$EXPORT"
  [ "$status" -ne 0 ] || return 0
  echo >&2
  if [ -z "$ECARTE" ] && [ -n "$BASCULEE" ]; then
    echo "❌ La montée a échoué en pleine bascule : le cluster neuf est en $NEUF, mais l'ancien n'a pas pu être écarté de $ANCIEN, et aucune image ne démarre sur un volume qui porte les deux. L'écarter, puis démarrer postgres :" >&2
    echo "     docker compose run --rm --no-deps --entrypoint mv postgres $ANCIEN $GARDE" >&2
    echo "     docker compose up --detach --no-deps postgres" >&2
    echo "   On corrige ensuite en avant, sur PostgreSQL $ARBRE ; web, worker et fake-france-connect restent arrêtés." >&2
    exit 2
  fi
  if [ -n "$BASCULEE" ]; then
    echo "❌ La montée a échoué après la bascule ($PAS) : PostgreSQL $ARBRE porte la base, l'ancien cluster est gardé en $GARDE. On corrige en avant, sur PostgreSQL $ARBRE ; web, worker et fake-france-connect restent arrêtés." >&2
    exit 2
  fi
  echo "❌ La montée a échoué à l'étape « $PAS », avant la bascule : PostgreSQL $CLUSTER reste en service, intact." >&2
  nettoie || echo "   Le cluster neuf n'a pas pu être retiré : $RELANCE le retirera en repartant." >&2
  demarrePostgresEnService || echo "   PostgreSQL $CLUSTER n'a pas pu être redémarré." >&2
  echo "   web, worker et fake-france-connect restent arrêtés. Lever la cause et relancer : $RELANCE" >&2
  exit 1
}
# The export holds the whole database, personal data included. A POSIX shell
# killed by a signal does not run the EXIT trap, so a dropped SSH session would
# leave it behind: each signal exits instead, and the exit runs `termine`.
trap termine EXIT
trap 'exit 1' HUP INT TERM

PAS=préparation
nettoie

# A PGDATA outside `<version>/docker` escapes the entrypoint's refusal, and the
# same volume takes the new cluster beside the old one. The temporary server of
# the initialisation listens on the socket alone: the cluster is ready once it
# answers on TCP.
echo "→ Cluster neuf, PostgreSQL $ARBRE, en $MONTEE"
docker compose run --detach --no-deps --name "$CONTENEUR" -e PGDATA="$MONTEE" postgres > /dev/null
DEBUT=$(date +%s)
until docker exec "$CONTENEUR" sh -c 'pg_isready -q -h 127.0.0.1 -U "$POSTGRES_USER"' > /dev/null 2>&1; do
  if [ $(($(date +%s) - DEBUT)) -gt 120 ]; then
    echo "❌ Le cluster neuf ne répond pas après 120 s." >&2
    docker logs --tail 20 "$CONTENEUR" >&2 || true
    exit 1
  fi
  sleep 2
done

ancien() {
  docker exec -i "$CONTENEUR" sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" psql -h postgres -tA -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" "$@"' sh "$@"
}
neuf() {
  docker exec -i "$CONTENEUR" sh -c 'psql -tA -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" "$@"' sh "$@"
}

PAS=export
echo "→ Export de $BASE_APPLICATION"
docker exec "$CONTENEUR" sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" pg_dump --no-owner --no-privileges -h postgres -U "$POSTGRES_USER" "$1"' sh "$BASE_APPLICATION" > "$EXPORT"
if ! tail -n 5 "$EXPORT" | grep -q '^-- PostgreSQL database dump complete'; then
  echo "❌ L'export est tronqué." >&2
  exit 1
fi

PAS=chargement
echo "→ Chargement dans PostgreSQL $ARBRE"
printf 'DROP DATABASE IF EXISTS "%s" WITH (FORCE);\nCREATE DATABASE "%s";\n' "$BASE_APPLICATION" "$BASE_APPLICATION" | neuf -d postgres > /dev/null
neuf -q -1 -d "$BASE_APPLICATION" < "$EXPORT" > /dev/null

# Exact counts, not the planner's estimates: query_to_xml runs one count per
# table inside a single statement.
PAS=comparaison
echo "→ Comparaison, table par table"
COMPTES="SELECT n.nspname || '.' || c.relname || ' ' || (xpath('/row/n/text()', query_to_xml(format('SELECT count(*) AS n FROM %I.%I', n.nspname, c.relname), false, true, '')))[1]::text FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE c.relkind IN ('r', 'p') AND n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg_toast%'"
# A database no `db:prepare` ever ran on has no schema_migrations to read.
# Each reading is assigned on its own, never at the end of a pipeline: a query
# that fails must stop the run, not pass for an empty database on both sides.
migrations() {
  _table=$("$1" -d "$BASE_APPLICATION" -c "SELECT to_regclass('public.schema_migrations') IS NOT NULL") || return 1
  [ "$_table" = t ] || return 0
  "$1" -d "$BASE_APPLICATION" -c "SELECT version FROM schema_migrations ORDER BY version"
}
AVANT=$(ancien -d "$BASE_APPLICATION" -c "$COMPTES")
APRES=$(neuf -d "$BASE_APPLICATION" -c "$COMPTES")
MIGRATIONS_AVANT=$(migrations ancien)
MIGRATIONS_APRES=$(migrations neuf)
if [ -z "$AVANT" ]; then
  echo "❌ L'ancien cluster ne compte aucune table dans $BASE_APPLICATION : rien à comparer." >&2
  exit 1
fi
AVANT=$(echo "$AVANT" | LC_ALL=C sort)
APRES=$(echo "$APRES" | LC_ALL=C sort)

ECARTS=$( { echo "$AVANT"; echo "$APRES"; } | LC_ALL=C sort | uniq -u | awk 'NF { print $1 }' | LC_ALL=C sort -u | tr '\n' ' ')
[ "$MIGRATIONS_AVANT" = "$MIGRATIONS_APRES" ] || ECARTS="${ECARTS}schema_migrations (versions) "
if [ -n "$ECARTS" ]; then
  echo "❌ Les deux clusters diffèrent : $ECARTS" >&2
  echo "$AVANT" | sed 's/^/   avant : /' >&2
  echo "$APRES" | sed 's/^/   après : /' >&2
  exit 1
fi
echo "  $(echo "$AVANT" | grep -c .) tables, $(echo "$AVANT" | awk '{ s += $2 } END { print s + 0 }') lignes, identiques ; $(echo "$MIGRATIONS_AVANT" | grep -c .) migrations."

# The instant of the switchover is the first `mv`: before it, the old cluster is
# still the one `<version>/docker` holds.
PAS=bascule
echo "→ Bascule"
docker stop "$CONTENEUR" > /dev/null
docker rm "$CONTENEUR" > /dev/null
docker compose stop postgres
# A signal between a move and the flag recording it would make `termine` misread
# the volume: the two moves ignore signals, and one arriving meanwhile is lost.
trap '' HUP INT TERM
volume "mv '$MONTEE' '$NEUF'"
BASCULEE=1
volume "mv '$ANCIEN' '$GARDE'"
ECARTE=1
trap 'exit 1' HUP INT TERM

docker compose up --detach --no-deps postgres
scripts/ci/wait_for_postgres.sh > /dev/null

# The dump carries neither the application role nor its privileges, for the
# reason scripts/backup_server.sh gives. Laid on the tables the database holds:
# a table a pending migration creates is covered when `db:privileges` runs
# again after the migrations, as `make update` and `make database` do.
PAS="droits du rôle applicatif"
docker compose run --rm --no-deps web bundle exec rails db:privileges
trap - EXIT HUP INT TERM
rm -f "$EXPORT"

cat <<FIN

✅ La base de l'application est en PostgreSQL $ARBRE. web, worker et
   fake-france-connect restent arrêtés.

   L'ancien cluster, PostgreSQL $CLUSTER, est gardé dans le volume de postgres,
   en $GARDE, où aucune image ne démarre : une copie du journal des échanges
   que la purge nocturne n'atteint plus. Une fois PostgreSQL $ARBRE jugé sain,
   le retirer :
     docker compose run --rm --no-deps --entrypoint rm postgres -rf $GARDE
FIN
