#!/bin/sh
# Brings the server back to the version before the last `make update`: the tree
# at the commit it started from, the assets compiled for it, `web`, `worker`
# and, where it has a container, `fake-france-connect` on the image it kept.
#
# It never restores a database itself: restoring erases what was written since,
# the exchange log included. While the application's database carries a
# migration the commit does not know, it names the backup to restore and the
# command, and touches nothing.
#
# Usage: make rollback   (or scripts/rollback_server.sh)

set -e

# The reset below replaces this very file, or removes it, and `sh` reads a
# script as it runs it: the run goes on from a copy.
if [ -z "${ROLLBACK_COPY:-}" ]; then
  ROOT=$(cd "$(dirname "$0")/.." && pwd)
  COPY=$(mktemp)
  cp "$0" "$COPY"
  ROLLBACK_COPY="$COPY" ROOT="$ROOT" exec sh "$COPY" "$@"
fi
# Past the stop, a failure leaves the application in a state worth naming.
STOPPED=""
finish() {
  status=$?
  rm -f "$ROLLBACK_COPY"
  [ "$status" -eq 0 ] || [ -z "$STOPPED" ] || echo "❌ Retour inachevé : l'arbre est à $(git rev-parse --short HEAD), et $SERVICES ne servent pas. Lever la cause, puis relancer make rollback." >&2
}
trap finish EXIT
cd "$ROOT"

readVariable() {
  value=$(sed -n "s/^$1=//p" "$2" | head -n 1)
  value="${value%% #*}"
  if [ -z "$value" ]; then
    echo "❌ $1 est absente de $2 : compléter ce fichier." >&2
    exit 1
  fi
  echo "$value"
}

exists() {
  [ -n "$(docker compose ps --all --quiet "$1" 2>/dev/null)" ]
}

UPDATE_STATE_FILE=sauvegardes/.mise-a-jour
updateState() {
  [ ! -f "$UPDATE_STATE_FILE" ] || sed -n "s/^$1=//p" "$UPDATE_STATE_FILE" | head -n 1
}

COMMIT=$(updateState COMMIT)
if [ -z "$COMMIT" ]; then
  echo "❌ Aucune mise à jour consignée dans $UPDATE_STATE_FILE : rien à défaire." >&2
  exit 1
fi
BACKUP=$(updateState SAUVEGARDE)
SHORT_COMMIT=$(git rev-parse --short "$COMMIT")

IMAGE=$(docker compose config --images | grep '^oots-france-app-' | head -n 1)
if ! docker image inspect "$IMAGE:precedente" > /dev/null 2>&1; then
  echo "❌ L'image $IMAGE:precedente, que make update garde, n'existe pas : le retour n'a rien sur quoi démarrer." >&2
  exit 1
fi

if ! git diff --quiet HEAD; then
  echo "❌ L'arbre porte des modifications suivies : les retirer ou les mettre de côté avant le retour." >&2
  git status --short --untracked-files=no >&2
  exit 1
fi

# No image of an older major version serves the cluster: past an upgrade of
# PostgreSQL, the fix is carried forward.
. scripts/postgres_versions.sh
POSTGRES_COMMIT=$(commitVersion "$COMMIT")
POSTGRES_CLUSTER=$(clusterVersion)
if [ -n "$POSTGRES_COMMIT" ] && [ -n "$POSTGRES_CLUSTER" ] && [ "$POSTGRES_COMMIT" -lt "$POSTGRES_CLUSTER" ]; then
  {
    echo "❌ $SHORT_COMMIT nomme PostgreSQL $POSTGRES_COMMIT, une version majeure plus ancienne que celle de la base de l'application,"
    echo "   en PostgreSQL $POSTGRES_CLUSTER depuis sa montée : aucune image ne l'y servirait. Rien n'a été touché."
    echo "   Corriger en avant, par une mise à jour qui porte le correctif : make update."
  } >&2
  exit 1
fi

