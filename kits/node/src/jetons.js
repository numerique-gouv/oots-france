import { randomUUID } from 'node:crypto'
import * as jose from 'jose'
import { ALGORITHME_SIGNATURE } from './cle.js'

// The contract refuses an `exp` more than five minutes past the moment it
// receives the token; one minute is left for the clocks to disagree.
const VALIDITE = '4m'

// The beneficiary token: a JWS signed with the service provider's key, which
// OOTS-France verifies against the key set its registration declares, then
// encrypted for the key OOTS-France publishes under `use: enc`. Usable once:
// `jti` is fresh at each call.
export async function jetonDuBeneficiaire({ cle, siret, adresse, claims, cleDeChiffrement }) {
  const signe = await new jose.SignJWT(claims)
    .setProtectedHeader({ alg: ALGORITHME_SIGNATURE, kid: cle.kid })
    .setIssuer(siret)
    .setAudience(adresse)
    .setJti(randomUUID())
    .setExpirationTime(VALIDITE)
    .sign(cle.privee)

  return new jose.CompactEncrypt(new TextEncoder().encode(signe))
    .setProtectedHeader({ alg: 'RSA-OAEP-256', enc: 'A256GCM' })
    .encrypt(cleDeChiffrement)
}

// The call token reads the state of an exchange. It names nobody, so it is
// signed and not encrypted, and has no `jti`: a reading changes nothing.
// `echange` narrows it to one exchange — the form handed to a browser; the
// server keeps the unnarrowed one for its own readings.
export async function jetonDAppel({ cle, siret, adresse, echange }) {
  return new jose.SignJWT(echange === undefined ? {} : { echange })
    .setProtectedHeader({ alg: ALGORITHME_SIGNATURE, kid: cle.kid })
    .setIssuer(siret)
    .setAudience(adresse)
    .setExpirationTime(VALIDITE)
    .sign(cle.privee)
}
