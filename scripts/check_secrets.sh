#!/bin/sh
# Confronts the secrets an installation carries with the development values the
# templates publish, and refuses the ones that never changed. Those values are
# versioned in this repository: a deployment that kept them is open to whoever
# reads it, and nothing else says so — the stack answers exactly as it would
# with real ones.
#
# It reads and never writes, like scripts/check_environment.sh, and names every
# offender at once rather than the first. **It refuses whatever it could not
# check**, rather than staying silent: a control that passes wrongly is the one
# way this script can be worse than not existing.
#
# Usage: make check-secrets   (or scripts/check_secrets.sh)
#
# Where it does not belong: `make setup` and the `make check-env` it chains
# write and read a development machine's own values, which are the templates' —
# this check would fail there every time. A server replays it after any change
# to a .env*, and docs/deploiement.md says where.

set -e

cd "$(dirname "$0")/.."

# The one name no template declares, and must not: declared empty, `RAILS_ENV=`
# would make the test suites run in `development` — see .env.oots.template. Its
# own check is at the end. Any other name a template fails to declare is a
# mistake, and refused as one.
WITHOUT_TEMPLATE="SECRET_KEY_BASE"

ERRORS=""
report() {
  ERRORS="${ERRORS:+$ERRORS
}$1"
}

# A value as docker compose reads it — the end-of-line comment starts at the
# first space followed by `#`, and everything before it is the value; the
# generated files carry none, but a file edited by hand may — and then trimmed,
# so that « empty » here means what it means to the application. `Settings`
# judges a value by `value.strip.empty?`, so a `NAME= ` left by a hand edit is
# absent to it and would be present to a `[ -z … ]` on the raw value: this
# script would bless a pair Rails then refuses to start on.
value() {
  raw=$(sed -n "s/^$1=//p" "$2" | head -n 1)
  raw="${raw%% #*}"
  raw="${raw#"${raw%%[![:space:]]*}"}"
  printf '%s' "${raw%"${raw##*[![:space:]]}"}"
}

declared() {
  grep -q "^$1=" "$2"
}

# Whether a space-separated list holds a word — the lists below are built one
# name at a time and read three times.
contains() {
  case " $2 " in
    *" $1 "*) return 0 ;;
    *) return 1 ;;
  esac
}

# What is installed, and what is not. A machine where nothing is installed has
# nothing to answer for; one where a file is missing and others are there is a
# broken installation, and its missing file carries secrets nobody has looked
# at — which is exactly what this script must not pass over in silence.
INSTALLED=""
ABSENT=""
for template in .env*.template; do
  if [ ! -e "$template" ]; then
    echo "❌ Aucun fichier .env*.template à la racine du dépôt : le clone est-il complet ?" >&2
    exit 1
  fi

  file="${template%.template}"
  if [ ! -e "$file" ]; then
    ABSENT="$ABSENT $file"
  elif [ ! -r "$file" ] || [ ! -r "$template" ]; then
    report "❌ $file ou $template illisible : ses secrets n'ont pas pu être vérifiés."
  else
    INSTALLED="$INSTALLED $file"
  fi
done

if [ -z "$INSTALLED" ] && [ -z "$ERRORS" ]; then
  echo "Aucun fichier d'environnement installé : rien à vérifier."
  exit 0
fi

[ -z "$ABSENT" ] ||
  report "❌ Installation incomplète, les secrets de ces fichiers n'ont été comparés à rien :$ABSENT"

# The first column of scripts/secret_variables; the second says how to generate
# one, which only scripts/setup_server.sh needs. Read as scripts/setup_server.sh
# reads it, word by word: a pattern of its own would let a line through there
# and drop it here — a secret engendered on the server and compared to nothing,
# for ever, in silence. Which is the one outcome this script exists to prevent,
# so a line it cannot read stops it.
NAMES=""
while read -r name rest; do
  case "$name" in
    '' | '#'*) continue ;;
    *[!A-Z_0-9]*)
      echo "❌ scripts/secret_variables : « $name $rest » ne nomme pas une variable." >&2
      echo "   Un nom s'écrit en majuscules, chiffres et tirets bas, sans rien devant." >&2
      exit 1
      ;;
  esac

  NAMES="$NAMES $name"
done < scripts/secret_variables

if [ -z "$NAMES" ]; then
  echo "❌ scripts/secret_variables ne nomme aucune variable : son format a-t-il changé ?" >&2
  exit 1
fi

# The template that declares a variable is both where its development value is
# written and which file to look for it in — `.env.oots.template` names
# `.env.oots`.
templateOf() {
  for template in .env*.template; do
    ! declared "$1" "$template" || { printf '%s' "$template"; return 0; }
  done
}

# The one development value a deployment may keep: the public token of API
# Particulier's staging, where the deployment joins that staging — the only
# environment that generates the attestation, until
# https://github.com/datagouv/apistration/pull/671 opens it in production. It
# opens fictitious identities alone. The staging is whatever address the
# template carries, read there rather than copied here, so that the exception
# follows the template; next to any other address, the token is refused.
stagingPublicToken() {
  [ "$1" = API_PARTICULIER_TOKEN ] && ! realApiParticulier "$2" "$3"
}

# An address read as `Settings.api_particulier_url` reads it: a final slash
# names the same API.
realApiParticulier() {
  installed_value=$(value API_PARTICULIER_URL "$1")
  staging=$(value API_PARTICULIER_URL "$2")
  [ "${installed_value%/}" != "${staging%/}" ]
}

# Its address alone declares it: its credentials are constants of the code.
fakeFranceConnectDeclared() {
  [ -n "$(value FAKE_FRANCE_CONNECT_ISSUER "$1")" ]
}

