// FranceConnect+ dit le niveau par `acr` ; le contrat l'attend dans le
// vocabulaire des TDD, et refuse tout autre niveau.
const NIVEAUX = new Map([['eidas2', 'Substantial'], ['eidas3', 'High']])

// Ce que le contrat refuserait de toute façon, refusé avant de générer le jeton.
const REFERENCE = /^[\x20-\x7E]{1,128}$/
const texte = (valeur) => typeof valeur === 'string' && valeur !== ''
// Un claim facultatif vide est un claim absent : le contrat refuse un `sexe` ou
// un `lieuNaissance` vides.
const facultatif = (valeur) => (typeof valeur === 'string' && valeur.trim() !== '' ? valeur : undefined)

async function jetonDuBeneficiaire({ identite, reference }) {
  const signe = await new jose.SignJWT({
    niveauGarantie: NIVEAUX.get(identite.acr),
    nomUsage: identite.family_name,
    prenom: identite.given_name,
    dateNaissance: identite.birthdate,
    sexe: facultatif(identite.gender),
    lieuNaissance: facultatif(identite.birthplace),
    reference,
  })
    .setProtectedHeader({ alg: 'ES256', kid })
    .setIssuer(SIRET)
    .setAudience(OOTS)
    .setJti(randomUUID())
    .setExpirationTime('4m')
    .sign(cleSignature)

  return new jose.CompactEncrypt(new TextEncoder().encode(signe))
    .setProtectedHeader({ alg: 'RSA-OAEP-256', enc: 'A256GCM' })
    .encrypt(await cleOots('enc', 'RSA-OAEP-256'))
}

// Un jeton d'appel : signé, non chiffré, sans `jti`. Restreint par `echange`
// quand il part vers le navigateur ; sans, pour ce que le serveur lit lui-même.
function jetonDAppel(echange) {
  return new jose.SignJWT(echange === undefined ? {} : { echange })
    .setProtectedHeader({ alg: 'ES256', kid })
    .setIssuer(SIRET)
    .setAudience(OOTS)
    .setExpirationTime('4m')
    .sign(cleSignature)
}
