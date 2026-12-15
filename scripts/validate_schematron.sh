#!/usr/bin/env bash
# Validates the messages this repository produces against the official
# Schematron rules of the TDD. Kept out of the unit suite: validation downloads
# artefacts and requires Java (through Docker where Java is not installed).
#
# Usage: scripts/validate_schematron.sh [tdd_version]
#
# The tag names the line: `1.2.5` judges the messages the code writes as
# `oots-edm:v1.2`, `2.0.1` those it writes as `oots-edm:v2.0`. Each version
# keeps its own artefacts and its own messages under `.schematron/<tag>/`.
#
# Exit: 0 if the messages conform, 2 if a rule is violated, 1 for any other
# failure (download, compilation).
set -Eeuo pipefail

# `set -e` would propagate the failing tool's exit code as it is, and Saxon
# returns 2 on a file it cannot find — the code this script reserves for "rule
# violated". CI would read a non-conformance there and refuse to replay.
trap 'exit 1' ERR

TDD_VERSION="${1:-2.0.1}"

# The EDM version the tag judges, derived from the tag's own major.minor: a
# later patch on either line renders the same messages.
case "$TDD_VERSION" in
  1.2.*) SPECIFICATION_EDM='oots-edm:v1.2' ;;
  2.0.*) SPECIFICATION_EDM='oots-edm:v2.0' ;;
  *)
    echo "Version des TDD inconnue : $TDD_VERSION" >&2
    exit 1
    ;;
esac
GITLAB_PROJECT=138  # oots/tdd/tdd_chapters sur code.europa.eu
SCHXSLT_VERSION=1.10.1
SAXON_VERSION=10.9

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tools="$root/.schematron/$TDD_VERSION"
messages="$tools/messages"
mkdir -p "$tools" "$messages"

downloadTddArtefact() {
  local path="$1" destination="$2"
  local encode
  encode=$(python3 -c "import urllib.parse,sys; print(urllib.parse.quote(sys.argv[1], safe=''))" "$path")
  curl -sSf -o "$destination" \
    "https://code.europa.eu/api/v4/projects/$GITLAB_PROJECT/repository/files/$encode/raw?ref=$TDD_VERSION"
}

# Each artefact is produced under a provisional name, then moved into its final
# place once complete: an interruption never leaves behind a truncated file or a
# half-filled directory that its mere presence would later pass off as valid.
# Failing which, a network cut mid-download would freeze into the continuous
# integration cache, and the failure would clear only by invalidating the key by
# hand.
find "$tools" -name '*.partiel' -exec rm -rf {} + 2> /dev/null || true

# ----------------------------------------------------------------- tooling
if [ ! -f "$tools/saxon.jar" ]; then
  echo "→ Téléchargement de Saxon-HE $SAXON_VERSION"
  curl -sSf -o "$tools/saxon.jar.partiel" \
    "https://repo1.maven.org/maven2/net/sf/saxon/Saxon-HE/$SAXON_VERSION/Saxon-HE-$SAXON_VERSION.jar"
  mv "$tools/saxon.jar.partiel" "$tools/saxon.jar"
fi

if [ ! -d "$tools/schxslt" ]; then
  echo "→ Téléchargement de SchXslt $SCHXSLT_VERSION"
  curl -sSf -o "$tools/schxslt.jar.partiel" \
    "https://repo1.maven.org/maven2/name/dmaus/schxslt/schxslt/$SCHXSLT_VERSION/schxslt-$SCHXSLT_VERSION.jar"
  unzip -qo "$tools/schxslt.jar.partiel" -d "$tools/schxslt.partiel"
  rm -f "$tools/schxslt.jar.partiel"
  mv "$tools/schxslt.partiel" "$tools/schxslt"
fi

# `java` is not installed everywhere; Docker takes over where it is not.
if command -v java > /dev/null 2>&1; then
  saxon() { java -jar "$tools/saxon.jar" "$@"; }