# The secret the fake knows the demonstration procedure by, read where the
# application holds it, on the one line that assigns it.
fakeFranceConnectSecret() {
  sed -n "s/^ *FAKE_CLIENT_SECRET = '\([^']*\)'.*/\1/p" app/models/france_connect_instance.rb
}

# Case ignored, as `Settings::Contract` ignores it: a DNS name does, so `PROD`
# resolves the directories of production as surely as `prod`.
productionDirectories() {
  [ "$(value COMMON_SERVICES_ENVIRONMENT "$1" | tr '[:upper:]' '[:lower:]')" = prod ]
}

for name in $NAMES; do
  template=$(templateOf "$name")

  if [ -z "$template" ]; then
    contains "$name" "$WITHOUT_TEMPLATE" && continue

    report "❌ $name : aucun template ne le déclare, il n'a donc été comparé à rien."
    continue
  fi

  file="${template%.template}"
  # Already reported above, as a missing file or an unreadable one.
  contains "$file" "$INSTALLED" || continue

  installed_value=$(value "$name" "$file")

  if [ "$installed_value" = "$(value "$name" "$template")" ]; then
    stagingPublicToken "$name" "$file" "$template" && continue

    report "❌ $file : $name porte encore la valeur de développement de $template."
    continue
  fi

  # Empty is worse than a development value, and no comparison catches it: a
  # secret whose lookup failed in an automation reaches the file as `NAME=`, and
  # an empty string is never equal to the template's. The exception is the
  # restricted database role, which `Settings.application_database_role` reads
  # as both or neither — left empty, `web` and `worker` connect as the owner.
  # Emptied on one side only, it is neither, and the check below says so.
  if [ -z "$installed_value" ]; then
    if [ "$name" = "APPLICATION_DATABASE_PASSWORD" ] &&
       [ -z "$(value APPLICATION_DATABASE_USERNAME "$file")" ]; then
      continue
    fi

    report "❌ $file : $name est vide."
  fi
done

# The credentials of the fake FranceConnect+ are constants of the repository,
# and legitimately kept: they are the fake's, and a deployment declares the fake
# and the real one side by side. What must never be kept is one of them in front
# of the real FranceConnect+, which delivers a secret of its own.
if contains .env.oots "$INSTALLED"; then
  # The other half of « both or neither ». A username emptied by hand, next to
  # the password a run engendered, is the pair broken the way no comparison
  # above sees: the password is neither the template's nor empty. `Settings`
  # refuses it at boot — the `docker compose up -d web worker` that ends
  # « Mettre à jour » — where this script is what docs/deploiement.md sends an
  # operator to as that sequence begins.
  if [ -z "$(value APPLICATION_DATABASE_USERNAME .env.oots)" ] &&
     [ -n "$(value APPLICATION_DATABASE_PASSWORD .env.oots)" ]; then
    report "❌ .env.oots : APPLICATION_DATABASE_PASSWORD est posé sans APPLICATION_DATABASE_USERNAME."
  fi

  # The real FranceConnect+ declared with the secret the code publishes for the
  # fake: that value is versioned in this repository, and whoever reads it
  # can present themselves to the real portal as this deployment. The issuer is
  # what says the real one is declared at all — an empty one declares nothing,
  # and its credentials are then read by nobody.
  if [ -n "$(value REAL_FRANCE_CONNECT_ISSUER .env.oots)" ] &&
     [ "$(value REAL_FRANCE_CONNECT_CLIENT_SECRET .env.oots)" = "$(fakeFranceConnectSecret)" ]; then
    report "❌ .env.oots : REAL_FRANCE_CONNECT_CLIENT_SECRET porte le secret que app/models/france_connect_instance.rb publie pour le faux FranceConnect+."
  fi

  # The fake FranceConnect+ on a deployment of production, which
  # `Settings::Contract` refuses at boot for the same reason: it lets a visitor
  # type a real person's identity by hand, where the directories and API
  # Particulier answer about real people. Production is the directories of
  # `prod`, or an API Particulier other than the staging the template carries.
  if fakeFranceConnectDeclared .env.oots; then
    PRODUCTION=""
    if productionDirectories .env.oots; then
      PRODUCTION="COMMON_SERVICES_ENVIRONMENT=prod"
    fi
    if realApiParticulier .env.oots .env.oots.template; then
      PRODUCTION="${PRODUCTION:+$PRODUCTION, }API_PARTICULIER_URL hors du staging"
    fi
    if [ -n "$PRODUCTION" ]; then
      report "❌ .env.oots : le faux FranceConnect+ est déclaré sur un déploiement de production ($PRODUCTION) : vider FAKE_FRANCE_CONNECT_ISSUER."
    fi
  fi

  # No template declares either, for the reason WITHOUT_TEMPLATE gives. So this is
  # the only place the pair is checked, and Rails would otherwise refuse to
  # start on `Missing secret_key_base`.
  if [ "$(value RAILS_ENV .env.oots)" = "production" ] && [ -z "$(value SECRET_KEY_BASE .env.oots)" ]; then
    report "❌ .env.oots : RAILS_ENV=production sans SECRET_KEY_BASE."
  fi
fi

if [ -n "$ERRORS" ]; then
  echo "$ERRORS" >&2
  echo "   Une valeur de développement est publiée dans ce dépôt ; une valeur vide ne" >&2
  echo "   protège rien. Les remplacer, puis refaire les volumes, le keystore et le truststore qui en" >&2
  echo "   dépendent — voir docs/deploiement.md." >&2
  exit 1
fi

echo "✓ Aucun secret de développement, ni vide, dans :$INSTALLED"
