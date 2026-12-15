#!/bin/sh
# Creates a git worktree for working in parallel (LLM agents or humans). The
# worktree is created under .worktrees/ (an unversioned directory), with a branch
# of the same name, and the unversioned environment files are copied into it —
# their ports shifted so the worktree's stack can run at the same time as the
# main checkout's.
#
# Usage: scripts/worktree.sh <branch-name>

set -e

if [ -z "$1" ]; then
  echo "Usage : scripts/worktree.sh <nom-de-branche>" >&2
  exit 1
fi

NAME="$1"
# Run from a worktree, --show-toplevel would return that worktree's root and the
# new worktree would end up nested inside it: we climb back to the main checkout,
# whose .git directory --git-common-dir always gives.
ROOT="$(dirname "$(cd "$(git rev-parse --git-common-dir)" && pwd)")"
WORKTREE_PATH="$ROOT/.worktrees/$NAME"

# Reading the reservations, choosing the shift and writing this worktree's .env
# are distinct steps, and two runs launched together observe the same world, so
# retain the same shift. Nothing releases this lock before the script ends, so it
# covers the three of them.
#
# The kernel releases it once every descriptor referencing it is closed — the one
# a child such as `git worktree add` inherited included, which is why a killed run
# can still hold it for as long as that child lives. No death holds it for ever,
# whatever the signal: nothing has to detect a stale lock, and the .verrou file
# left behind carries no state.
mkdir -p "$ROOT/.worktrees"
LOCK="$ROOT/.worktrees/.verrou"
LOCK_WAIT_MAX=60

if command -v flock >/dev/null 2>&1; then
  exec 9>"$LOCK"
  # `-w` returns the same status whether the wait ran out or flock refused
  # outright, which it does on a file system whose flock(2) is partial — NFS and
  # CIFS, says flock(1). The message therefore names both rather than picking.
  if ! flock -w "$LOCK_WAIT_MAX" 9; then
    echo "❌ Verrou $LOCK non obtenu (attente de $LOCK_WAIT_MAX s)." >&2
    echo "   Rien n'a été créé. Si une autre création de worktree était en cours," >&2
    echo "   attendre qu'elle finisse puis relancer cette commande suffit." >&2
    echo "   Si l'échec est immédiat et se répète, .worktrees/ est sur un système" >&2
    echo "   de fichiers dont flock(2) est incomplet (NFS, CIFS) : déplacer le" >&2
    echo "   dépôt sur un disque local." >&2
    exit 1
  fi
else
  echo "⚠️  flock introuvable : les créations de worktree ne sont pas sérialisées." >&2
  echo "   Deux lancées en même temps peuvent recevoir le même décalage de ports," >&2
  echo "   et leurs deux piles se disputer les mêmes ports de l'hôte." >&2
  echo "   Les créer l'une après l'autre." >&2
fi

# The ports a .env publishes on the host, read instead of being listed here:
# `web`, `domibus` and `postgres` hard-code none of them, so adding a `PORT_`
# variable to .env is enough for it to be shifted with the others.
declared_ports() {
  [ -f "$1" ] || return 0
  sed -n 's/^PORT_[A-Z_0-9]*=\([0-9][0-9]*\).*/\1/p' "$1"
}

SHIFT_MAX=99

# The whole shift is computed from this file.
if [ ! -r "$ROOT/.env" ]; then
  echo "❌ $ROOT/.env introuvable ou illisible." >&2
  echo "   Lancer \`make setup\` dans le dépôt principal avant de créer un worktree." >&2
  exit 1
fi

# A `PORT_` line outside this shape would be ignored everywhere — neither
# reserved, nor shifted, nor displayed — and the worktree's stack would publish
# that port on a neighbour's. Two shapes slip in easily:
#
# A space after the `=`, which the template leaves before its comment. Docker
# compose, for that matter, recognises an end-of-line comment only when it is
# preceded by a space: `PORT_X=8180#note` is to it the value `8180#note`, which
# it refuses with `invalid hostPort`.
#
# A leading zero, more insidious: `port_taken` compares strings, so the `03001` a
# neighbour reserved never matches the `3001` computed here, and the two stacks
# end up on the same port without a word.
refuse_malformed_ports() {
  MALFORMED="$(grep -n '^PORT_' "$1" | grep -vE '^[0-9]+:PORT_[A-Z_0-9]*=[1-9][0-9]*([[:space:]].*)?$' || true)"
  [ -n "$MALFORMED" ] || return 0

  echo "❌ $1 déclare des ports que ce script ne sait pas lire :" >&2
  echo "$MALFORMED" >&2
  echo "   Attendu : PORT_X=<entier positif, sans zéro de tête>, un commentaire" >&2
  echo "   éventuel devant être précédé d'une espace." >&2
  exit 1
}