else
  saxon() {
    docker run --rm -v "$tools":/tools -w /tools eclipse-temurin:21-jre \
      java -jar /tools/saxon.jar "${@//$tools\//\/tools\/}"
  }
fi

# ------------------------------------------------------- Schematron rules
SCHEMATRONS=(EDM-REQ-C EDM-REQ-S EDM-RESP-C EDM-RESP-S EDM-ERR-C EDM-ERR-S EDM-ebMS)

# Three of the five rule sets chapter 3.6.3 §3.7.1 plays on a combined LCM
# submission, which France writes in `oots-cs:v2.0` and the 2.0 line alone
# judges. `MS-CLASS` and `MS-CLASS-SUB` judge classification schemes, which
# France submits none of.
if [ "$SPECIFICATION_EDM" = 'oots-edm:v2.0' ]; then
  SCHEMATRONS+=(LCM-SUB-S EB-SUB-C DSD-SUB_RF-C)
fi

mkdir -p "$tools/sch"

# Each rule is guarded by its own file, and not by the presence of the
# directory: continuous integration caches `.schematron` under a key that depends
# only on the TDD version, so a rule added here would never be fetched onto an
# already warm cache. The `.partiel` + `mv` pair keeps atomicity per artefact.
for rule in "${SCHEMATRONS[@]}"; do
  if [ ! -f "$tools/sch/$rule.sch" ]; then
    echo "→ Téléchargement de la règle $rule des TDD $TDD_VERSION"
    downloadTddArtefact "OOTS-EDM/sch/$rule.sch" "$tools/sch/$rule.sch.partiel"
    mv "$tools/sch/$rule.sch.partiel" "$tools/sch/$rule.sch"
  fi
done

# The code lists the rules include are fetched as a block: their directory
# appears only once they have all been downloaded.
if [ ! -d "$tools/sch/codelist-include" ]; then
  echo "→ Téléchargement des listes de codes des TDD $TDD_VERSION"
  mkdir -p "$tools/sch/codelist-include.partiel"
  python3 - "$GITLAB_PROJECT" "$TDD_VERSION" "$tools/sch/codelist-include.partiel" <<'PY'
import json, os, sys, urllib.parse, urllib.request
project, version, destination = sys.argv[1:4]
tree = f'https://code.europa.eu/api/v4/projects/{project}/repository/tree?ref={version}&path=OOTS-EDM/sch/codelist-include&per_page=100'
for entry in json.load(urllib.request.urlopen(tree)):
    path = urllib.parse.quote('OOTS-EDM/sch/codelist-include/' + entry['name'], safe='')
    source = f'https://code.europa.eu/api/v4/projects/{project}/repository/files/{path}/raw?ref={version}'
    urllib.request.urlretrieve(source, os.path.join(destination, entry['name']))
PY
  mv "$tools/sch/codelist-include.partiel" "$tools/sch/codelist-include"
fi

# The cross-validation rules judge two messages of one exchange together. Only
# the ten that bear on messages this script renders: the seven others confront
# a message with a directory answer, which nothing here produces. None includes
# a code list.
CROSS_RULES=(
  EDM-REQ_EDM-RESP EDM-REQ_EDM-ERR EDM-ERR_EDM-REQ2 EDM-REQ1_EDM-REQ2
  ebMS_EDM-REQ ebMS_EDM-RESP ebMS_EDM-ERR
  ebMS-REQ_ebMS-RESP ebMS-ERR_ebMS-REQ2 ebMS-REQ1_ebMS-REQ2
)

mkdir -p "$tools/crossvalidation"

# Guarded file by file, for the reason the rules above are.
for rule in "${CROSS_RULES[@]}"; do
  if [ ! -f "$tools/crossvalidation/$rule.sch" ]; then
    echo "→ Téléchargement de la règle croisée $rule des TDD $TDD_VERSION"
    downloadTddArtefact "OOTS-EDM/crossvalidation/sch/$rule.sch" "$tools/crossvalidation/$rule.sch.partiel"
    mv "$tools/crossvalidation/$rule.sch.partiel" "$tools/crossvalidation/$rule.sch"
  fi
