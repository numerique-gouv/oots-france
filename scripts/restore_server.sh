#!/bin/sh
# Puts back a backup that scripts/backup_server.sh wrote: whole, or the
# application's database alone.
#
# It overwrites nothing it is not expressly asked to: the application's
# database as soon as it carries a table, and the gateway's database and
# directory always — the gateway's image initialises its database on its first
# start, so an empty-looking one proves nothing. Every refusal comes before
# anything is stopped, and `web` and `worker` start again only on a schema
# their code knows. `./nginx` and docker-compose.override.yml are put back
# only where they are missing: a live front's configuration is not what someone
# restoring a database asks to lose.
#
# Usage: make restore BACKUP=<nom> [ONLY=application] [OVERWRITE="application passerelle"]
#   (or ONLY=… OVERWRITE=… scripts/restore_server.sh <nom>)

set -e

cd "$(dirname "$0")/.."

refuse() {
  echo "❌ $1" >&2
  exit 1
}

overwriteRequested() {
  case " $OVERWRITE " in *" $1 "*) return 0 ;; esac
  return 1
}

NAME="$1"
[ -n "$NAME" ] || refuse "Nommer la sauvegarde : make restore BACKUP=<nom>, parmi : $(ls -1 sauvegardes 2>/dev/null | grep -v '\.en-cours$' | tr '\n' ' ')"
DIRECTORY="sauvegardes/$NAME"

case "${ONLY:-}" in
  '') WHOLE=1 ;;
  application) WHOLE="" ;;
  *) refuse "ONLY ne connaît que « application » (laissé vide : la sauvegarde entière)." ;;
esac

[ -f "$DIRECTORY/application.sql" ] || refuse "Aucune sauvegarde $DIRECTORY complète."
if [ -n "$WHOLE" ]; then
  [ -f "$DIRECTORY/passerelle.sql" ] && [ -f "$DIRECTORY/domibus.tgz" ] \
    || refuse "$DIRECTORY ne porte pas la passerelle : ONLY=application, ou une autre sauvegarde."
  overwriteRequested passerelle \
    || refuse "La restauration entière écrase la base et le répertoire de la passerelle : le demander par OVERWRITE=\"application passerelle\"."
fi

# Checked again before anything is destroyed, as scripts/backup_server.sh
# checked them when writing: a copy may have been cut since.
checkComplete() {
  tail -n 5 "$DIRECTORY/$1" | grep -q "$2" || refuse "$DIRECTORY/$1 est tronqué : rien n'a été touché."
}
checkReadable() {
  [ ! -f "$DIRECTORY/$1" ] || tar tzf "$DIRECTORY/$1" > /dev/null || refuse "$DIRECTORY/$1 est illisible : rien n'a été touché."
}
checkComplete application.sql '^-- PostgreSQL database dump complete'
if [ -n "$WHOLE" ]; then
  checkComplete passerelle.sql '^-- Dump completed'
  checkReadable domibus.tgz
  checkReadable nginx.tgz
fi

. scripts/postgres_versions.sh

postgres() {
  docker compose exec -T postgres sh -c 'psql -tA -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" "$@"' sh "$@"
}

scripts/start_postgres.sh > /dev/null

# Assigned before being tested, so that a failing query stops the script
# rather than passing for a database that does not exist.
TABLES=0
EXISTS=$(postgres -d postgres -c "SELECT 1 FROM pg_database WHERE datname = '$APPLICATION_DATABASE'")
if [ -n "$EXISTS" ]; then
  TABLES=$(postgres -d "$APPLICATION_DATABASE" -c "SELECT count(*) FROM pg_tables WHERE schemaname = 'public'")
fi
if [ "$TABLES" -gt 0 ] && ! overwriteRequested application; then
  refuse "La base $APPLICATION_DATABASE porte $TABLES tables, que la restauration effacerait avec tout ce qui s'y est écrit depuis la sauvegarde : le demander par OVERWRITE=application."
fi

# What runs now is what runs after, as long as the schema put back is the one
# the tree expects.
RUNNING=$(docker compose ps --status running --services)

# Past the stop, a failure leaves the application down and its database
# uncertain: say so.
STOPPED="web, worker, fake-france-connect"
[ -z "$WHOLE" ] || STOPPED="$STOPPED et la passerelle (sa base et ./domibus peut-être à moitié remplacés)"
trap '[ $? -eq 0 ] || echo "❌ Restauration inachevée : $STOPPED sont arrêtés, et la base de l’application est peut-être vide. Lever la cause, puis relancer make restore." >&2' EXIT

echo "→ Arrêt de web et worker"
docker compose stop web worker fake-france-connect
[ -z "$WHOLE" ] || docker compose stop -t 90 domibus

