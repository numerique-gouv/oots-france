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
# Usage: make restore SAUVEGARDE=<nom> [SEULEMENT=application] [ECRASER="application passerelle"]
#   (or SEULEMENT=… ECRASER=… scripts/restore_server.sh <nom>)

set -e

cd "$(dirname "$0")/.."

lisVariable() {
  valeur=$(sed -n "s/^$1=//p" "$2" | head -n 1)
  valeur="${valeur%% #*}"
  if [ -z "$valeur" ]; then
    echo "❌ $1 est absente de $2 : compléter ce fichier." >&2
    exit 1
  fi
  echo "$valeur"
}

refuse() {
  echo "❌ $1" >&2
  exit 1
}

demande() {
  case " $ECRASER " in *" $1 "*) return 0 ;; esac
  return 1
}

NOM="$1"
[ -n "$NOM" ] || refuse "Nommer la sauvegarde : make restore SAUVEGARDE=<nom>, parmi : $(ls -1 sauvegardes 2>/dev/null | grep -v '\.en-cours$' | tr '\n' ' ')"
REPERTOIRE="sauvegardes/$NOM"

case "${SEULEMENT:-}" in
  '') ENTIERE=1 ;;
  application) ENTIERE="" ;;
  *) refuse "SEULEMENT ne connaît que « application » (laissé vide : la sauvegarde entière)." ;;
esac

[ -f "$REPERTOIRE/application.sql" ] || refuse "Aucune sauvegarde $REPERTOIRE complète."
if [ -n "$ENTIERE" ]; then
  [ -f "$REPERTOIRE/passerelle.sql" ] && [ -f "$REPERTOIRE/domibus.tgz" ] \
    || refuse "$REPERTOIRE ne porte pas la passerelle : SEULEMENT=application, ou une autre sauvegarde."
  demande passerelle \
    || refuse "La restauration entière écrase la base et le répertoire de la passerelle : le demander par ECRASER=\"application passerelle\"."
fi

# Checked again before anything is destroyed, as scripts/backup_server.sh
# checked them when writing: a copy may have been cut since.
termine() {
  tail -n 5 "$REPERTOIRE/$1" | grep -q "$2" || refuse "$REPERTOIRE/$1 est tronqué : rien n'a été touché."
}
lisible() {
  [ ! -f "$REPERTOIRE/$1" ] || tar tzf "$REPERTOIRE/$1" > /dev/null || refuse "$REPERTOIRE/$1 est illisible : rien n'a été touché."
}
termine application.sql '^-- PostgreSQL database dump complete'
if [ -n "$ENTIERE" ]; then
  termine passerelle.sql '^-- Dump completed'
  lisible domibus.tgz
  lisible nginx.tgz
fi

NOM_BASE=$(lisVariable NOM_BASE_DE_DONNEES .env.oots)

. scripts/postgres_versions.sh

postgres() {
  docker compose exec -T postgres sh -c 'psql -tA -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" "$@"' sh "$@"
}

scripts/start_postgres.sh > /dev/null

# Assigned before being tested, so that a failing query stops the script
# rather than passing for a database that does not exist.
TABLES=0
EXISTE=$(postgres -d postgres -c "SELECT 1 FROM pg_database WHERE datname = '$NOM_BASE'")
if [ -n "$EXISTE" ]; then
  TABLES=$(postgres -d "$NOM_BASE" -c "SELECT count(*) FROM pg_tables WHERE schemaname = 'public'")
fi
if [ "$TABLES" -gt 0 ] && ! demande application; then
  refuse "La base $NOM_BASE porte $TABLES tables, que la restauration effacerait avec tout ce qui s'y est écrit depuis la sauvegarde : le demander par ECRASER=application."
fi

# What runs now is what runs after, as long as the schema put back is the one
# the tree expects.
EN_ROUTE=$(docker compose ps --status running --services)

# Past the stop, a failure leaves the application down and its database
# uncertain: say so.
ARRETES="web, worker, fake-france-connect"
[ -z "$ENTIERE" ] || ARRETES="$ARRETES et la passerelle (sa base et ./domibus peut-être à moitié remplacés)"
trap '[ $? -eq 0 ] || echo "❌ Restauration inachevée : $ARRETES sont arrêtés, et la base de l’application est peut-être vide. Lever la cause, puis relancer make restore." >&2' EXIT

echo "→ Arrêt de web et worker"
docker compose stop web worker fake-france-connect
[ -z "$ENTIERE" ] || docker compose stop -t 90 domibus

# The dump carries neither owner nor privileges: `db:privileges` lays the
# application role again, and creates it on a fresh volume. Loaded in one
# transaction: an error leaves an empty database, never half of one.
echo "→ Base de l'application, depuis $NOM"
printf 'DROP DATABASE IF EXISTS "%s" WITH (FORCE);\nCREATE DATABASE "%s";\n' "$NOM_BASE" "$NOM_BASE" | postgres -d postgres > /dev/null
postgres -q -1 -d "$NOM_BASE" < "$REPERTOIRE/application.sql" > /dev/null
docker compose run --rm --no-deps web bundle exec rails db:privileges

