import { createHash } from 'node:crypto'
import * as jose from 'jose'
import { SIGNING_ALGORITHM, importSigningKey, readSigningKey } from './key.js'
import { KeySetError, OotsError } from './errors.js'
import { beneficiaryClaims, requireReference, SealingRefusal } from './identity.js'
import { BodyTooLong, isJsonObject, readJsonObject, readBytes, queryParameters, respondJson, respondEmpty } from './http.js'
import { RESPONSE_TIMEOUT, ootsKeySet } from './key-set.js'
import { callToken, beneficiaryToken } from './tokens.js'

const TOKEN_BODY_LIMIT = 16 * 1024
const DELIVERY_LIMIT = 20 * 1024 * 1024

// One instance per deployment of OOTS-France the service provider is
// registered with. `url` is that deployment's public address, the `aud` of
// every token; `siret` the one the registration carries, their `iss`.
export function ootsFrance({ url, siret, signingKey }) {
  const base = readUrl(url)
  if (typeof siret !== 'string' || !/^\d{14}$/.test(siret)) throw new TypeError('siret doit compter 14 chiffres')
  const jwk = readSigningKey(signingKey)
  let key
  const importedKey = () => (key ??= importSigningKey(jwk))
  const keySet = ootsKeySet(base)

  // Under a call token narrowed to no exchange, which never leaves the server.
  async function read(path) {
    const token = await callToken({ key: await importedKey(), siret, url: base })
    const response = await fetch(`${base}${path}`, {
      headers: { Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(RESPONSE_TIMEOUT),
    })
    if (response.status !== 200) {
      const body = await response.json().catch(() => null)
      const refusal = isJsonObject(body) ? body : {}
      throw new OotsError(response.status, stringOrUndefined(refusal.code), stringOrUndefined(refusal.error))
    }
    return response
  }

  async function state(exchange) {
    const response = await read(`/api/v1/evidence_requests/${encodeURIComponent(exchange)}`)
    const body = await response.json().catch(() => null)
    if (!isJsonObject(body)) throw new OotsError(response.status, 'unreadable_response', "OOTS-France a rendu un état qui n'est pas un objet JSON")

    return body
  }

  // The evidence OOTS-France holds for twenty-four hours after it arrived,
  // delivered or not: handed over at every call until then, which the state
  // says by `heldUntil`. A provider the evidence was delivered to has no need
  // to call this.
  async function retrieve(exchange) {
    const response = await read(`/api/v1/evidence_requests/${encodeURIComponent(exchange)}/document`)

    return { format: response.headers.get('content-type'), content: Buffer.from(await response.arrayBuffer()) }
  }

  // Chapter 4.9 §5 has the portal confirm that whoever comes back is the user
  // executing the procedure; the same check guards every reading the browser
  // asks for. The state is read under the server's own, unnarrowed call token.
  async function tokenForExchange(res, exchange, reference) {
    let current
    try {
      current = await state(exchange)
    } catch (error) {
      if (error instanceof OotsError && error.code === 'unknown_exchange') return refuseExchange(res, exchange)
      console.error("[oots-france] lecture de l'état impossible :", error)
      return refuse(res, 502, 'unreadable_state')
    }
    if (current.reference !== reference) return refuseExchange(res, exchange)

    respondJson(res, 200, { token: await callToken({ key: await importedKey(), siret, url: base, exchange }) })
  }

  async function beneficiaryTokenOfSession(res, { identity, reference }) {
    const claims = beneficiaryClaims(identity, reference)
    const token = await beneficiaryToken({
      key: await importedKey(), siret, url: base, claims, encryptionKey: await keySet.encryptionKey(),
    })
    respondJson(res, 200, { token })
  }

  return {
    // The key set OOTS-France reads at the address the registration declares.
    publicKeys() {
      return async (_req, res) => {
        try {
          respondJson(res, 200, { keys: [(await importedKey()).publicJwk] })
        } catch (error) {
          fail(res, error)
        }
      }
    },

    // The token route the page of the portal calls with the user's cookie.
    // `fn` reads the session and returns `{ identity, reference }` — the claims
    // FranceConnect+ returned, `acr` included, and the case reference — or
    // nothing when there is no session.
    tokenRoute(fn) {
      requireFunction(fn)
      return async (req, res) => {
        try {
          const session = await fn(req)
          if (!session) return refuse(res, 401, 'no_session')

          const body = await readJsonObject(req, TOKEN_BODY_LIMIT)
          if (body === undefined) return refuse(res, 400, 'unreadable_body')
          if (!('exchange' in body)) return await beneficiaryTokenOfSession(res, session)
          if (typeof body.exchange !== 'string' || body.exchange === '') return refuse(res, 400, 'unreadable_body')

          requireReference(session.reference)
          return await tokenForExchange(res, body.exchange, session.reference)
        } catch (error) {
          return fail(res, error)
        }
      }
    },

    // The delivery of the evidence, at the address the registration declares.
    // `fn` is called only once the delivery is verified, then `204`. OOTS-France
    // sends the same delivery again when it is not acknowledged, so `fn` may
    // see one exchange twice.
    delivery(fn, { limit = DELIVERY_LIMIT } = {}) {
      requireFunction(fn)
      if (!Number.isSafeInteger(limit) || limit <= 0) throw new TypeError('limit doit être un nombre entier positif d\'octets')
      return async (req, res) => {
        let delivered
        try {
          delivered = await verifyDelivery(req, keySet, limit)
        } catch (error) {
          if (error instanceof RejectedDelivery) {
            console.warn(`[oots-france] envoi refusé : ${error.message}`)
            return respondEmpty(res, 401)
          }
          if (error instanceof KeySetError) {
            console.error(`[oots-france] envoi non vérifié : ${error.message}`)
            return respondEmpty(res, 503)
          }
          if (error instanceof BodyTooLong) {
            console.warn(`[oots-france] envoi refusé : ${error.message}, que l'option limit de delivery relève`)
            return respondEmpty(res, 413)
          }
          console.error('[oots-france] envoi non vérifié :', error)
          return respondEmpty(res, 500)
        }

        try {
          await fn(delivered)
        } catch (error) {
          console.error('[oots-france] la fonction passée à delivery a échoué :', error)
          return respondEmpty(res, 500)
        }
        respondEmpty(res, 204)
      }
    },

    state,
    retrieve,
  }
}

class RejectedDelivery extends Error {
  constructor(message) {
    super(message)
    this.name = 'RejectedDelivery'
  }
}

// Against the key OOTS-France publishes under `use: sig`, in the one
// algorithm the contract signs with — never one the header names. The payload
// is attached, so the signature and the exchange and conversation it names
// are checked against the address before a byte of the body is read, without
// which a delivery signed for one exchange could be replayed under another;
// then the digest against the body, without which its content could be
// swapped. Only what proves the delivery bad is refused: any other error is
// this side's, and its 500 has OOTS-France deliver again.
async function verifyDelivery(req, keySet, limit) {
  const signature = req.headers['oots-signature']
  if (typeof signature !== 'string' || signature === '') throw new RejectedDelivery('en-tête Oots-Signature absent')

  let signed
  try {
    const { payload } = await jose.compactVerify(signature, keySet.signatureKey, { algorithms: [SIGNING_ALGORITHM] })
    signed = JSON.parse(new TextDecoder().decode(payload))
  } catch (error) {
    if (error instanceof jose.errors.JOSEError || error instanceof SyntaxError) {
      throw new RejectedDelivery(`signature invalide (${error.code ?? error.message})`)
    }
    throw error
  }
  if (!isJsonObject(signed)) throw new RejectedDelivery("la charge signée n'est pas un objet JSON")

  const parameters = queryParameters(req)
  const address = { exchange: parameters.get('exchange'), conversation: parameters.get('conversation') }
  for (const [claim, value] of Object.entries(address)) {
    if (!value || signed[claim] !== value) throw new RejectedDelivery(`${claim} de l'adresse différent de celui signé`)
  }

  const content = await readBytes(req, limit)
  if (signed.digest !== createHash('sha256').update(content).digest('hex')) {
    throw new RejectedDelivery('empreinte signée différente de celle du corps reçu')
  }

  return { reference: signed.reference, ...address, format: req.headers['content-type'], content }
}

// The deployment's public address, which every token names as its `aud`:
// nothing but a scheme, a host and a path. Kept as written, trailing slashes
// aside — OOTS-France compares the `aud` with its own address character for
// character, and `URL` would rewrite a default port or a capital.
function readUrl(url) {
  let parsed
  try {
    parsed = new URL(url)
  } catch {
    throw new TypeError("url doit être l'adresse http(s) du déploiement d'OOTS-France")
  }
  const bare = ['http:', 'https:'].includes(parsed.protocol) && parsed.hostname !== '' &&
    !parsed.username && !parsed.password && !parsed.search && !parsed.hash
  if (!bare) throw new TypeError("url doit être l'adresse http(s) du déploiement d'OOTS-France, sans identifiants, paramètres ni ancre")

  let base = url
  while (base.endsWith('/')) base = base.slice(0, -1)
  return base
}

function requireFunction(fn) {
  if (typeof fn !== 'function') throw new TypeError('une fonction est attendue')
}

function stringOrUndefined(value) {
  return typeof value === 'string' ? value : undefined
}

function refuse(res, status, code) {
  respondJson(res, status, { code })
}

function refuseExchange(res, exchange) {
  console.warn(`[oots-france] jeton refusé pour l'échange ${JSON.stringify(exchange.slice(0, 128))}, étranger au dossier de la session`)
  refuse(res, 403, 'foreign_exchange')
}

function fail(res, error) {
  if (error instanceof SealingRefusal) {
    if (error.status >= 500) console.error(`[oots-france] ${error.message}`)
    return refuse(res, error.status, error.code)
  }
  if (error instanceof BodyTooLong) return refuse(res, 413, 'body_too_long')
  if (error instanceof KeySetError) {
    console.error(`[oots-france] ${error.message}`)
    return refuse(res, 502, 'oots_keys_unusable')
  }
  console.error('[oots-france]', error)
  return refuse(res, 500, 'internal_error')
}