done

compile() {
  local directory="$1" rule="$2"
  if [ ! -f "$tools/$directory/$rule.xsl" ]; then
    echo "→ Compilation de $rule"
    saxon -s:"$tools/$directory/$rule.sch" \
      -xsl:"$tools/schxslt/xslt/2.0/pipeline-for-svrl.xsl" \
      -o:"$tools/$directory/$rule.xsl.partiel"
    mv "$tools/$directory/$rule.xsl.partiel" "$tools/$directory/$rule.xsl"
  fi
}

for rule in "${SCHEMATRONS[@]}"; do compile sch "$rule"; done
for rule in "${CROSS_RULES[@]}"; do compile crossvalidation "$rule"; done

# ----------------------------------------------------- messages to validate
echo "→ Production des messages $SPECIFICATION_EDM par le code du dépôt"
(cd "$root" && bundle exec rake "oots:messages[$messages,$SPECIFICATION_EDM]")

# ------------------------------------------------------------- validation
failed=0
validate() {
  local message="$1" rule="$2"
  shift 2
  saxon -s:"$messages/$message.xml" -xsl:"$tools/sch/$rule.xsl" -o:"$messages/$message.$rule.svrl" \
    > /dev/null

  if ! python3 "$root/scripts/summarize_schematron.py" \
    "$messages/$message.$rule.svrl" "$message" "$rule" ${VERBOSE:+--verbose} "$@"; then
    failed=1
  fi
}

# Le seul spécimen qu'on attend refusé, et le seul contrôle qui dise qu'une
# règle mord : les autres, tous conformes, ne prouvent qu'une chose — que le
# dépôt les respecte. Le verdict est inversé, et il exige que ce soient les
# règles nommées qui refusent, et aucune autre.
refuse() {
  local message="$1" rule="$2" rules="$3"
  validate "$message" "$rule" "--refuse=$rules"
}

# Une paire de messages, confrontée à une règle croisée : chaque message est
# donné par le nom que la règle attend et le spécimen qui le porte —
# `edm-req=correspondant.requete`. Le document assemblé et son rapport sont
# gardés sous `paires/`, pour qu'on relise ce que la règle a lu.
crossValidate() {
  local rule="$1"
  shift
  local assembled=() label="" name=""
  for argument in "$@"; do
    assembled+=("${argument%%=*}=$messages/${argument#*=}.xml")
    label+="${label:+ + }${argument#*=}"
    name+="${name:+__}${argument#*=}"
  done

  local pair="$messages/paires/$name.$rule"
  mkdir -p "$messages/paires"
  python3 -I "$root/scripts/pair_messages.py" "$pair.xml" "${assembled[@]}"
  saxon -s:"$pair.xml" -xsl:"$tools/crossvalidation/$rule.xsl" -o:"$pair.svrl" > /dev/null

  if ! python3 "$root/scripts/summarize_schematron.py" \
    "$pair.svrl" "$label" "$rule" ${VERBOSE:+--verbose}; then
    failed=1
  fi
}

# Un corps contre son propre en-tête ebMS, par le jeu croisé de sa nature.
againstOwnHeader() {
  local kind="$1"
  shift
  local body header
  case "$kind" in
    REQ) body=edm-req header=evidence_request_header ;;
    RESP) body=edm-resp header=evidence_response_header ;;
    ERR) body=edm-err header=evidence_error_response_header ;;
  esac

  for message in "$@"; do
    crossValidate "ebMS_EDM-$kind" "$header=$message.entete" "$body=$message"
  done
}

