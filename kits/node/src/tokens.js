import { randomUUID } from 'node:crypto'
import * as jose from 'jose'
import { SIGNING_ALGORITHM } from './key.js'

// The contract refuses an `exp` more than five minutes past the moment it
// receives the token; one minute is left for the clocks to disagree.
const VALIDITY = '4m'

// The beneficiary token: a JWS signed with the service provider's key, which
// OOTS-France verifies against the key set its registration declares, then
// encrypted for the key OOTS-France publishes under `use: enc`. Usable once:
// `jti` is fresh at each call.
export async function beneficiaryToken({ key, siret, url, claims, encryptionKey }) {
  const signed = await new jose.SignJWT(claims)
    .setProtectedHeader({ alg: SIGNING_ALGORITHM, kid: key.kid })
    .setIssuer(siret)
    .setAudience(url)
    .setJti(randomUUID())
    .setExpirationTime(VALIDITY)
    .sign(key.privateKey)

  return new jose.CompactEncrypt(new TextEncoder().encode(signed))
    .setProtectedHeader({ alg: 'RSA-OAEP-256', enc: 'A256GCM' })
    .encrypt(encryptionKey)
}

// The call token reads the state of an exchange. It names nobody, so it is
// signed and not encrypted, and has no `jti`: a reading changes nothing.
// `exchange` narrows it to one exchange — the form handed to a browser; the
// server keeps the unnarrowed one for its own readings.
export async function callToken({ key, siret, url, exchange }) {
  return new jose.SignJWT(exchange === undefined ? {} : { exchange })
    .setProtectedHeader({ alg: SIGNING_ALGORITHM, kid: key.kid })
    .setIssuer(siret)
    .setAudience(url)
    .setExpirationTime(VALIDITY)
    .sign(key.privateKey)
}
