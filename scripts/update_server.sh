#!/bin/sh
# Brings a running server up to date: tree pulled, environment checked, image
# rebuilt, schema migrated, assets compiled, application restarted.
#
# It keeps what it replaces — the commit it started from, in
# sauvegardes/.mise-a-jour, and the application's image, under the tag
# `precedente` — for scripts/rollback_server.sh. When migrations are pending it
# stops `web`, `worker` and `fake-france-connect`, and takes a backup before the
# first: the repository allows a schema change with no compatibility window, so
# the old code may not read what a migration lays down.
#
# When the tree names a more recent major version of PostgreSQL than the
# cluster in service, it stops the same services, takes the same backup on the
# cluster in service, and plays scripts/upgrade_postgres.sh before the
# migrations. A tree naming an older one is refused before anything stops.
#
# What a pull changes in the gateway's configuration is not its business:
# scripts/configure_domibus.sh is — the notification it writes, alone with
# `notification`; the PMode and the certificates, only when PMODE_FILE and
# KEYSTORE_TRUSTSTORE_DIR name them. docs/deploiement.md says when to
# replay it.
#
# Usage: make update   (or scripts/update_server.sh)
#
# Replayable: every step does only what the tree asks of it, and an update that
# stopped on a check resumes from the beginning once the check passes.

set -e

cd "$(dirname "$0")/.."

# The pull replaces this very file, and `sh` reads a script as it runs it: the
# rest would be played half on one version, half on the next. So the pulled
# copy is handed the run, and the variable tells it not to pull again. Fast
# forward only — a server has nothing of its own to merge, and a tree that
# cannot be fast-forwarded is one somebody edited in place, which is worth
# stopping on.
if [ -z "${MISE_A_JOUR_TIREE:-}" ]; then
  echo "→ Dépôt"
  MISE_A_JOUR_DEPART=$(git rev-parse HEAD)
  git pull --ff-only
  MISE_A_JOUR_TIREE=1 MISE_A_JOUR_DEPART="$MISE_A_JOUR_DEPART" exec scripts/update_server.sh "$@"
fi

# Whether a service has a container, running or not: what the operator started
# is what this script restarts, and what they never started stays down.
exists() {
  [ -n "$(docker compose ps --all --quiet "$1" 2>/dev/null)" ]
}

UPDATE_STATE_FILE=sauvegardes/.mise-a-jour

updateState() {
  [ ! -f "$UPDATE_STATE_FILE" ] || sed -n "s/^$1=//p" "$UPDATE_STATE_FILE" | head -n 1
}

# ARRIVEE is the version the last update or rollback left running, the one
# whose image `web` still carries until the next build.
writeState() {
  mkdir -p sauvegardes
  printf 'ETAT=%s\nCOMMIT=%s\nSAUVEGARDE=%s\nARRIVEE=%s\n' "$1" "$2" "$3" "${4:-}" > "$UPDATE_STATE_FILE.tmp"
  mv "$UPDATE_STATE_FILE.tmp" "$UPDATE_STATE_FILE"
}

# Before anything is built, and before the image of the version that runs is
# kept: a variable a template gained since the last update would otherwise be
# found by `web` refusing to boot, with the old container already gone — and
# one docker-compose.yml interpolates under `:?` empties the name read below,
# which would record a rollback with no image to lead to.
echo "→ Fichiers d'environnement"
scripts/check_environment.sh
scripts/check_secrets.sh

IMAGE=$(docker compose config --images | grep '^oots-france-app-' | head -n 1)

. scripts/postgres_versions.sh

afterUpgrade() {
  commitBeforeUpgrade "$(updateState COMMIT)"
}