validate requete EDM-REQ-C
validate requete EDM-REQ-S
# La même requête, portant une personne morale : R-EDM-REQ-S016 n'admet qu'un
# sujet, donc rien d'autre ne confronte les règles du slot `LegalPerson`.
validate requetePersonneMorale EDM-REQ-C
validate requetePersonneMorale EDM-REQ-S
# La même requête, portant le slot `EvidenceProviderClassification` que la
# France écrit quand le Data Service Directory a posé une question à l'usager :
# une classification `codelist`, puis les trois types que le 3.1.4 publie.
validate requeteClassification EDM-REQ-C
validate requeteClassification EDM-REQ-S
validate requeteTroisClassifications EDM-REQ-C
validate requeteTroisClassifications EDM-REQ-S
# La même requête, demandant la distribution structurée qu'un portail nomme par
# `format`, publiée sans modèle de données : un seul `sdg:DistributedAs`, sans
# `sdg:ConformsTo`.
validate requeteFormatStructure EDM-REQ-C
validate requeteFormatStructure EDM-REQ-S
validate reponse EDM-RESP-C
validate reponse EDM-RESP-S
# La même réponse, à propos d'une personne morale : `sdg:IsAbout` étant un
# `xs:choice`, rien d'autre ne confronte la forme réduite que R-EDM-RESP-S042
# impose à la branche morale.
validate reponsePersonneMorale EDM-RESP-C
validate reponsePersonneMorale EDM-RESP-S
# Le statut étudiant, servi en JSON : `sdg:Language` dans la distribution,
# `R-EDM-RESP-C026` la tenant à la liste `LanguageCode`, et le ministère pour
# émetteur, sous ses deux noms.
validate reponseStatutEtudiant EDM-RESP-C
validate reponseStatutEtudiant EDM-RESP-S
# Le même, servi en attestation PDF : `application/pdf`, la langue, et aucun
# `ConformsTo` — que `R-EDM-RESP-C050` interdit sans le juger ici en 2.0, son
# contexte étant l'objet de premier niveau.
validate reponseStatutEtudiantPdf EDM-RESP-C
validate reponseStatutEtudiantPdf EDM-RESP-S
validate reponseDifferee EDM-RESP-C
validate reponseDifferee EDM-RESP-S
validate erreur EDM-ERR-C
validate erreur EDM-ERR-S
validate erreurRequeteInvalide EDM-ERR-C
validate erreurRequeteInvalide EDM-ERR-S
validate erreurCapaciteNonSupportee EDM-ERR-C
validate erreurCapaciteNonSupportee EDM-ERR-S
validate erreurExpiration EDM-ERR-C
validate erreurExpiration EDM-ERR-S
# La seule forme sans `requestId`, que `R-EDM-ERR-C025` n'autorise que sous
# `rs:InvalidRequestExceptionType` : rien d'autre ne confronte cette règle.
validate erreurSansIdentifiantDeRequete EDM-ERR-C
validate erreurSansIdentifiantDeRequete EDM-ERR-S
# Les deux messages du chapitre 4.9 que la France émet en fournisseur :
# l'exception qui envoie l'usager vers son espace de prévisualisation, avec
# `PreviewDescription` et, en 1.2, `PreviewMethod` ; et la réponse de succès à
# liste vide, de l'usager qui n'a rien accepté comme de celui à qui aucun
# document ne correspond, au premier échange ou au second — un seul message,
# que le même constructeur rend sans justificatif.
validate erreurPrevisualisationRequise EDM-ERR-C
validate erreurPrevisualisationRequise EDM-ERR-S
validate reponseVide EDM-RESP-C
validate reponseVide EDM-RESP-S
# Et celui qu'elle émet en requêteur : la seconde requête, qui porte
# `PreviewLocation` et, en 2.0, `ReturnLocation` — que `R-EDM-REQ-S062` apparie,
# et dont `C005` et `C120` exigent le `https://`.
validate requeteSeconde EDM-REQ-C
validate requeteSeconde EDM-REQ-S

