import { createPrivateKey } from 'node:crypto'
import * as jose from 'jose'

export const ALGORITHME_SIGNATURE = 'ES256'

// Checked when the instance is built, so that a misconfigured key stops the
// server at boot rather than failing the first user's token.
export function lireCleSignature(cleSignature) {
  let jwk = cleSignature
  if (typeof cleSignature === 'string') {
    try {
      jwk = JSON.parse(cleSignature)
    } catch {
      throw new TypeError("cleSignature n'est pas du JSON : une clé P-256 privée au format JWK est attendue")
    }
  }

  const complete = jwk && jwk.kty === 'EC' && jwk.crv === 'P-256' &&
    ['x', 'y', 'd'].every((membre) => typeof jwk[membre] === 'string' && jwk[membre].length > 0)
  if (!complete) throw new TypeError('cleSignature doit être une clé P-256 privée au format JWK (kty EC, crv P-256, x, y et d)')

  const cle = { kty: 'EC', crv: 'P-256', x: jwk.x, y: jwk.y, d: jwk.d }
  try {
    createPrivateKey({ key: cle, format: 'jwk' })
  } catch (erreur) {
    throw new TypeError("cleSignature n'est pas une clé P-256 valide", { cause: erreur })
  }
  return cle
}

// The `kid` is the RFC 7638 thumbprint, which is how OOTS-France names keys
// too: a reader of the published set can recompute it from the key alone.
export async function importerCleSignature(jwk) {
  const publique = { kty: jwk.kty, crv: jwk.crv, x: jwk.x, y: jwk.y }
  const kid = await jose.calculateJwkThumbprint(publique)

  return {
    kid,
    privee: await jose.importJWK(jwk, ALGORITHME_SIGNATURE),
    publique: { ...publique, kid, use: 'sig', alg: ALGORITHME_SIGNATURE },
  }
}

export async function engendrerCleSignature() {
  const { privateKey } = await jose.generateKeyPair(ALGORITHME_SIGNATURE, { extractable: true })
  const jwk = await jose.exportJWK(privateKey)

  return { kty: jwk.kty, crv: jwk.crv, x: jwk.x, y: jwk.y, d: jwk.d }
}
