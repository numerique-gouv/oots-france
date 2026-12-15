import * as jose from 'jose'
import { SIGNING_ALGORITHM } from './key.js'
import { KeySetError } from './errors.js'

const KEPT_FOR = 5 * 60 * 1000
const FORCED_REREAD_INTERVAL = 60 * 1000
export const RESPONSE_TIMEOUT = 10 * 1000

// The keys OOTS-France publishes at `/auth/public_keys`: the one the
// beneficiary token is encrypted for (`use: enc`) and the one deliveries are
// signed with (`use: sig`), each chosen by its `use` (RFC 7517 §4.2), never by
// its place in the set.
//
// Kept five minutes. A delivery naming a `kid` the kept set lacks forces a
// reading, so that a rotated key is accepted at once — but once a minute at
// most, or anyone could make this server hammer OOTS-France by posting
// deliveries under made-up `kid`s. Concurrent callers share one reading in
// flight, so a second delivery under a rotated key waits for it rather than
// being judged against the old set.
export function ootsKeySet(baseUrl, { now = Date.now } = {}) {
  const url = `${baseUrl}/auth/public_keys`
  let kept = null
  let inFlight = null
  let lastForcedReread = -Infinity

  async function download() {
    let response
    try {
      response = await fetch(url, { signal: AbortSignal.timeout(RESPONSE_TIMEOUT) })
    } catch (error) {
      throw new KeySetError(`OOTS-France injoignable à ${url}`, { cause: error })
    }
    if (!response.ok) throw new KeySetError(`${url} a répondu ${response.status}`)

    let document
    try {
      document = await response.json()
    } catch (error) {
      throw new KeySetError(`${url} ne rend pas de JSON lisible`, { cause: error })
    }
    const readable = Array.isArray(document?.keys) && document.keys.every((key) => key !== null && typeof key === 'object')
    if (!readable) throw new KeySetError(`${url} ne publie pas de jeu de clés`)

    kept = { keys: document.keys, readAt: now() }
    return kept.keys
  }

  function read() {
    inFlight ??= download().finally(() => { inFlight = null })
    return inFlight
  }

  async function keys({ force = false } = {}) {
    if (inFlight) return inFlight
    if (force && now() - lastForcedReread >= FORCED_REREAD_INTERVAL) {
      lastForcedReread = now()
      return read()
    }
    if (kept && now() - kept.readAt < KEPT_FOR) return kept.keys

    return read()
  }

  async function importKey(published, algorithm) {
    try {
      return await jose.importJWK(published, algorithm)
    } catch (error) {
      throw new KeySetError(`${url} publie une clé ${published.use} illisible`, { cause: error })
    }
  }

  return {
    async encryptionKey() {
      const published = (await keys()).find((key) => key.use === 'enc')
      if (!published) throw new KeySetError(`${url} ne publie aucune clé sous use: enc`)

      return importKey(published, 'RSA-OAEP-256')
    },

    // What `jose.compactVerify` calls with the protected header.
    async signatureKey({ kid }) {
      if (typeof kid !== 'string') throw new jose.errors.JWKSNoMatchingKey()

      const among = (set) => set.find((key) => key.use === 'sig' && key.kid === kid)
      const published = among(await keys()) ?? among(await keys({ force: true }))
      if (!published) throw new jose.errors.JWKSNoMatchingKey()

      return importKey(published, SIGNING_ALGORITHM)
    },
  }
}