# The ebMS headers fall under a rule of their own, whose contexts are anchored
# on `//eb:Messaging`: the document `EbmsHeaderBuilder` produces is enough for
# it, without the SOAP envelope that surrounds it on the wire.
validate requete.entete EDM-ebMS
validate requetePersonneMorale.entete EDM-ebMS
validate reponse.entete EDM-ebMS
validate reponsePersonneMorale.entete EDM-ebMS
validate reponseStatutEtudiant.entete EDM-ebMS
validate reponseStatutEtudiantPdf.entete EDM-ebMS
validate reponseDifferee.entete EDM-ebMS
validate erreur.entete EDM-ebMS
validate erreurRequeteInvalide.entete EDM-ebMS
validate erreurCapaciteNonSupportee.entete EDM-ebMS
validate erreurExpiration.entete EDM-ebMS
validate erreurSansIdentifiantDeRequete.entete EDM-ebMS
validate erreurPrevisualisationRequise.entete EDM-ebMS
validate reponseVide.entete EDM-ebMS
validate requeteSeconde.entete EDM-ebMS

# ------------------------------------------------------ validation croisée
# Les messages d'un correspondant, figés sous `spec/fixtures/correspondent/` :
# jugés d'abord seuls et contre leur en-tête, pour qu'une paire ne fasse jamais
# imputer à la France ce qu'eux enfreignent.
validate correspondant.requete EDM-REQ-C
validate correspondant.requete EDM-REQ-S
validate correspondant.requete.entete EDM-ebMS
againstOwnHeader REQ correspondant.requete
validate correspondant.erreurPrevisualisationRequise EDM-ERR-C
validate correspondant.erreurPrevisualisationRequise EDM-ERR-S
validate correspondant.erreurPrevisualisationRequise.entete EDM-ebMS
againstOwnHeader ERR correspondant.erreurPrevisualisationRequise

# Chaque corps que la France émet, contre son propre en-tête.
againstOwnHeader REQ requete requetePersonneMorale requeteClassification requeteTroisClassifications \
  requeteFormatStructure requeteSeconde requetePremiere
againstOwnHeader RESP reponse reponsePersonneMorale reponseStatutEtudiant reponseStatutEtudiantPdf reponseDifferee \
  reponseVide recue.reponse recue.reponseVide recue.reponseDifferee
againstOwnHeader ERR erreur erreurRequeteInvalide erreurCapaciteNonSupportee erreurExpiration \
  erreurSansIdentifiantDeRequete erreurPrevisualisationRequise recue.erreur recue.erreurRequeteInvalide \
  recue.erreurCapaciteNonSupportee recue.erreurExpiration recue.erreurPrevisualisationRequise

# Ce que la France répond à la requête d'un correspondant, rendu par le code de
# la production d'après cette requête : chaque sorte de réponse de justificatif,
# corps contre corps et en-tête contre en-tête…
for response in recue.reponse recue.reponseVide recue.reponseDifferee; do
  crossValidate EDM-REQ_EDM-RESP edm-req=correspondant.requete edm-resp="$response"
  crossValidate ebMS-REQ_ebMS-RESP evidence_request_header=correspondant.requete.entete \
    evidence_response_header="$response.entete"
done
# … et chaque sorte de réponse d'erreur qui porte un `requestId`, corps contre
# corps : aucun jeu de règles ne confronte l'en-tête d'une erreur à celui de la
# requête refusée.
for error in recue.erreur recue.erreurRequeteInvalide recue.erreurCapaciteNonSupportee recue.erreurExpiration \
  recue.erreurPrevisualisationRequise; do
  crossValidate EDM-REQ_EDM-ERR edm-req=correspondant.requete edm-err="$error"
done