# Started on the version of the cluster, never recreated on the image of the
# tree being left: after an upgrade that failed, that image is of a version the
# cluster is not.
echo "→ Schéma de la base, contre $SHORT_COMMIT"
scripts/start_postgres.sh --en-service > /dev/null
APPLIED=$(docker compose exec -T postgres sh -c 'psql -tA -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$1" -c "SELECT version FROM schema_migrations ORDER BY version"' sh "$APPLICATION_DATABASE")
KNOWN=$(git ls-tree --name-only "$COMMIT" db/migrate/ | sed -n 's|^db/migrate/\([0-9]*\)_.*|\1|p')

UNKNOWN=""
for version in $APPLIED; do
  echo "$KNOWN" | grep -qx "$version" || UNKNOWN="$UNKNOWN $version"
done

if [ -n "$UNKNOWN" ]; then
  {
    echo "❌ La base porte des migrations que $SHORT_COMMIT ne connaît pas :$UNKNOWN"
    echo "   L'ancienne version ne démarre pas sur ce schéma. Rien n'a été touché."
    if [ -z "$BACKUP" ]; then
      echo "   La dernière mise à jour n'a pris aucune sauvegarde : restaurer une sauvegarde antérieure à ces migrations."
    elif [ ! -d "sauvegardes/$BACKUP" ]; then
      echo "   La sauvegarde prise avant elles, $BACKUP, n'existe plus."
    else
      echo "   Restaurer la sauvegarde prise avant elles, ce qui efface ce qui s'est écrit depuis, puis relancer le retour :"
      echo "     make restore BACKUP=$BACKUP ONLY=application OVERWRITE=application"
      echo "     make rollback"
    fi
  } >&2
  exit 1
fi

SERVICES="web worker"
! exists fake-france-connect || SERVICES="$SERVICES fake-france-connect"

echo "→ Arrêt : $SERVICES"
STOPPED=1
docker compose stop $SERVICES

# The branch is moved, not HEAD detached: the next `git pull --ff-only` brings
# the newer version back. `--keep` rather than `--hard`, so that nothing local
# is ever overwritten.
echo "→ Arbre à $SHORT_COMMIT"
git reset --keep "$COMMIT"
# What runs is now this version, whatever fails next: a `make update` relaunched
# from here must take it, and not the one it leaves, for its departure.
printf 'ETAT=%s\nCOMMIT=%s\nSAUVEGARDE=%s\nARRIVEE=%s\n' "$(updateState ETAT)" "$COMMIT" "$BACKUP" "$COMMIT" > "$UPDATE_STATE_FILE"

echo "→ Image gardée"
docker tag "$IMAGE:precedente" "$IMAGE"

echo "→ Feuilles de style et scripts"
make assets

echo "→ Redémarrage : $SERVICES"
docker compose up --detach --no-deps --force-recreate $SERVICES

# Written here and not taken from scripts/ci/wait_for_web.sh: the commit this
# leads to may predate it.
PORT_OOTS_FRANCE=$(readVariable PORT_OOTS_FRANCE .env)
echo "→ Vérification : l'application répond sur le port $PORT_OOTS_FRANCE"
START=$(date +%s)
while true; do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$PORT_OOTS_FRANCE/up" || true)
  [ "$code" != 200 ] || break
  if [ $(($(date +%s) - START)) -gt 120 ]; then
    echo "❌ L'application ne répond pas après 120 s (dernier code : $code)." >&2
    docker compose ps web worker >&2
    docker compose logs --tail 50 web >&2
    exit 1
  fi
  sleep 2
done

# `/up` answers for `web` alone: a worker that dies at boot would go unseen.
RUNNING=$(docker compose ps --status running --services)
for service in $SERVICES; do
  echo "$RUNNING" | grep -qx "$service" || { echo "❌ $service ne tourne pas après le redémarrage." >&2; docker compose ps $SERVICES >&2; exit 1; }
done

# The update is over: the next one records its own departure, rather than
# taking itself for the replay of this one.
printf 'ETAT=revenue\nCOMMIT=%s\nSAUVEGARDE=%s\nARRIVEE=%s\n' "$COMMIT" "$BACKUP" "$COMMIT" > "$UPDATE_STATE_FILE"

echo
echo "✅ Retour à $SHORT_COMMIT. make update ramènera la version suivante."