refuse_malformed_ports "$ROOT/.env"

# An unreadable worktree .env cannot be passed over: the ports it reserves would
# stay invisible and two stacks would fight over them. Detected here rather than
# in the substitution below, whose failure would stop the script under `set -e`
# on nothing but `sed`'s own message.
for file in "$ROOT"/.worktrees/*/.env; do
  [ -e "$file" ] || continue
  if [ ! -r "$file" ]; then
    echo "❌ $file est illisible : les ports qu'il réserve resteraient invisibles." >&2
    exit 1
  fi
  refuse_malformed_ports "$file"
done

MAIN_PORTS="$(declared_ports "$ROOT/.env")"

# What the .env declares is validated once here, where the offending file can
# still be named. Failing which: an empty list makes a shift be retained with no
# port tested at all, a leading zero is read as octal by the shell's arithmetic,
# and a large enough value overflows it into an `Illegal number` that names
# neither the file nor the line.
if [ -z "$MAIN_PORTS" ]; then
  echo "❌ Aucune variable PORT_ exploitable dans $ROOT/.env." >&2
  echo "   La compléter à partir de .env.template." >&2
  exit 1
fi

reject_port() {
  echo "❌ $ROOT/.env déclare le port $1, hors de 1–$((65535 - SHIFT_MAX))." >&2
  echo "   Un port décalé doit rester dans l'espace TCP, zéro de tête exclu." >&2
  exit 1
}

for port in $MAIN_PORTS; do
  # The shape first, the range after: six digits are already absurd for a port,
  # and the pattern rules out at the same stroke the values no 64-bit arithmetic
  # can represent, on which the comparison would fail.
  case "$port" in 0*|??????*) reject_port "$port" ;; esac
  [ "$port" -le $((65535 - SHIFT_MAX)) ] || reject_port "$port"
done

RESERVED_PORTS="$MAIN_PORTS
$(for file in "$ROOT"/.worktrees/*/.env; do
  declared_ports "$file"
done)"

if ! command -v ss >/dev/null 2>&1; then
  echo "⚠️  ss introuvable : seuls les ports déclarés par les .env du dépôt" >&2
  echo "   seront évités, pas ceux qu'un autre programme écoute déjà." >&2
fi

# A port is taken if a .env of this repository declares it, and failing that if
# it is listening. The declaration is what carries the guard rail: it sees the
# stopped stacks, which keep their ports, and it holds for every worktree of the
# repository whatever Docker daemon runs it.
#
# `ss` only catches the port that is occupied without being declared anywhere,
# and on the local daemon alone: a port allocated by a neighbouring daemon
# escapes it. Where `ss` does not exist, the declaration plays alone.
port_taken() {
  if echo "$RESERVED_PORTS" | grep -qx "$1"; then
    return 0
  fi
  ss -Htln "sport = :$1" 2>/dev/null | grep -q .
}

stack_free() {
  for port in $MAIN_PORTS; do
    port_taken $((port + $1)) && return 1
  done
  return 0
}

# One shift for the whole stack: the Domibus console of a worktree shifted by 7
# answers on 8187 when its server answers on 3007. The ports of one stack stay
# readable together that way.
SHIFT=1
while ! stack_free "$SHIFT"; do
  SHIFT=$((SHIFT + 1))
  if [ "$SHIFT" -gt "$SHIFT_MAX" ]; then
    echo "❌ Aucun jeu de ports libre entre +1 et +$SHIFT_MAX de ceux du dépôt principal." >&2
    echo "   Éteindre une pile, ou supprimer un worktree devenu inutile." >&2
    exit 1
  fi
done

if git show-ref --verify --quiet "refs/heads/$NAME"; then
  set -- "$WORKTREE_PATH" "$NAME"
else
  set -- -b "$NAME" "$WORKTREE_PATH"
fi

# The sshfs share of an agent-vm refuses to create any directory named `.claude`,
# and a full checkout dies half-way on it. The worktree then leaves `.claude/` out
# by a sparse checkout of its own: agents read their skills from the main checkout
# and write their workshop files there anyway.
PROBE="$ROOT/.worktrees/.sonde-$$"
mkdir -p "$PROBE"
if mkdir "$PROBE/.claude" 2>/dev/null; then
  rm -rf "$PROBE"
  git worktree add "$@"
else
  rm -rf "$PROBE"
  echo "ℹ️  .claude/ ne peut pas être créé ici : le worktree est extrait sans lui." >&2
  git config extensions.worktreeConfig true
  git worktree add --no-checkout "$@"
  git -C "$WORKTREE_PATH" sparse-checkout set --no-cone '/*' '!/.claude/'
  git -C "$WORKTREE_PATH" checkout
fi