# La seconde requête d'une prévisualisation, contre la première de la même
# conversation, puis contre l'erreur `PreviewRequired` du correspondant qui l'a
# demandée — où elle se nomme `edm-req`, la règle ne connaissant qu'une requête.
crossValidate EDM-REQ1_EDM-REQ2 edm-req=requetePremiere edm-req2=requeteSeconde
crossValidate ebMS-REQ1_ebMS-REQ2 evidence_request_header1=requetePremiere.entete \
  evidence_request_header2=requeteSeconde.entete
crossValidate EDM-ERR_EDM-REQ2 edm-err=correspondant.erreurPrevisualisationRequise edm-req=requeteSeconde
crossValidate ebMS-ERR_ebMS-REQ2 evidence_error_response_header=correspondant.erreurPrevisualisationRequise.entete \
  evidence_request_header=requeteSeconde.entete

# Les règles FATAL que `EvidenceProvision::RejectMalformedIdentifiers` invoque
# pour refuser de répondre à une requête dont les identifiants ne sont pas des
# UUID. Sans ce spécimen, l'expression rationnelle du dépôt ne s'atteste
# qu'elle-même. `R-EDM-ebMS-037` n'existe pas en 1.2.5, où l'`ExchangeId` n'est
# pas une propriété d'en-tête : seule `-017` y mord.
if [ "$SPECIFICATION_EDM" = 'oots-edm:v1.2' ]; then
  refuse identifiantsMalformes.entete EDM-ebMS R-EDM-ebMS-017

  # Deux distributions demandées, que `R-EDM-REQ-C032` compte « = 1 or = 0 » à
  # l'étiquette 1.2.5 là où la 2.0.1 compte « > 0 » : la requête que la ligne
  # récente admet — un format structuré et une version lisible par un humain à
  # côté, le cas que nomme le 4.5.1 §3.5 — est celle que l'ancienne refuse. Sans
  # ce spécimen, rien ne dit que l'assertion de cette étiquette mord, tous les
  # autres n'en demandant qu'une. Pas de contrepartie en 2.0.1, où la même
  # requête est conforme, et pas d'entête : `EDM-REQ-C` est le seul jeu de règles
  # qui la juge.
  refuse requeteDeuxDistributions EDM-REQ-C R-EDM-REQ-C032
else
  refuse identifiantsMalformes.entete EDM-ebMS R-EDM-ebMS-017,R-EDM-ebMS-037

  # L'entête de la ligne 1.2 confronté à dessein aux règles de la 2.0.1 : deux
  # règles et non une, `R-EDM-ebMS-019` changeant de contexte entre les deux
  # étiquettes — ancrée sur `eb:Property` en 1.2.5, elle l'est sur
  # `eb:MessageProperties` en 2.0.1, où elle compte chacun des quatre noms une
  # fois, qu'un entête à deux propriétés enfreint autant que le comptage de
  # `-018`.
  refuse versionAnterieure.entete EDM-ebMS R-EDM-ebMS-018,R-EDM-ebMS-019
fi

# The combined LCM submission France renders from its declaration, then the
# same without the requirement only a `FulfillsRequirement` targets: the
# association dangles, and `R-LCM-SUB-S042`, `S073` and `S078` must refuse it,
# and they alone.
if [ "$SPECIFICATION_EDM" = 'oots-edm:v2.0' ]; then
  validate soumissionCombinee LCM-SUB-S
  validate soumissionCombinee EB-SUB-C
  validate soumissionCombinee DSD-SUB_RF-C
  refuse soumissionExigenceManquante LCM-SUB-S R-LCM-SUB-S042,R-LCM-SUB-S073,R-LCM-SUB-S078
fi

# Code 2 for a rule violation, distinct from the 1 any other failure returns
# (download, compilation): the caller can then retry a network fluke without
# replaying a non-conformance, which will not heal on its own.
if [ "$failed" -ne 0 ]; then
  echo
  echo "✗ Des règles Schematron sont violées."
  exit 2
fi

echo
echo "✓ Les messages, leurs entêtes ebMS et les paires d'un même échange sont conformes aux TDD $TDD_VERSION, et les spécimens malformés sont refusés."