if [ -n "$ENTIERE" ]; then
  echo "→ Base de la passerelle"
  docker compose up --detach --no-deps mysql
  scripts/ci/wait_for_mysql.sh > /dev/null
  racine() {
    docker compose exec -T mysql sh -c 'MYSQL_PWD="$(cat /run/secrets/secret-database-mysql-root)" mysql -u root'
  }
  # Read apart: in a pipeline, a failed read would hand mysql nothing to drop,
  # and the dump would land over what the database holds.
  SUPPRESSION=$(docker compose exec -T mysql sh -c 'echo "DROP DATABASE IF EXISTS \`$MYSQL_DATABASE\`"')
  echo "$SUPPRESSION" | racine
  racine < "$REPERTOIRE/passerelle.sql"

  # Emptied and unpacked inside a container of the application's image, as
  # root, for the reason scripts/backup_server.sh gives: owners and modes come
  # back as the archive holds them.
  echo "→ ./domibus"
  mkdir -p domibus
  docker compose run --rm --no-deps -T --user root web sh -c 'find domibus -mindepth 1 -delete && tar xzpf - -C domibus' < "$REPERTOIRE/domibus.tgz"

  # Unpacked aside, then moved: a failure halfway would leave a ./nginx that the
  # next run takes for a live one.
  if [ -f "$REPERTOIRE/nginx.tgz" ] && [ ! -e nginx ]; then
    echo "→ ./nginx"
    docker compose run --rm --no-deps -T --user root web sh -c 'rm -rf nginx.en-cours && mkdir nginx.en-cours && tar xzpf - -C nginx.en-cours && mv nginx.en-cours nginx' < "$REPERTOIRE/nginx.tgz"
  fi
  if [ -f "$REPERTOIRE/docker-compose.override.yml" ] && [ ! -e docker-compose.override.yml ]; then
    cp -p "$REPERTOIRE/docker-compose.override.yml" .
  fi

  if echo "$EN_ROUTE" | grep -qx domibus; then
    echo "→ Redémarrage de la passerelle"
    docker compose up --detach --no-deps domibus
    scripts/ci/wait_for_domibus.sh
  fi
fi

# A schema the tree does not match — migrations it waits for, or migrations it
# has no file for, a backup taken on a later version — would be served by code
# that does not know it: the application is not started there.
STATUT=$(docker compose run --rm --no-deps -T web bundle exec rails db:migrate:status)
EN_ATTENTE=$(echo "$STATUT" | awk '$1 == "down" { print $2 }')
INCONNUES=$(echo "$STATUT" | awk '$1 == "up" && /NO FILE/ { print $2 }')
APPLICATION=$(echo "$EN_ROUTE" | grep -xE 'web|worker|fake-france-connect' | tr '\n' ' ')
trap - EXIT

echo
echo "✅ $NOM restaurée$( [ -n "$ENTIERE" ] || echo ', base de l’application seule')."
if [ -n "$EN_ATTENTE" ]; then
  echo "   Elle précède la version de l'arbre, qui attend des migrations ($(echo $EN_ATTENTE)) :"
  if commitAvantMontee "$(sed -n 's/^COMMIT=//p' sauvegardes/.mise-a-jour 2>/dev/null | head -n 1)"; then
    echo "   l'application reste arrêtée. La base a changé de version majeure de PostgreSQL depuis la version"
    echo "   que la dernière mise à jour a consignée, et make rollback refuserait d'y revenir : corriger en avant,"
    echo "   par make update une fois l'amont porteur du correctif."
  else
    echo "   l'application reste arrêtée. make rollback ramène la version que la dernière mise à jour a consignée ;"
    echo "   sans elle, ramener l'arbre à une version qui ne les attend pas."
  fi
elif [ -n "$INCONNUES" ]; then
  echo "   Elle porte des migrations que l'arbre ne connaît pas ($(echo $INCONNUES)) :"
  echo "   l'application reste arrêtée. make update ramène la version qui les porte."
elif [ -n "$APPLICATION" ]; then
  echo "→ Redémarrage : $APPLICATION"
  SERVICES="$APPLICATION"
  docker compose up --detach --no-deps $SERVICES
  scripts/ci/wait_for_web.sh
  # `/up` answers for `web` alone: a worker that dies at boot would go unseen.
  EN_ROUTE=$(docker compose ps --status running --services)
  for service in $SERVICES; do
    echo "$EN_ROUTE" | grep -qx "$service" || { echo "❌ $service ne tourne pas après le redémarrage." >&2; docker compose ps $SERVICES >&2; exit 1; }
  done
else
  echo "   L'application n'était pas en route et le reste : docker compose up --detach --no-deps web worker la démarre."
fi