# What the rollback leads to, recorded before anything else can stop the run.
# An update that stopped half-way and is replayed records nothing: the rollback
# must lead to the last version that succeeded, not to the one that failed. A
# pull that brought nothing records nothing either, or the rollback would lead
# to the version it leaves. The departure is the version the last update or
# rollback left running — a tree pulled by hand since then does not hide it —;
# without one recorded, the commit the copy that pulled started from, or failing
# that ORIG_HEAD, which a fast-forward sets.
DEPARTURE=$(updateState ARRIVEE)
[ -n "$DEPARTURE" ] || DEPARTURE="${MISE_A_JOUR_DEPART:-$(git rev-parse -q --verify ORIG_HEAD || true)}"
if [ "$(updateState ETAT)" != en_cours ] && [ -n "$DEPARTURE" ] && [ "$DEPARTURE" != "$(git rev-parse HEAD)" ]; then
  echo "→ Version gardée pour le retour : $(git rev-parse --short "$DEPARTURE")"
  writeState en_cours "$DEPARTURE" ""
  if docker image inspect "$IMAGE" > /dev/null 2>&1; then
    docker tag "$IMAGE" "$IMAGE:precedente"
  else
    echo "⚠️  Aucune image $IMAGE à garder : make rollback la réclamera." >&2
  fi
fi

POSTGRES_TREE=$(treeVersion)
POSTGRES_CLUSTER=$(clusterVersion)
if [ -n "$POSTGRES_CLUSTER" ] && [ "$POSTGRES_TREE" -lt "$POSTGRES_CLUSTER" ]; then
  {
    echo "❌ L'arbre tiré nomme PostgreSQL $POSTGRES_TREE, et la base de l'application est en PostgreSQL $POSTGRES_CLUSTER :"
    echo "   aucune image ne la sert en version antérieure. Rien n'a été arrêté ni recréé."
    if afterUpgrade; then
      echo "   La base a changé de version majeure depuis la version consignée : corriger en avant, par une mise à jour dont l'arbre nomme PostgreSQL $POSTGRES_CLUSTER."
    else
      echo "   Ramener l'arbre à la version qui tourne :"
      echo "     make rollback"
    fi
  } >&2
  exit 1
fi
POSTGRES_UPGRADE=""
[ -z "$POSTGRES_CLUSTER" ] || [ "$POSTGRES_TREE" -eq "$POSTGRES_CLUSTER" ] || POSTGRES_UPGRADE=1

echo "→ Image de l'application"
. scripts/image_target.sh
docker compose build web

# Without a departure recorded by this update — the tree unchanged since the
# version running — there is no version before to go back to: the restoration
# alone is offered.
ROLLBACK_AVAILABLE=""
[ "$(updateState ETAT)" != en_cours ] || [ -z "$(updateState COMMIT)" ] || ROLLBACK_AVAILABLE=1
rollbackAdvice() {
  if afterUpgrade; then
    echo "   La base a changé de version majeure depuis la version consignée : make rollback refuserait." >&2
    echo "   Corriger en avant, par une mise à jour qui porte le correctif : make update." >&2
  elif [ -n "$ROLLBACK_AVAILABLE" ]; then
    echo "     make rollback" >&2
  else
    echo "   Aucune version d'avant n'est consignée : make rollback n'a rien à ramener." >&2
  fi
}

# Not restarted on failure: the checkout is mounted in `web`, which would
# load the pulled code on the old image.
stopApplication() {
  echo "→ Arrêt de web et worker"
  docker compose stop web worker fake-france-connect
  trap '[ $? -eq 0 ] || echo "   web, worker et fake-france-connect restent arrêtés." >&2' EXIT
}

