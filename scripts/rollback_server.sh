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
if [ -z "${RETOUR_COPIE:-}" ]; then
  RACINE=$(cd "$(dirname "$0")/.." && pwd)
  COPIE=$(mktemp)
  cp "$0" "$COPIE"
  RETOUR_COPIE="$COPIE" RACINE="$RACINE" exec sh "$COPIE" "$@"
fi
# Past the stop, a failure leaves the application in a state worth naming.
ARRETEE=""
termine() {
  status=$?
  rm -f "$RETOUR_COPIE"
  [ "$status" -eq 0 ] || [ -z "$ARRETEE" ] || echo "❌ Retour inachevé : l'arbre est à $(git rev-parse --short HEAD), et $SERVICES ne servent pas. Lever la cause, puis relancer make rollback." >&2
}
trap termine EXIT
cd "$RACINE"

lisVariable() {
  valeur=$(sed -n "s/^$1=//p" "$2" | head -n 1)
  valeur="${valeur%% #*}"
  if [ -z "$valeur" ]; then
    echo "❌ $1 est absente de $2 : compléter ce fichier." >&2
    exit 1
  fi
  echo "$valeur"
}

existe() {
  [ -n "$(docker compose ps --all --quiet "$1" 2>/dev/null)" ]
}

ETAT_MISE_A_JOUR=sauvegardes/.mise-a-jour
etatMiseAJour() {
  [ ! -f "$ETAT_MISE_A_JOUR" ] || sed -n "s/^$1=//p" "$ETAT_MISE_A_JOUR" | head -n 1
}

COMMIT=$(etatMiseAJour COMMIT)
if [ -z "$COMMIT" ]; then
  echo "❌ Aucune mise à jour consignée dans $ETAT_MISE_A_JOUR : rien à défaire." >&2
  exit 1
fi
SAUVEGARDE=$(etatMiseAJour SAUVEGARDE)
COURT=$(git rev-parse --short "$COMMIT")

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

NOM_BASE=$(lisVariable NOM_BASE_DE_DONNEES .env.oots)

# No image of an older major version serves the cluster: past an upgrade of
# PostgreSQL, the fix is carried forward.
. scripts/postgres_versions.sh
POSTGRES_COMMIT=$(versionDuCommit "$COMMIT")
POSTGRES_CLUSTER=$(versionCluster)
if [ -n "$POSTGRES_COMMIT" ] && [ -n "$POSTGRES_CLUSTER" ] && [ "$POSTGRES_COMMIT" -lt "$POSTGRES_CLUSTER" ]; then
  {
    echo "❌ $COURT nomme PostgreSQL $POSTGRES_COMMIT, une version majeure plus ancienne que celle de la base de l'application,"
    echo "   en PostgreSQL $POSTGRES_CLUSTER depuis sa montée : aucune image ne l'y servirait. Rien n'a été touché."
    echo "   Corriger en avant, par une mise à jour qui porte le correctif : make update."
  } >&2
  exit 1
fi

# Started on the version of the cluster, never recreated on the image of the
# tree being left: after an upgrade that failed, that image is of a version the
# cluster is not.
echo "→ Schéma de la base, contre $COURT"
scripts/start_postgres.sh --en-service > /dev/null
APPLIQUEES=$(docker compose exec -T postgres sh -c 'psql -tA -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$1" -c "SELECT version FROM schema_migrations ORDER BY version"' sh "$NOM_BASE")
CONNUES=$(git ls-tree --name-only "$COMMIT" db/migrate/ | sed -n 's|^db/migrate/\([0-9]*\)_.*|\1|p')

INCONNUES=""
for version in $APPLIQUEES; do
  echo "$CONNUES" | grep -qx "$version" || INCONNUES="$INCONNUES $version"
done

if [ -n "$INCONNUES" ]; then
  {
    echo "❌ La base porte des migrations que $COURT ne connaît pas :$INCONNUES"
    echo "   L'ancienne version ne démarre pas sur ce schéma. Rien n'a été touché."
    if [ -z "$SAUVEGARDE" ]; then
      echo "   La dernière mise à jour n'a pris aucune sauvegarde : restaurer une sauvegarde antérieure à ces migrations."
    elif [ ! -d "sauvegardes/$SAUVEGARDE" ]; then
      echo "   La sauvegarde prise avant elles, $SAUVEGARDE, n'existe plus."
    else
      echo "   Restaurer la sauvegarde prise avant elles, ce qui efface ce qui s'est écrit depuis, puis relancer le retour :"
      echo "     make restore SAUVEGARDE=$SAUVEGARDE SEULEMENT=application ECRASER=application"
      echo "     make rollback"
    fi
  } >&2
  exit 1
fi

SERVICES="web worker"
! existe fake-france-connect || SERVICES="$SERVICES fake-france-connect"

echo "→ Arrêt : $SERVICES"
ARRETEE=1
docker compose stop $SERVICES

# The branch is moved, not HEAD detached: the next `git pull --ff-only` brings
# the newer version back. `--keep` rather than `--hard`, so that nothing local
# is ever overwritten.
echo "→ Arbre à $COURT"
git reset --keep "$COMMIT"
# What runs is now this version, whatever fails next: a `make update` relaunched
# from here must take it, and not the one it leaves, for its departure.
printf 'ETAT=%s\nCOMMIT=%s\nSAUVEGARDE=%s\nARRIVEE=%s\n' "$(etatMiseAJour ETAT)" "$COMMIT" "$SAUVEGARDE" "$COMMIT" > "$ETAT_MISE_A_JOUR"

echo "→ Image gardée"
docker tag "$IMAGE:precedente" "$IMAGE"

echo "→ Feuilles de style et scripts"
make assets

echo "→ Redémarrage : $SERVICES"
docker compose up --detach --no-deps --force-recreate $SERVICES

# Written here and not taken from scripts/ci/wait_for_web.sh: the commit this
# leads to may predate it.
PORT_OOTS_FRANCE=$(lisVariable PORT_OOTS_FRANCE .env)
echo "→ Vérification : l'application répond sur le port $PORT_OOTS_FRANCE"
DEBUT=$(date +%s)
while true; do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$PORT_OOTS_FRANCE/up" || true)
  [ "$code" != 200 ] || break
  if [ $(($(date +%s) - DEBUT)) -gt 120 ]; then
    echo "❌ L'application ne répond pas après 120 s (dernier code : $code)." >&2
    docker compose ps web worker >&2
    docker compose logs --tail 50 web >&2
    exit 1
  fi
  sleep 2
done

# `/up` answers for `web` alone: a worker that dies at boot would go unseen.
EN_ROUTE=$(docker compose ps --status running --services)
for service in $SERVICES; do
  echo "$EN_ROUTE" | grep -qx "$service" || { echo "❌ $service ne tourne pas après le redémarrage." >&2; docker compose ps $SERVICES >&2; exit 1; }
done

# The update is over: the next one records its own departure, rather than
# taking itself for the replay of this one.
printf 'ETAT=revenue\nCOMMIT=%s\nSAUVEGARDE=%s\nARRIVEE=%s\n' "$COMMIT" "$SAUVEGARDE" "$COMMIT" > "$ETAT_MISE_A_JOUR"

echo
echo "✅ Retour à $COURT. make update ramènera la version suivante."