# The dump carries neither owner nor privileges: `db:privileges` lays the
# application role again on the tables the backup holds, and creates it on a
# fresh volume. Loaded in one transaction: an error leaves an empty database,
# never half of one.
echo "→ Base de l'application, depuis $NAME"
printf 'DROP DATABASE IF EXISTS "%s" WITH (FORCE);\nCREATE DATABASE "%s";\n' "$APPLICATION_DATABASE" "$APPLICATION_DATABASE" | postgres -d postgres > /dev/null
postgres -q -1 -d "$APPLICATION_DATABASE" < "$DIRECTORY/application.sql" > /dev/null
docker compose run --rm --no-deps web bundle exec rails db:privileges

if [ -n "$WHOLE" ]; then
  echo "→ Base de la passerelle"
  docker compose up --detach --no-deps mysql
  scripts/ci/wait_for_mysql.sh > /dev/null
  mysqlRoot() {
    docker compose exec -T mysql sh -c 'MYSQL_PWD="$(cat /run/secrets/secret-database-mysql-root)" mysql -u root'
  }
  # Read apart: in a pipeline, a failed read would hand mysql nothing to drop,
  # and the dump would land over what the database holds.
  DROP_STATEMENT=$(docker compose exec -T mysql sh -c 'echo "DROP DATABASE IF EXISTS \`$MYSQL_DATABASE\`"')
  echo "$DROP_STATEMENT" | mysqlRoot
  mysqlRoot < "$DIRECTORY/passerelle.sql"

  # Emptied and unpacked inside a container of the application's image, as
  # root, for the reason scripts/backup_server.sh gives: owners and modes come
  # back as the archive holds them.
  echo "→ ./domibus"
  mkdir -p domibus
  docker compose run --rm --no-deps -T --user root web sh -c 'find domibus -mindepth 1 -delete && tar xzpf - -C domibus' < "$DIRECTORY/domibus.tgz"

  # Unpacked aside, then moved: a failure halfway would leave a ./nginx that the
  # next run takes for a live one.
  if [ -f "$DIRECTORY/nginx.tgz" ] && [ ! -e nginx ]; then
    echo "→ ./nginx"
    docker compose run --rm --no-deps -T --user root web sh -c 'rm -rf nginx.en-cours && mkdir nginx.en-cours && tar xzpf - -C nginx.en-cours && mv nginx.en-cours nginx' < "$DIRECTORY/nginx.tgz"
  fi
  if [ -f "$DIRECTORY/docker-compose.override.yml" ] && [ ! -e docker-compose.override.yml ]; then
    cp -p "$DIRECTORY/docker-compose.override.yml" .
  fi

  if echo "$RUNNING" | grep -qx domibus; then
    echo "→ Redémarrage de la passerelle"
    docker compose up --detach --no-deps domibus
    scripts/ci/wait_for_domibus.sh
  fi
fi

# A schema the tree does not match — migrations it waits for, or migrations it
# has no file for, a backup taken on a later version — would be served by code
# that does not know it: the application is not started there.
STATUS=$(docker compose run --rm --no-deps -T web bundle exec rails db:migrate:status)
PENDING=$(echo "$STATUS" | awk '$1 == "down" { print $2 }')
UNKNOWN=$(echo "$STATUS" | awk '$1 == "up" && /NO FILE/ { print $2 }')
APPLICATION=$(echo "$RUNNING" | grep -xE 'web|worker|fake-france-connect' | tr '\n' ' ')
trap - EXIT

echo
echo "✅ $NAME restaurée$( [ -n "$WHOLE" ] || echo ', base de l’application seule')."
if [ -n "$PENDING" ]; then
  echo "   Elle précède la version de l'arbre, qui attend des migrations ($(echo $PENDING)) :"
  if commitBeforeUpgrade "$(sed -n 's/^COMMIT=//p' sauvegardes/.mise-a-jour 2>/dev/null | head -n 1)"; then
    echo "   l'application reste arrêtée. La base a changé de version majeure de PostgreSQL depuis la version"
    echo "   que la dernière mise à jour a consignée, et make rollback refuserait d'y revenir : corriger en avant,"
    echo "   par make update une fois l'amont porteur du correctif."
  else
    echo "   l'application reste arrêtée. make rollback ramène la version que la dernière mise à jour a consignée ;"
    echo "   sans elle, ramener l'arbre à une version qui ne les attend pas."
  fi
elif [ -n "$UNKNOWN" ]; then
  echo "   Elle porte des migrations que l'arbre ne connaît pas ($(echo $UNKNOWN)) :"
  echo "   l'application reste arrêtée. make update ramène la version qui les porte."
elif [ -n "$APPLICATION" ]; then
  echo "→ Redémarrage : $APPLICATION"
  SERVICES="$APPLICATION"
  docker compose up --detach --no-deps $SERVICES
  scripts/ci/wait_for_web.sh
  # `/up` answers for `web` alone: a worker that dies at boot would go unseen.
  RUNNING=$(docker compose ps --status running --services)
  for service in $SERVICES; do
    echo "$RUNNING" | grep -qx "$service" || { echo "❌ $service ne tourne pas après le redémarrage." >&2; docker compose ps $SERVICES >&2; exit 1; }
  done
else
  echo "   L'application n'était pas en route et le reste : docker compose up --detach --no-deps web worker la démarre."
fi