# A replay after a failure takes a new backup and keeps the one it recorded:
# the backup the rollback needs is the one from before the first migration, or
# the upgrade, of this update. A rollback ends the update, so what follows it
# records afresh.
backup() {
  KEPT_BACKUP=$(updateState SAUVEGARDE)
  BACKUP=$(date -u +%Y-%m-%dT%H%M%S)
  echo "→ Sauvegarde avant $1 : $BACKUP"
  if ! POSTGRES_RUNNING=1 scripts/backup_server.sh "$BACKUP"; then
    echo >&2
    echo "❌ La sauvegarde a échoué : $2. Lever la cause et rejouer make update, ou revenir :" >&2
    if afterUpgrade && [ -n "$KEPT_BACKUP" ]; then
      echo "     make restore BACKUP=$KEPT_BACKUP ONLY=application OVERWRITE=application" >&2
    fi
    rollbackAdvice
    exit 1
  fi
  TO_RESTORE="$BACKUP"
  if [ -n "$ROLLBACK_AVAILABLE" ]; then
    if [ -n "$KEPT_BACKUP" ] && [ -d "sauvegardes/$KEPT_BACKUP" ]; then
      TO_RESTORE="$KEPT_BACKUP"
    else
      writeState en_cours "$(updateState COMMIT)" "$BACKUP"
    fi
  fi
}

if [ -n "$POSTGRES_UPGRADE" ]; then
  stopApplication
  backup "la montée de PostgreSQL" "la base n'a pas été montée"
  echo "→ Montée de PostgreSQL $POSTGRES_CLUSTER à $POSTGRES_TREE"
  UPGRADE_STATUS=0
  RERUN="make update" scripts/upgrade_postgres.sh || UPGRADE_STATUS=$?
  if [ "$UPGRADE_STATUS" -eq 1 ]; then
    echo "   Ou revenir :" >&2
    rollbackAdvice
  fi
  [ "$UPGRADE_STATUS" -eq 0 ] || exit 1
else
  scripts/start_postgres.sh
fi

# On the new image. Read apart from the filter: in a pipeline, a status that cannot be read would
# pass for a schema with nothing pending.
pendingMigrations() {
  status=$(docker compose run --rm --no-deps -T web bundle exec rails db:migrate:status) || return 1
  echo "$status" | awk '$1 == "down" { print $2 }'
}

echo "→ Migrations en attente"
if ! PENDING=$(pendingMigrations); then
  if [ -n "$POSTGRES_UPGRADE" ]; then
    echo "❌ L'état des migrations est illisible, après la montée : la base est en PostgreSQL $POSTGRES_TREE, aucune migration n'a été jouée. Lever la cause et rejouer make update ; pour remettre la base d'avant la mise à jour :" >&2
    echo "     make restore BACKUP=$TO_RESTORE ONLY=application OVERWRITE=application" >&2
    rollbackAdvice
  else
    echo "❌ L'état des migrations est illisible : rien n'a été arrêté ni migré." >&2
  fi
  exit 1
fi

if [ -z "$PENDING" ]; then
  if [ -n "$POSTGRES_UPGRADE" ]; then
    echo "  Aucune."
  else
    echo "  Aucune : l'ancienne version sert jusqu'au redémarrage."
  fi
  docker compose run --rm --no-deps web bundle exec rails db:prepare
else
  echo "  $(echo "$PENDING" | wc -l | tr -d ' ') : $(echo $PENDING)"

  # The upgrade has just taken its backup, services stopped since: nothing was
  # written that a second one would hold.
  if [ -z "$POSTGRES_UPGRADE" ]; then
    stopApplication
    backup migration "aucune migration n'a été jouée"
  fi

  echo "→ Migrations"
  if ! docker compose run --rm --no-deps web bundle exec rails db:prepare; then
    echo >&2
    echo "❌ Une migration a échoué ; l'application reste arrêtée." >&2
    if REMAINING=$(pendingMigrations); then
      for version in $PENDING; do
        if echo "$REMAINING" | grep -qx "$version"; then
          echo "   Échouée : $version" >&2
          break
        fi
        echo "   Passée : $version" >&2
      done
    else
      echo "   L'état des migrations est illisible : lesquelles ont passé n'est pas connu." >&2
    fi
    echo >&2
    if afterUpgrade; then
      echo "   Pour remettre la base d'avant la mise à jour, dans PostgreSQL $POSTGRES_TREE qui la sert désormais :" >&2
    else
      echo "   Pour revenir à la version précédente, dans cet ordre :" >&2
    fi
    echo "     make restore BACKUP=$TO_RESTORE ONLY=application OVERWRITE=application" >&2
    rollbackAdvice
    exit 1
  fi
