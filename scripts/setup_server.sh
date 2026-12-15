#!/bin/sh
# Writes the .env* files of a server, with secrets of its own.
#
# It prompts for nothing. Every secret scripts/secret_variables names is
# generated here, but those marked `fourni`, which the operator passes; the
# public token of API Particulier's staging is the one `fourni` it does not
# demand, where the deployment joins that staging. `RAILS_ENV=production` is
# set, and everything else takes the value its template carries — which the
# command line overrides, one variable at a time,
# scripts/ci/prepare_environment.sh letting the environment win. It demands
# `OOTS_FRANCE_URL`, having no default worth taking. And it refuses to install
# a deployment of production — `COMMON_SERVICES_ENVIRONMENT=prod`, or an
# `API_PARTICULIER_URL` other than the staging — unless the address of the
# fake FranceConnect+ is passed empty.
#
# It stops there, before `make setup`: what follows creates the containers, and
# an operator has the host's firewall to put in place first. docs/deploiement.md
# owns that sequence.
#
# Usage: OOTS_FRANCE_URL=https://<domaine> scripts/setup_server.sh
#
# Recognised variables:
#   OOTS_FRANCE_URL  where this deployment answers — required, see below
#   <any variable a template declares>  replaces the value it carries,
#     secrets included: an operator taking over an existing password passes it
#     on this very command line

set -e

cd "$(dirname "$0")/.."

# The one thing a server cannot be given a default for. `http://localhost:3000`
# would leave the three addresses the demonstration procedure declares to
# FranceConnect+ unreachable, and nothing would say so before a user's first
# authentication.
if [ -z "${OOTS_FRANCE_URL:-}" ]; then
  echo "❌ OOTS_FRANCE_URL manquante : ce script ne peut pas deviner où ce serveur répond." >&2
  echo "   OOTS_FRANCE_URL=https://<domaine> scripts/setup_server.sh" >&2
  exit 1
fi

# The guard of scripts/ci/prepare_environment.sh, played here too, and with
# another remedy: that one offers FORCE=1, which on a server would destroy the
# only copy of secrets nothing can recover. The list comes from the templates,
# as it does there, so a template added later is covered without being named.
EXISTING=""
for template in .env*.template; do
  if [ ! -e "$template" ]; then
    echo "❌ Aucun fichier .env*.template à la racine du dépôt : le clone est-il complet ?" >&2
    exit 1
  fi

  file="${template%.template}"
  [ -e "$file" ] && EXISTING="$EXISTING $file"
done

if [ -n "$EXISTING" ]; then
  echo "❌ Refus d'écraser une configuration existante :$EXISTING" >&2
  echo "   Ces fichiers ne sont pas versionnés : leur contenu serait perdu." >&2
  echo "   Les déplacer avant de rejouer ce script." >&2
  exit 1
fi

if ! command -v openssl >/dev/null 2>&1; then
  echo "❌ openssl introuvable : les secrets de ce serveur ne peuvent pas être engendrés." >&2
  echo "   L'installer (paquet openssl), puis rejouer ce script." >&2
  exit 1
fi

# The two formats of scripts/secret_variables that are generated; `fourni` is
# refused in the loop below when missing, the staging's token excepted. `domibus` satisfies what the
# gateway demands of an account created through its REST API — 16 to 32
# characters, with an upper case, a lower case, a digit and a special character
# — and gives 28.
generate() {
  case "$1" in
    hex*) openssl rand -hex "${1#hex}" ;;
    domibus) printf '%sAa1!%s\n' "$(openssl rand -hex 6)" "$(openssl rand -hex 6)" ;;
    *)
      echo "❌ Format « $1 » inconnu dans scripts/secret_variables." >&2
      exit 1
      ;;
  esac
}

# Emptying the username is how a deployment says it does not want the restricted
# database role, `Settings.application_database_role` reading the pair as both or
# neither. A password engendered next to an empty username is therefore not a
# stricter setup but a broken one: the pair is no longer « neither », and
# `required` then refuses the empty username — `web` and `worker` fail to boot.
withoutApplicationRole() {
  [ "$1" = APPLICATION_DATABASE_PASSWORD ] &&
    printenv APPLICATION_DATABASE_USERNAME >/dev/null 2>&1 &&
    [ -z "$(printenv APPLICATION_DATABASE_USERNAME)" ]
}

# The template's token suffices where the deployment joins API Particulier's
# staging — the address passed, or the template's when none is —, as
# `scripts/check_secrets.sh` admits it there and nowhere else.
templateAddress() {
  raw=$(sed -n 's/^API_PARTICULIER_URL=//p' .env.oots.template | head -n 1)
  printf '%s' "${raw%% #*}"
}

