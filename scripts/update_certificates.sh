#!/bin/sh
# Loads into the gateway the PMode and the truststore the Technical Support
# Dashboard published for AP_FR_01, as published: converts the truststore to the
# PKCS#12 and the password the gateway reopens it with, lays both down under
# domibus/, uploads them through scripts/configure_domibus.sh, and restarts the
# gateway. The Technical Support Dashboard publishes new ones whenever any
# access point changes, whatever its Member State: this is the command to
# replay then.
#
# Given our private key — in the keystore keytool created it in, or as a PEM —,
# the certificate the eDelivery PKI returned for it and that certificate's
# chain, it rebuilds the keystore first: the first connection,
# and every renewal of our certificate. Without them it keeps the keystore in
# place, and refuses to run if there is none.
#
# Usage: make update-certifs   (asks what to update, then for each file)
#        DOMIBUS_ADMIN_PASSWORD=… make update-certifs PMODE=<AP_FR_01.xml> TRUSTSTORE=<gateway_truststore.jks> \
#          [KEY=<oots_acceptance_keystore.jks> CERTIFICATE=<OOTS_AP_ACC_FR_001.pem> CHAIN=<OOTS_AP_ACC_FR_001-bundle.pem>]
#   PUBLISHED_TRUSTSTORE_PASSWORD  password of the published truststore (test123)
#   KEY_KEYSTORE_PASSWORD       keystore password of the keystore KEY names, when it is one
#   KEYPAIR_PASSWORD            keypair password of the key inside it, when it differs
#   KEY_ALIAS                       the key's alias, when that keystore holds several

set -e

ORIGINE=$(pwd)
cd "$(dirname "$0")/.."

# Private from the start: our private key, taken out of its keystore, lands
# here, and must neither be readable by others nor outlive the script.
umask 077
TEMPORAIRE=$(mktemp -d)
trap 'rm -rf "$TEMPORAIRE"' EXIT

PMODE="${1:-}"
TRUSTSTORE="${2:-}"
DOMIBUS_ADMIN_PASSWORD="${DOMIBUS_ADMIN_PASSWORD:-}"
PUBLISHED_TRUSTSTORE_PASSWORD="${PUBLISHED_TRUSTSTORE_PASSWORD:-test123}"
KEY="${KEY:-}"
KEY_KEYSTORE_PASSWORD="${KEY_KEYSTORE_PASSWORD:-}"
KEYPAIR_PASSWORD="${KEYPAIR_PASSWORD:-}"
KEY_ALIAS="${KEY_ALIAS:-}"
CERTIFICATE="${CERTIFICATE:-}"
CHAIN="${CHAIN:-}"
PARTIE="AP_FR_01"
NOUVEAU_KEYSTORE=""
INTERACTIF=""