fi

# Replayed after every `db:prepare`, for the reason lib/database_privileges.rb
# gives. The two registrations of the demonstration procedure are put back
# beside them: an update must not leave `/demonstration` without a requester.
docker compose run --rm --no-deps web bundle exec rails db:privileges demo:register

# Propshaft serves nothing in production, and the files land in the repository,
# which the composition mounts over the image: they are compiled here, after the
# build, and never in it.
echo "→ Feuilles de style et scripts"
make assets

# The fake FranceConnect+ borrows `web`'s network namespace, which the recreation
# of `web` destroys: it is recreated with it, where the operator started it.
SERVICES="web worker"
! exists fake-france-connect || SERVICES="$SERVICES fake-france-connect"

# Without `--no-deps`, Compose would recreate whatever `web` depends on whose
# definition changed — the gateway and its database, on a new image the day
# docker-compose.yml names one. Bringing them up to a new version is a
# procedure of its own, with a backup first: docs/deploiement.md says it.
echo "→ Redémarrage : $SERVICES"
docker compose up --detach --no-deps $SERVICES
trap - EXIT

echo "→ Vérification"
scripts/ci/wait_for_web.sh
# `/up` answers for `web` alone: a worker that dies at boot would go unseen.
RUNNING=$(docker compose ps --status running --services)
for service in $SERVICES; do
  echo "$RUNNING" | grep -qx "$service" || { echo "❌ $service ne tourne pas après le redémarrage." >&2; docker compose ps $SERVICES >&2; exit 1; }
done

# The image the gateway runs, against the one the pulled composition names.
imageOf() {
  docker inspect --format '{{.Config.Image}}' "$(docker compose ps --all --quiet "$1")"
}
namedImage() {
  docker compose config --format json "$1" | python3 -c "import json, sys; print(json.load(sys.stdin)['services'][sys.argv[1]]['image'])" "$1"
}
GATEWAY_TO_UPGRADE=""
for service in domibus mysql; do
  if exists "$service" && [ "$(imageOf "$service")" != "$(namedImage "$service")" ]; then
    GATEWAY_TO_UPGRADE="$GATEWAY_TO_UPGRADE $service"
  fi
done

writeState terminee "$(updateState COMMIT)" "$(updateState SAUVEGARDE)" "$(git rev-parse HEAD)"

echo
if afterUpgrade; then
  echo "✅ Mise à jour terminée. La base de l'application a changé de version majeure de PostgreSQL : make rollback refusera de revenir à $(git rev-parse --short "$(updateState COMMIT)"), qui nomme la précédente."
elif [ -n "$(updateState COMMIT)" ]; then
  echo "✅ Mise à jour terminée. make rollback ramène $(git rev-parse --short "$(updateState COMMIT)")."
else
  echo "✅ Mise à jour terminée."
fi
cat <<'END'

   Si elle touchait la notification de la passerelle, rejouer
   scripts/configure_domibus.sh notification puis redémarrer la passerelle ;
   le PMode ou les certificats se rechargent en nommant PMODE_FILE et
   KEYSTORE_TRUSTSTORE_DIR : docs/deploiement.md, « Mettre à jour ».
END

if [ -n "$GATEWAY_TO_UPGRADE" ]; then
  cat <<END

⚠️  La passerelle n'a pas été touchée, et docker-compose.yml en nomme une
   autre image (conteneurs :$GATEWAY_TO_UPGRADE). La monter est une procédure à
   part, sauvegarde d'abord : docs/deploiement.md, « Monter la passerelle d'un
   serveur dont la base existe ».
END
fi