# The value stops at the first non-numeric character, which preserves an
# end-of-line `# comment` — the repository's .env carries one per port.
#
# `[ -n "$line" ]` on top of `read`: on a last line not terminated by a newline,
# `read` fills the variable but returns a non-zero status, and the loop would
# abandon that last line without saying a word.
#
# `printf` and not `echo`: dash's own interprets backslashes without `-e`, and
# would cut in two a password that contains one.
shift_ports() {
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      PORT_*=[0-9]*)
        value="${line#*=}"
        port="${value%%[!0-9]*}"
        printf '%s\n' "${line%%=*}=$((port + SHIFT))${value#$port}"
        ;;
      *)
        printf '%s\n' "$line"
        ;;
    esac
  done
}

# The URLs the application announces of itself aim at these same published ports
# — OOTS_FRANCE_URL and the fake FranceConnect+'s issuer first of all. Leaving
# them on the main checkout's would point the worktree at a neighbour's stack.
#
# Two hosts are rewritten, and for one reason: `web` listens on the very port it
# publishes. `localhost:<port>` is that port seen from the machine, `web:<port>`
# the same one seen from the container network, and a worktree needs both to
# follow its shift, whichever of the two a local file names. What aims at a
# port this file does not declare does not move: `http://domibus:8080` and
# `http://web:4000` are fixed inside the container network, and no shift can
# reach them.
#
# Two expressions per host and per port, for want of a `\b` only GNU sed knows:
# the port followed by a non-digit, and the port at end of line. The
# approximation is wider than a word boundary, which does not cut between a
# digit and a letter — with no effect on the repository's URLs, where a port
# always ends the line or precedes a `/`.
URL_REWRITES=""
for port in $MAIN_PORTS; do
  for host in localhost web; do
    URL_REWRITES="$URL_REWRITES
s|$host:$port\\([^0-9]\\)|$host:$((port + SHIFT))\\1|g
s|$host:$port\$|$host:$((port + SHIFT))|g"
  done
done

# The `.env*` are taken by pattern, which spares keeping a list of them;
# `docker-compose.override.yml` follows no pattern and stays named, so a future
# configuration file outside `.env*` will have to be added here.
#
# Only .env has its `PORT_` shifted, because it alone publishes them on the host.
# Those of the other files designate a port inside the docker network —
# `DATABASE_PORT` is the 5432 the container listens on, which shifting
# would aim into the void.
for source in "$ROOT"/.env* "$ROOT/docker-compose.override.yml"; do
  # These two guards must stay outside the pipeline below: in the `case` that
  # feeds it, `continue` would leave only the left-hand subshell, and `sed` would
  # create an empty file instead of the file being skipped.
  case "$source" in *.template) continue ;; esac
  [ -f "$source" ] || continue

  # Read then transform, and not both in a pipeline: a pipeline returns only the
  # status of its last element as long as `pipefail` is off, which this script
  # leaves it. An unreadable file would otherwise make `sed` succeed on empty
  # input, and so write an empty destination while announcing success.
  if ! ENV_CONTENT="$(case "$source" in
    */.env) shift_ports < "$source" ;;
    *) cat "$source" ;;
  esac)"; then
    echo "❌ Lecture de $source impossible." >&2
    echo "   Le worktree est créé mais inutilisable : git worktree remove $WORKTREE_PATH" >&2
    exit 1
  fi

  # The URLs shift wherever they are written, and not in `.env` alone: `web`
  # listens on the very port it publishes, so a `localhost:<port>` names the same
  # thing from the host and from inside the container network — that is what
  # gives the browser and the container one address for the application, and one
  # issuer for the fake FranceConnect+. Left unshifted, a worktree's `.env.oots`
  # would send both at the main checkout's stack.
  printf '%s\n' "$ENV_CONTENT" | sed "$URL_REWRITES" > "$WORKTREE_PATH/$(basename "$source")"
done

# The keys of config/credentials/ are git-ignored like the .env*, and without
# them the worktree cannot decrypt the identifiers the integration ProConnect
# delivered. Copied rather than linked: a key created or replaced in a worktree
# must then be copied back by hand before `git worktree remove`, which would
# otherwise delete the only copy.
for key in "$ROOT"/config/credentials/*.key; do
  [ -f "$key" ] || continue
  if ! cp -p "$key" "$WORKTREE_PATH/config/credentials/"; then
    echo "❌ Copie de $key impossible." >&2
    echo "   Le worktree est créé mais inutilisable : git worktree remove $WORKTREE_PATH" >&2
    exit 1
  fi
done

echo
echo "Worktree créé : $WORKTREE_PATH (branche $NAME)"
echo "Ports décalés de +$SHIFT :"
sed -n 's/^\(PORT_[A-Z_0-9]*=[0-9][0-9]*\).*/  \1/p' "$WORKTREE_PATH/.env"
echo "Suppression : git worktree remove $WORKTREE_PATH"