# What `read` returns is taken literally: neither `~` nor a path relative to
# where the operator stood survives the `cd` above unless resolved here.
chemin() {
  case "$1" in
    "") echo "" ;;
    "~/"*) echo "$HOME/${1#\~/}" ;;
    /*) echo "$1" ;;
    *) echo "$ORIGINE/$1" ;;
  esac
}

estPem() {
  head -n 1 "$1" 2> /dev/null | grep -q -- '-----BEGIN'
}

demande() {
  printf '%s%s : ' "$1" "${2:+ [$2]}" >&2
  read -r reponse
  echo "${reponse:-$2}"
}

demandeSecret() {
  printf '%s : ' "$1" >&2
  trap 'stty echo; exit 1' INT
  stty -echo
  read -r reponse
  stty echo
  trap - INT
  echo >&2
  echo "$reponse"
}

if [ -z "$PMODE" ] || [ -z "$TRUSTSTORE" ]; then
  if [ ! -t 0 ]; then
    echo "❌ Aucune question possible : l'entrée n'est pas un clavier (ssh sans -t, cron, redirection). Tout se donne à la commande :" >&2
    echo "   DOMIBUS_ADMIN_PASSWORD=… make update-certifs PMODE=<AP_FR_01.xml> TRUSTSTORE=<gateway_truststore.jks> \\" >&2
    echo "     [KEY=<oots_acceptance_keystore.jks> CERTIFICATE=<OOTS_AP_ACC_FR_001.pem> CHAIN=<OOTS_AP_ACC_FR_001-bundle.pem>]" >&2
    exit 1
  fi

  INTERACTIF=oui
  cat >&2 <<'QUESTION'
Que faut-il mettre à jour ?

  1. Le PMode et le truststore, que le Technical Support Dashboard
     vient de republier. C'est le cas courant : il les régénère dès qu'un point
     d'accès du réseau change, quel que soit l'État membre.

  2. Notre certificat aussi — premier raccordement, ou renouvellement du
     certificat que la PKI eDelivery a délivré. Le keystore est reconstruit avec
     notre clé privée et ce certificat, puis le PMode et le truststore
     sont chargés comme en 1.

QUESTION
  case "$(demande "Choix" 1)" in
    1) ;;
    2) NOUVEAU_KEYSTORE=oui ;;
    *) echo "❌ Répondre 1 ou 2." >&2; exit 1 ;;
  esac

  echo >&2
  echo "Fichiers publiés par le Technical Support Dashboard :" >&2
  PMODE=$(chemin "$(demande "  PMode" AP_FR_01.xml)")
  TRUSTSTORE=$(chemin "$(demande "  Truststore" gateway_truststore.jks)")
  if [ -n "$NOUVEAU_KEYSTORE" ]; then
    echo "Notre clé privée : le keystore où keytool l'a créée avant le CSR (.jks, .p12), ou son fichier PEM :" >&2
    KEY=$(chemin "$(demande "  Clé privée")")
    if ! estPem "$KEY" && [ -z "$KEY_KEYSTORE_PASSWORD" ]; then
      KEY_KEYSTORE_PASSWORD=$(demandeSecret "  Keystore password, le mot de passe de ce keystore")
      KEYPAIR_PASSWORD=$(demandeSecret "  Keypair password, le mot de passe de la clé (Entrée s'il est le même)")
    fi
    echo "Le certificat que la PKI a rendu pour elle :" >&2
    CERTIFICATE=$(chemin "$(demande "  Certificat rendu par la PKI" OOTS_AP_ACC_FR_001.pem)")
    CHAIN=$(chemin "$(demande "  Sa chaîne" OOTS_AP_ACC_FR_001-bundle.pem)")
  fi
  if [ -z "$DOMIBUS_ADMIN_PASSWORD" ]; then
    DOMIBUS_ADMIN_PASSWORD=$(demandeSecret "Mot de passe du compte admin de la console Domibus")
  fi
  echo >&2
else
  PMODE=$(chemin "$PMODE")
  TRUSTSTORE=$(chemin "$TRUSTSTORE")
  KEY=$(chemin "$KEY")
  CERTIFICATE=$(chemin "$CERTIFICATE")
  CHAIN=$(chemin "$CHAIN")
fi

if [ -z "$DOMIBUS_ADMIN_PASSWORD" ]; then
  echo "❌ Le mot de passe du compte admin de la console Domibus est à donner : DOMIBUS_ADMIN_PASSWORD=…" >&2
  exit 1
fi

KEYSTORE_TRUSTSTORE_DIR=domibus/keystores
KEYSTORE="$KEYSTORE_TRUSTSTORE_DIR/gateway_keystore.p12"
TRUSTSTORE_PASSERELLE="$KEYSTORE_TRUSTSTORE_DIR/gateway_truststore.p12"
PMODE_PASSERELLE="domibus/$(basename "$PMODE")"

# The values of a .env* cannot be sourced with `.`: they carry JSON braces and
# `&`. The ones the rest needs are taken out of it.
lisVariable() {
  valeur=$(sed -n "s/^$1=//p" "$2" | head -n 1)
  valeur="${valeur%% #*}"
  if [ -z "$valeur" ]; then
    echo "❌ $1 est absente de $2 : compléter ce fichier." >&2
    exit 1
  fi
  echo "$valeur"
}

if [ -n "$NOUVEAU_KEYSTORE$KEY$CERTIFICATE$CHAIN" ]; then
  if [ -z "$KEY" ] || [ -z "$CERTIFICATE" ] || [ -z "$CHAIN" ]; then
    echo "❌ KEY, CERTIFICATE et CHAIN se donnent ensemble, ou pas du tout." >&2
    exit 1
  fi
  NOUVEAU_KEYSTORE=oui
fi

for fichier in "$PMODE" "$TRUSTSTORE" ${NOUVEAU_KEYSTORE:+"$KEY" "$CERTIFICATE" "$CHAIN"}; do
  if [ ! -f "$fichier" ]; then
    echo "❌ Fichier introuvable : $fichier" >&2
    exit 1
  fi
done

# configure_domibus.sh uploads both stores from the same directory: without our
# own key there, it would upload a keystore that cannot sign.
if [ -z "$NOUVEAU_KEYSTORE" ] && [ ! -f "$KEYSTORE" ]; then
  echo "❌ $KEYSTORE manque : la première fois, c'est le choix 2, qui installe aussi notre certificat —" >&2
  echo "   ou, à la commande : KEY=<oots_acceptance_keystore.jks> CERTIFICATE=<OOTS_AP_ACC_FR_001.pem> CHAIN=<OOTS_AP_ACC_FR_001-bundle.pem>" >&2
  exit 1
fi

KEYSTORE_TRUSTSTORE_PASSWORD=$(lisVariable KEYSTORE_TRUSTSTORE_PASSWORD .env)

# keytool is not always installed on the host machine; failing that, it is run
# from a Docker image carrying a JRE.
lanceKeytool() {
  if command -v keytool > /dev/null 2>&1; then
    (cd "$TEMPORAIRE" && keytool "$@")
  else
    docker run --rm --user "$(id -u):$(id -g)" \
      --volume "$TEMPORAIRE:/stores" --workdir /stores \
      eclipse-temurin:21-jre keytool "$@"
  fi
}

# A keystore may hold several keys, one per CSR it served: the one whose public
# key is the certificate's is marked, and offered by default.
choisisCle() {
  echo "$1" > "$TEMPORAIRE/alias"
  attendue=$(openssl x509 -in "$CERTIFICATE" -noout -pubkey)
  echo "  $KEY contient plusieurs clés privées :" >&2
  numero=0
  defaut=""
  while IFS= read -r alias; do
    numero=$((numero + 1))
    publique=$(lanceKeytool -exportcert -rfc -alias "$alias" -keystore source \
      -storepass "$KEY_KEYSTORE_PASSWORD" 2> /dev/null | openssl x509 -noout -pubkey 2> /dev/null || true)
    if [ -n "$publique" ] && [ "$publique" = "$attendue" ]; then
      echo "    $numero. $alias — celle du certificat de la PKI" >&2
      defaut=$numero
    else
      echo "    $numero. $alias" >&2
    fi
  done < "$TEMPORAIRE/alias"
  choix=$(demande "  Clé à prendre" "$defaut")
  case "$choix" in
    *[!0-9]* | "" | 0) alias="" ;;
    *) alias=$(sed -n "${choix}p" "$TEMPORAIRE/alias") ;;
  esac
  if [ -z "$alias" ]; then
    echo "❌ Répondre par un numéro de la liste." >&2
    exit 1
  fi
  echo "$alias"
}

# keytool creates the key inside a keystore, and the CSR from it: the key is
# taken out of there, under a password of the script's own, as the PEM openssl
# works with.
extraisCle() {
  cp "$KEY" "$TEMPORAIRE/source"
  if ! lanceKeytool -list -keystore source -storepass "$KEY_KEYSTORE_PASSWORD" \
    > "$TEMPORAIRE/liste" 2>&1; then
    echo "❌ $KEY ne s'ouvre pas — keystore password erroné ? keytool a répondu :" >&2
    sed 's/^/   /' "$TEMPORAIRE/liste" >&2
    exit 1
  fi
  if [ -z "$KEY_ALIAS" ]; then
    KEY_ALIAS=$(sed -n 's/^\([^,]*\), .*PrivateKeyEntry.*/\1/p' "$TEMPORAIRE/liste")
    case "$(echo "$KEY_ALIAS" | grep -c .)" in
      1) ;;
      0) echo "❌ $KEY ne contient aucune clé privée." >&2; exit 1 ;;
      *)
        if [ -z "$INTERACTIF" ]; then
          echo "❌ $KEY contient plusieurs clés privées, $(echo $KEY_ALIAS) : désigner la bonne par KEY_ALIAS=…" >&2
          exit 1
        fi
        KEY_ALIAS=$(choisisCle "$KEY_ALIAS")
        ;;
    esac
  fi
  if ! lanceKeytool -importkeystore -noprompt \
    -srckeystore source -srcstorepass "$KEY_KEYSTORE_PASSWORD" \
    -srcalias "$KEY_ALIAS" -srckeypass "${KEYPAIR_PASSWORD:-$KEY_KEYSTORE_PASSWORD}" \
    -destkeystore cle.p12 -deststoretype PKCS12 \
    -deststorepass extraction -destkeypass extraction > "$TEMPORAIRE/extraction" 2>&1; then
    echo "❌ La clé « $KEY_ALIAS » ne s'ouvre pas — keypair password erroné ? keytool a répondu :" >&2
    sed 's/^/   /' "$TEMPORAIRE/extraction" >&2
    exit 1
  fi
  if ! openssl pkcs12 -in "$TEMPORAIRE/cle.p12" -passin pass:extraction -nocerts -nodes \
    -out "$TEMPORAIRE/cle.pem" 2> "$TEMPORAIRE/conversion"; then
    echo "❌ La clé « $KEY_ALIAS » ne se convertit pas en PEM ; openssl a répondu :" >&2
    sed 's/^/   /' "$TEMPORAIRE/conversion" >&2
    exit 1
  fi
  echo "  clé « $KEY_ALIAS » lue dans $KEY"
  KEY="$TEMPORAIRE/cle.pem"
}