# The address passed, compared as `Settings.api_particulier_url` reads it: a
# final slash names the same API.
realApiParticulier() {
  passed=$(printenv API_PARTICULIER_URL 2>/dev/null || templateAddress)
  staging=$(templateAddress)
  [ "${passed%/}" != "${staging%/}" ]
}

stagingPublicToken() {
  [ "$1" = API_PARTICULIER_TOKEN ] && ! realApiParticulier
}

# A deployment of production, as `Settings::Contract` recognises one: the
# directories of `prod`, whatever its case, or an API Particulier other than the
# staging.
isProduction() {
  [ "$(printenv COMMON_SERVICES_ENVIRONMENT 2>/dev/null | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')" = prod ] ||
    realApiParticulier
}

# The address of the fake FranceConnect+, which alone declares it, when a
# deployment of production has not passed it empty — left out, it would take
# the template's value.
passedEmpty() {
  printenv "$1" >/dev/null 2>&1 && [ -z "$(printenv "$1")" ]
}

fakeFranceConnectRemaining() {
  passedEmpty FAKE_FRANCE_CONNECT_ISSUER || printf ' %s' FAKE_FRANCE_CONNECT_ISSUER
}

# Empty and absent are the same answer here, unlike everywhere else in
# scripts/ci/prepare_environment.sh: an operator taking over an existing
# password passes it, and nobody passes an empty secret on purpose. `NAME=` is a
# lookup that failed in an automation — and it would reach the file as such,
# where no comparison to a development value would ever catch it.
GENERATED=""
while read -r name format; do
  case "$name" in
    '' | '#'*) continue ;;
  esac

  # Emptied, and not left to the template, whose password `make check-secrets`
  # refuses on a deployment — rightly.
  if withoutApplicationRole "$name"; then
    export APPLICATION_DATABASE_PASSWORD=""
    continue
  fi

  if [ -z "$(printenv "$name" 2>/dev/null || true)" ] && [ "$format" = fourni ]; then
    stagingPublicToken "$name" && continue

    echo "❌ $name est délivré par un tiers : le passer à ce script." >&2
    echo "   Voir docs/deploiement.md, « Ce qu'on lui passe en plus »." >&2
    exit 1
  fi

  if [ -z "$(printenv "$name" 2>/dev/null || true)" ]; then
    eval "$name=\$(generate \"\$format\")"
    export "$name"
    GENERATED="$GENERATED $name"
  fi
done < scripts/secret_variables

# Refused before anything is written: the fake lets a visitor type a real
# person's identity by hand, and `Settings::Contract` would refuse to start on
# it anyway, once the files are in place.
if isProduction; then
  REMAINING=$(fakeFranceConnectRemaining)
  if [ -n "$REMAINING" ]; then
    echo "❌ Déploiement de production : le faux FranceConnect+ y laisserait saisir à la main l'identité d'une personne réelle." >&2
    echo "   Passer vides à ce script :$REMAINING, et déclarer le vrai FranceConnect+." >&2
    echo "   Voir docs/deploiement.md." >&2
    exit 1
  fi
fi

# `db/seeds.rb` reads this to withhold the fifteen demonstration exchanges.
# Set afterwards, the server already has them in its database — which is why it
# belongs here, before `make setup`, and not to a later edit.
RAILS_ENV=production
export RAILS_ENV OOTS_FRANCE_URL

scripts/ci/prepare_environment.sh

# The files this script just wrote are judged by the same check an operator can
# replay at any time. Failing here would be a defect of this script, not of the
# installation.
scripts/check_secrets.sh

cat <<FIN

✅ Environnement écrit.$(printf '\n   Secrets engendrés :%s' "$GENERATED")

   La pile ne publie ses ports que sur la boucle locale — seuls les 80 et 443
   du frontal sont publics —, sauf ce que PUBLISH_INTERFACE et
   PUBLISH_INTERFACE_FAKE_FRANCE_CONNECT ouvrent dans .env. Le pare-feu
   de l'hébergeur reste dû, avant de monter la pile. Voir docs/deploiement.md.

   make setup    bases, passerelle configurée, schéma, rôle applicatif
   make assets   les feuilles de style, que la production ne compile pas seule

   L'espace d'administration reste fermé tant que .env.oots ne déclare pas le
   ProConnect du serveur — PROCONNECT_ISSUER et ses deux identifiants : voir
   docs/espace_administration.md.
FIN
