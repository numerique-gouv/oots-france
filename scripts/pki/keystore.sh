# Sourced by generate_keystore.sh and generate_csr.sh: what both need to find
# their way in the keystore holding the keys of our access point. Each CSR has
# its own key, under OOTS_AP_ACC_FR_001 for the first and OOTS_AP_ACC_FR_001-<n>
# for the next ones, so that a renewal leaves the deployed key untouched.

KEYSTORE=oots_acceptance_keystore.jks
FIRST_ALIAS=OOTS_AP_ACC_FR_001

checkPrerequisites() {
  if ! command -v keytool > /dev/null 2>&1; then
    echo "❌ keytool manque : il vient avec un JRE, par exemple apt install default-jre-headless." >&2
    exit 1
  fi
  if git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
    echo "❌ Refus de travailler sur une clé privée dans un dépôt git : se placer là où vit $KEYSTORE, ou l'y créer." >&2
    exit 1
  fi
}

# Asked once and handed to keytool through -storepass:env, which would
# otherwise ask for it at every call.
askPassword() {
  KEYSTORE_PASSWORD=$(readSilently 'Keystore password : ')
  export KEYSTORE_PASSWORD
  if [ -f "$KEYSTORE" ]; then
    keytool -list -keystore "$KEYSTORE" -storepass:env KEYSTORE_PASSWORD > /dev/null 2>&1 \
      || { echo "❌ $KEYSTORE n'ouvre pas avec ce mot de passe." >&2; exit 1; }
  else
    confirmation=$(readSilently 'Keystore password, encore : ')
    [ "$confirmation" = "$KEYSTORE_PASSWORD" ] || { echo "❌ Les deux saisies diffèrent." >&2; exit 1; }
  fi
}

# printf rather than echo: dash's echo interprets the backslashes of a password.
readSilently() {
  trap 'stty echo 2> /dev/null || true' EXIT
  trap 'exit 130' INT
  printf '%s' "$1" >&2
  stty -echo 2> /dev/null || true
  IFS= read -r input || [ -n "$input" ] || { printf '\n❌ Saisie interrompue.\n' >&2; exit 1; }
  printf '\n' >&2
  printf '%s\n' "$input"
}

# The rank of the highest key present, empty if there is none: 1 for
# OOTS_AP_ACC_FR_001, n for OOTS_AP_ACC_FR_001-<n>. JKS stores its aliases in
# lower case, whatever was typed.
lastRank() {
  [ -f "$KEYSTORE" ] || return 0
  prefix=$(printf '%s' "$FIRST_ALIAS" | tr '[:upper:]' '[:lower:]')
  keytool -list -keystore "$KEYSTORE" -storepass:env KEYSTORE_PASSWORD \
    | cut -d, -f1 | tr '[:upper:]' '[:lower:]' \
    | sed -n -e "s/^$prefix\$/1/p" -e "s/^$prefix-\([0-9][0-9]*\)\$/\1/p" \
    | sort -n | tail -n 1
}

aliasName() {
  if [ "$1" -eq 1 ]; then echo "$FIRST_ALIAS"; else echo "$FIRST_ALIAS-$1"; fi
}