# Built aside and checked before anything under domibus/ is touched: a key that
# is not the certificate's would sign what no correspondent can verify, with no
# symptom but messages never acknowledged. The alias is the party's name, the
# one docker-compose.yml gives domibus.security.key.private.alias.
if [ -n "$NOUVEAU_KEYSTORE" ]; then
  echo "→ Keystore : $KEY et $CERTIFICATE, sous l'alias $PARTIE"
  if ! estPem "$KEY"; then
    if [ -z "$KEY_KEYSTORE_PASSWORD" ]; then
      echo "❌ $KEY est un keystore : donner son keystore password par KEY_KEYSTORE_PASSWORD=…" >&2
      exit 1
    fi
    extraisCle
  fi
  if [ "$(openssl x509 -in "$CERTIFICATE" -noout -pubkey)" != "$(openssl pkey -in "$KEY" -pubout)" ]; then
    echo "❌ La clé donnée n'est pas celle de $CERTIFICATE : chercher celle qui a signé le CSR." >&2
    exit 1
  fi
  openssl pkcs12 -export -name "$PARTIE" -inkey "$KEY" \
    -in "$CERTIFICATE" -certfile "$CHAIN" \
    -out "$TEMPORAIRE/gateway_keystore.p12" -passout "pass:$KEYSTORE_TRUSTSTORE_PASSWORD"
  openssl x509 -in "$CERTIFICATE" -noout -subject -enddate | sed 's/^/  /'
