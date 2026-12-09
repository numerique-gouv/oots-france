# Sourced, from the root of the checkout, by the scripts that start `postgres`:
# which major version of PostgreSQL the tree names, which one a commit named,
# which one the cluster the volume holds was written by, and the two ways of
# starting `postgres` that follow from them.
#
# The image refuses to start beside a cluster of another major version: when
# its PGDATA is `/var/lib/postgresql/$PG_MAJOR/docker` and holds nothing, any
# `PG_VERSION` under `/var/lib/postgresql/*/docker` stops its entrypoint
# (https://github.com/docker-library/postgres/blob/d01214e73b32f5c9795c54fc70ee169fbb9ea03d/19/alpine3.25/docker-entrypoint.sh,
# docker_setup_env). Recreating `postgres` on the image of another version thus
# leaves the application without a database: scripts/upgrade_postgres.sh moves
# the data across, and nothing else recreates the container across versions.

# The database of the application, under the name `POSTGRES_DB` creates it in
# docker-compose.yml and config/database.yml connects to — the same on every
# deployment, and spec/ci/fixed_names_spec.rb refuses the writings
# drifting apart. Here because every script that names it sources this file.
BASE_APPLICATION=oots_france

versionArbre() {
  _pg_images=$(docker compose config --images) || return 1
  _pg_version=$(echo "$_pg_images" | sed -n 's/^postgres:\([0-9][0-9]*\).*/\1/p' | head -n 1)
  if [ -z "$_pg_version" ]; then
    echo "❌ docker-compose.yml ne nomme pour postgres aucune image postgres:<version> : rien n'a été touché." >&2
    return 1
  fi
  echo "$_pg_version"
}

# Empty when the commit is unknown or its composition names no such image.
versionDuCommit() {
  git show "$1:docker-compose.yml" 2>/dev/null | sed -n 's/^ *image: *postgres:\([0-9][0-9]*\).*/\1/p' | head -n 1
}

# Read in the volume rather than on the container, which `make down` removes
# and the volume outlives. Empty on a fresh volume.
versionCluster() {
  _pg_versions=$(docker compose run --rm --no-deps -T --entrypoint sh postgres -c 'for f in /var/lib/postgresql/*/docker/PG_VERSION; do [ ! -e "$f" ] || cat "$f" || exit 1; done') || {
    echo "❌ Le volume de postgres est illisible : rien n'a été touché." >&2
    return 1
  }
  if [ "$(echo "$_pg_versions" | grep -c .)" -gt 1 ]; then
    echo "❌ Le volume de postgres porte un cluster de chacune de ces versions : $(echo $_pg_versions). Aucune image ne démarre dans cet état ; docs/deploiement.md, « Monter la base de l'application d'une version majeure de PostgreSQL », dit lequel garder." >&2
    return 1
  fi
  echo "$_pg_versions"
}

# Whether the cluster in service is of a more recent major version than the
# commit $1 names — the state past an upgrade, where scripts/rollback_server.sh
# refuses to go back to that commit and the fix is carried forward.
commitAvantMontee() {
  [ -n "$1" ] || return 1
  _pg_avant=$(versionDuCommit "$1")
  _pg_maintenant=$(versionCluster) || return 1
  [ -n "$_pg_avant" ] && [ -n "$_pg_maintenant" ] && [ "$_pg_avant" -lt "$_pg_maintenant" ]
}

# For every command but the upgrade and what surrounds it: `postgres` started
# on the tree's image, or not at all.
demarrePostgres() {
  _pg_arbre=$(versionArbre) || return 1
  _pg_cluster=$(versionCluster) || return 1
  if [ -n "$_pg_cluster" ] && [ "$_pg_cluster" != "$_pg_arbre" ]; then
    if [ "$_pg_arbre" -gt "$_pg_cluster" ]; then
      echo "❌ docker-compose.yml nomme PostgreSQL $_pg_arbre, et la base de l'application est en PostgreSQL $_pg_cluster : rien n'a été touché. La monter d'abord : make upgrade-postgres — sur un serveur, make update la joue." >&2
    else
      echo "❌ docker-compose.yml nomme PostgreSQL $_pg_arbre, et la base de l'application est déjà en PostgreSQL $_pg_cluster : l'arbre est en retard sur la base. Rien n'a été touché ; ramener l'arbre à une version qui nomme PostgreSQL $_pg_cluster." >&2
    fi
    return 1
  fi
  docker compose up --detach --no-deps postgres
}

# The cluster in service, started on the image of its own version whatever the
# tree names: the container it already has when that one is of its version,
# otherwise one created on the tree's image with the major version replaced.
demarrePostgresEnService() {
  _pg_arbre=$(versionArbre) || return 1
  _pg_cluster=$(versionCluster) || return 1
  if [ -z "$_pg_cluster" ] || [ "$_pg_cluster" = "$_pg_arbre" ]; then
    docker compose up --detach --no-deps postgres
    return
  fi
  _pg_conteneur=$(docker compose ps --all --quiet postgres) || return 1
  if [ -n "$_pg_conteneur" ] && [ "$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$_pg_conteneur" | sed -n 's/^PG_MAJOR=//p')" = "$_pg_cluster" ]; then
    docker compose start postgres
    return
  fi
  _pg_image=$(docker compose config --images | grep '^postgres:' | head -n 1 | sed "s/^postgres:[0-9][0-9]*/postgres:$_pg_cluster/")
  _pg_fichier=$(mktemp)
  printf 'services:\n  postgres:\n    image: %s\n' "$_pg_image" > "$_pg_fichier"
  set -- -f docker-compose.yml
  [ ! -f docker-compose.override.yml ] || set -- "$@" -f docker-compose.override.yml
  _pg_statut=0
  docker compose "$@" -f "$_pg_fichier" up --detach --no-deps postgres || _pg_statut=$?
  rm -f "$_pg_fichier"
  return "$_pg_statut"
}
