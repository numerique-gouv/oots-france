#!/bin/sh
# Confronts each .env* present with the keys its template declares, and names
# the ones missing. These files are not versioned, so a variable added to a
# template never reaches an installation already made, and nothing else says so.
# It names, as a warning, the keys a file carries and its template no longer
# declares: nothing reads them any more, and they are not worth failing on.
#
# It reads and never writes: the value of a variable is local, often secret, and
# nothing can guess it.
#
# Usage: make check-env   (or scripts/check_environment.sh)
#
# Recognised variables:
#   REMEDY=…  replaces the remedy line, for a caller that knows better what is
#              to be completed (scripts/ci/prepare_environment.sh uses it)

set -e

cd "$(dirname "$0")/.."

REMEDY="${REMEDY:-Compléter ces fichiers à la main : leurs valeurs sont locales, et le template les décrit.}"

ERRORS=""
report() {
  ERRORS="${ERRORS:+$ERRORS
}$1"
}

WARNINGS=""
warn() {
  WARNINGS="${WARNINGS:+$WARNINGS
}$1"
}

# The keys a file carries by design though its template does not declare them,
# as `file:VARIABLE`. A server's .env.oots holds RAILS_ENV and SECRET_KEY_BASE,
# which must never be declared empty — .env.oots.template says why. Warned
# about, they would be deleted from production on this script's advice.
OUTSIDE_TEMPLATE=".env.oots:RAILS_ENV .env.oots:SECRET_KEY_BASE"

# The keys a file assigns; comments and blank lines assign none.
keys_of() {
  sed -n 's/^\([A-Z_][A-Z_0-9]*\)=.*/\1/p' "$1"
}

outside_template() {
  case " $OUTSIDE_TEMPLATE " in
    *" $1:$2 "*) return 0 ;;
    *) return 1 ;;
  esac
}

# The files examined, named rather than counted: a check that says how much it
# looked at cannot claim success for a comparison it never made.
EXAMINED=""

# The templates are the contract, so they are also the list: .gitignore keeps
# `.env*` out of the repository and lets `.env*.template` back in, which makes
# them exactly the versioned ones. Repeating the list here instead would give a
# third copy to keep in step with scripts/setup.sh and prepare_environment.sh —
# and a template added later without a fourth edit would go unchecked, silently.
# Globbing `.env*` would be another matter: it would sweep in the files
# themselves alongside their templates, plus the working copies a machine
# accumulates next to them.
for template in .env*.template; do
  # An unexpanded glob: the repository carries no template at all, so there is
  # no contract to check against.
  if [ ! -e "$template" ]; then
    report "❌ Aucun fichier .env*.template à la racine du dépôt : le clone est-il complet ?"
    break
  fi

  file="${template%.template}"

  # A file that is not there is not a fault: scripts/setup.sh generates it.
  [ -e "$file" ] || continue

  # Reading either one can fail — rights a container left behind, most often.
  # Unguarded, the two failures are bad in opposite ways. The `sed` below sits
  # in an assignment, which `set -e` does watch: it aborts the whole run on a
  # raw sed error, before any other file has been reported, where the point is
  # to report them together. The `grep` further down sits in a `||`, which
  # `set -e` ignores: it fails once per variable, and the file is then blamed
  # for every key nothing managed to look for.
  if [ ! -r "$template" ] || [ ! -r "$file" ]; then
    report "❌ $file ou $template illisible : le contrat ne peut pas être vérifié."
    continue
  fi

  DECLARED=$(keys_of "$template")

  # A template that parses to nothing is a format that has drifted, not a
  # contract demanding nothing.
  if [ -z "$DECLARED" ]; then
    report "❌ $template ne déclare aucune variable : son format a-t-il changé ?"
    continue
  fi

  MISSING=""
  for variable in $DECLARED; do
    grep -q "^$variable=" "$file" || MISSING="$MISSING $variable"
  done

  if [ -n "$MISSING" ]; then
    report "❌ Variables déclarées par $template et absentes de $file :$MISSING"
  fi

  EXTRA=""
  for variable in $(keys_of "$file"); do
    outside_template "$file" "$variable" && continue
    grep -q "^$variable=" "$template" || EXTRA="$EXTRA $variable"
  done

  if [ -n "$EXTRA" ]; then
    warn "⚠️  Variables que $file porte et que $template ne déclare pas :$EXTRA"
  fi

  EXAMINED="$EXAMINED $file"
done

if [ -n "$WARNINGS" ]; then
  echo "$WARNINGS" >&2
  echo "   Supprimer ces lignes de leur fichier : plus rien ne les lit." >&2
fi

# All the files are reported at once: exiting on the first offender would mask
# the ones after it, and cost as many round trips as there are files.
if [ -n "$ERRORS" ]; then
  echo "$ERRORS" >&2
  echo "   $REMEDY" >&2
  exit 1
fi

if [ -z "$EXAMINED" ]; then
  echo "Aucun fichier d'environnement installé : rien à vérifier, make setup les écrit."
  exit 0
fi

echo "✓ Tout ce que les templates déclarent est présent dans :$EXAMINED"