fi

# The aliases are kept as the Commission wrote them: the gateway looks a peer's
# certificate up under its party name, see docs/domibus_context.md. Only the
# format and the password change, those the gateway reopens its stores with at
# every start.
echo "→ Conversion du truststore $TRUSTSTORE"
cp "$TRUSTSTORE" "$TEMPORAIRE/publie.jks"
lanceKeytool -importkeystore -noprompt \
  -srckeystore publie.jks -srcstoretype JKS -srcstorepass "$PUBLISHED_TRUSTSTORE_PASSWORD" \
  -destkeystore gateway_truststore.p12 -deststoretype PKCS12 \
  -deststorepass "$KEYSTORE_TRUSTSTORE_PASSWORD" > /dev/null
lanceKeytool -list -keystore gateway_truststore.p12 -storepass "$KEYSTORE_TRUSTSTORE_PASSWORD" \
  | grep -c ', trustedCertEntry' | sed 's/^/  certificats : /'

# What is replaced is kept alongside, so that a publication that breaks the
# gateway can be undone by putting the previous files back and replaying
# configure_domibus.sh with the stores directory and the PMode named
# (docs/deploiement.md): without them, it keeps what the gateway holds.
echo "→ Dépôt sous domibus/"
for fichier in "$TRUSTSTORE_PASSERELLE" "$PMODE_PASSERELLE" ${NOUVEAU_KEYSTORE:+"$KEYSTORE"}; do
  if [ -f "$fichier" ]; then
    cp "$fichier" "$fichier.precedent"
  fi
done
cp "$TEMPORAIRE/gateway_truststore.p12" "$TRUSTSTORE_PASSERELLE"
if [ -n "$NOUVEAU_KEYSTORE" ]; then
  cp "$TEMPORAIRE/gateway_keystore.p12" "$KEYSTORE"
fi
cp "$PMODE" "$PMODE_PASSERELLE"

DOMIBUS_ADMIN_PASSWORD="$DOMIBUS_ADMIN_PASSWORD" \
  KEYSTORE_TRUSTSTORE_DIR="$KEYSTORE_TRUSTSTORE_DIR" PMODE_FILE="$PMODE_PASSERELLE" \
  scripts/configure_domibus.sh

# The notification rules configure_domibus.sh writes take effect only on a
# restart, and the stores are reread from the disk then.
echo "→ Redémarrage de la passerelle"
docker compose restart domibus
scripts/ci/wait_for_domibus.sh

echo "✅ PMode et truststore du Technical Support Dashboard chargés${NOUVEAU_KEYSTORE:+, keystore reconstruit} ; les précédents sont en *.precedent sous domibus/."
