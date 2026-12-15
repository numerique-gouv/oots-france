import { createPrivateKey } from 'node:crypto'
import * as jose from 'jose'

export const SIGNING_ALGORITHM = 'ES256'

// Checked when the instance is built, so that a misconfigured key stops the
// server at boot rather than failing the first user's token.
export function readSigningKey(signingKey) {
  let jwk = signingKey
  if (typeof signingKey === 'string') {
    try {
      jwk = JSON.parse(signingKey)
    } catch {
      throw new TypeError("signingKey n'est pas du JSON : une clé P-256 privée au format JWK est attendue")
    }
  }

  const complete = jwk && jwk.kty === 'EC' && jwk.crv === 'P-256' &&
    ['x', 'y', 'd'].every((member) => typeof jwk[member] === 'string' && jwk[member].length > 0)
  if (!complete) throw new TypeError('signingKey doit être une clé P-256 privée au format JWK (kty EC, crv P-256, x, y et d)')

  const key = { kty: 'EC', crv: 'P-256', x: jwk.x, y: jwk.y, d: jwk.d }
  try {
    createPrivateKey({ key, format: 'jwk' })
  } catch (error) {
    throw new TypeError("signingKey n'est pas une clé P-256 valide", { cause: error })
  }
  return key
}

// The `kid` is the RFC 7638 thumbprint, which is how OOTS-France names keys
// too: a reader of the published set can recompute it from the key alone.
export async function importSigningKey(jwk) {
  const publicJwk = { kty: jwk.kty, crv: jwk.crv, x: jwk.x, y: jwk.y }
  const kid = await jose.calculateJwkThumbprint(publicJwk)

  return {
    kid,
    privateKey: await jose.importJWK(jwk, SIGNING_ALGORITHM),
    publicJwk: { ...publicJwk, kid, use: 'sig', alg: SIGNING_ALGORITHM },
  }
}

export async function generateSigningKey() {
  const { privateKey } = await jose.generateKeyPair(SIGNING_ALGORITHM, { extractable: true })
  const jwk = await jose.exportJWK(privateKey)

  return { kty: jwk.kty, crv: jwk.crv, x: jwk.x, y: jwk.y, d: jwk.d }
}
