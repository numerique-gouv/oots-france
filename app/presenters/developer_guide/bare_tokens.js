// FranceConnect+ attests only `eidas2` and `eidas3`. The example translates them
// into the vocabulary of the TDD, and its token route refuses any other `acr`.
const LEVELS = new Map([['eidas2', 'Substantial'], ['eidas3', 'High']])

// What the contract would refuse anyway, refused before the token is generated.
const REFERENCE = /^[\x20-\x7E]{1,128}$/
const text = (value) => typeof value === 'string' && value !== ''
// A blank optional claim is an absent one: the contract refuses a blank
// `gender` or `placeOfBirth`.
const optional = (value) => (typeof value === 'string' && value.trim() !== '' ? value : undefined)

async function beneficiaryToken({ identity, reference }) {
  const signed = await new jose.SignJWT({
    levelOfAssurance: LEVELS.get(identity.acr),
    familyName: identity.family_name,
    givenName: identity.given_name,
    dateOfBirth: identity.birthdate,
    gender: optional(identity.gender),
    placeOfBirth: optional(identity.birthplace),
    reference,
  })
    .setProtectedHeader({ alg: 'ES256', kid })
    .setIssuer(SIRET)
    .setAudience(OOTS)
    .setJti(randomUUID())
    .setExpirationTime('4m')
    .sign(signingKey)

  return new jose.CompactEncrypt(new TextEncoder().encode(signed))
    .setProtectedHeader({ alg: 'RSA-OAEP-256', enc: 'A256GCM' })
    .encrypt(await ootsKey('enc', 'RSA-OAEP-256'))
}

// A call token: signed, not encrypted, without `jti`. Narrowed by `exchange`
// when it goes to the browser; without, for what the server reads itself.
function callToken(exchange) {
  return new jose.SignJWT(exchange === undefined ? {} : { exchange })
    .setProtectedHeader({ alg: 'ES256', kid })
    .setIssuer(SIRET)
    .setAudience(OOTS)
    .setExpirationTime('4m')
    .sign(signingKey)
}
