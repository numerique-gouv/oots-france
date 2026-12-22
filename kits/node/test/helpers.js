import { createHash } from 'node:crypto'
import { createServer } from 'node:http'
import * as jose from 'jose'
import { generateSigningKey } from '../src/key.js'

export const SIRET = '12345678900017'

export async function start(handler) {
  const server = createServer(handler)
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve))

  return {
    url: `http://127.0.0.1:${server.address().port}`,
    close: () => new Promise((resolve) => server.close(resolve)),
  }
}

// What a test of the kit stands against: the key set OOTS-France publishes and
// the state of an exchange, read under a call token whose signature it checks
// against the key the test hands it — as the real one checks it against the
// key set the registration declares.
export async function fakeOots({ providerPublicKey }) {
  const encryption = await jose.generateKeyPair('RSA-OAEP-256', { extractable: true })
  let signature = await jose.generateKeyPair('ES256', { extractable: true })
  const published = async (key, use, alg) => {
    const jwk = await jose.exportJWK(key)
    return { ...jwk, use, alg, kid: await jose.calculateJwkThumbprint(jwk) }
  }
  const keySet = {
    keys: [await published(signature.publicKey, 'sig', 'ES256'), await published(encryption.publicKey, 'enc', 'RSA-OAEP-256')],
  }

  const fake = {
    requests: [],
    states: new Map(),
    // What OOTS-France holds, by exchange: `{ format, content }`, handed over at
    // every retrieval until `erased` names the exchange, its term passed.
    held: new Map(),
    erased: new Set(),
    retrievals: [],
    callTokens: [],
    keySetStatus: 200,
    refusal: null,
    rawBody: undefined,
    keySet,

    async open(token) {
      const { plaintext } = await jose.compactDecrypt(token, encryption.privateKey)
      const signed = new TextDecoder().decode(plaintext)
      const { payload, protectedHeader } = await jose.jwtVerify(signed, await providerPublicKey(), {
        algorithms: ['ES256'], audience: fake.url, issuer: SIRET,
      })
      return { payload, protectedHeader, jweHeader: jose.decodeProtectedHeader(token) }
    },

    // A new delivery signing key, published in place of the old one.
    async rotate() {
      signature = await jose.generateKeyPair('ES256', { extractable: true })
      keySet.keys[0] = await published(signature.publicKey, 'sig', 'ES256')
    },

    // A delivery as OOTS-France signs it, for `exchange` and `conversation`.
    async delivery({ content, exchange, conversation, reference, key = signature.privateKey, kid = keySet.keys[0].kid }) {
      const payload = { exchange, conversation, digest: createHash('sha256').update(content).digest('hex'), iat: 0, reference }
      return new jose.CompactSign(new TextEncoder().encode(JSON.stringify(payload)))
        .setProtectedHeader({ alg: 'ES256', kid })
        .sign(key)
    },
  }

  const server = await start(async (req, res) => {
    fake.requests.push({ method: req.method, path: req.url })
    if (req.url === '/auth/public_keys') {
      res.statusCode = fake.keySetStatus
      return res.end(JSON.stringify(keySet))
    }

    const request = req.url.match(/^\/api\/v1\/evidence_requests\/([^/?]+)(\/document)?$/)
    if (req.method === 'GET' && request) {
      try {
        const token = req.headers.authorization?.replace(/^Bearer /, '')
        const { payload } = await jose.jwtVerify(token, await providerPublicKey(), {
          algorithms: ['ES256'], audience: fake.url, issuer: SIRET,
        })
        fake.callTokens.push(payload)
      } catch {
        return respond(res, 401, { code: 'invalid_token', error: 'jeton refusé' })
      }
      if (fake.refusal) return respond(res, fake.refusal.status, { code: fake.refusal.code, error: 'refus du faux' })
      if (fake.rawBody !== undefined) {
        res.statusCode = 200
        return res.end(fake.rawBody)
      }

      const exchange = decodeURIComponent(request[1])
      if (request[2]) return retrieve(res, exchange)

      const state = fake.states.get(exchange)
      if (!state) return respond(res, 404, { code: 'unknown_exchange', error: 'inconnu' })
      return respond(res, 200, state)
    }

    respond(res, 404, {})
  })
  fake.url = server.url
  fake.close = server.close

  function retrieve(res, exchange) {
    if (fake.erased.has(exchange)) return respond(res, 410, { code: 'evidence_erased', error: 'effacé' })
    const held = fake.held.get(exchange)
    if (held) {
      fake.retrievals.push(exchange)
      res.statusCode = 200
      res.setHeader('Content-Type', held.format)
      return res.end(held.content)
    }
    if (fake.states.has(exchange)) return respond(res, 404, { code: 'evidence_not_held', error: 'non gardé' })
    return respond(res, 404, { code: 'unknown_exchange', error: 'inconnu' })
  }

  return fake
}

function respond(res, status, body) {
  res.statusCode = status
  res.setHeader('Content-Type', 'application/json')
  res.end(JSON.stringify(body))
}

export async function testKey() {
  const jwk = await generateSigningKey()
  const publicKey = await jose.importJWK({ kty: jwk.kty, crv: jwk.crv, x: jwk.x, y: jwk.y }, 'ES256')
  return { jwk, publicKey }
}

export const IDENTITY = {
  acr: 'eidas2',
  family_name: 'Dupont',
  given_name: 'Sophie',
  birthdate: '1965-11-25',
  gender: 'female',
  birthplace: '44109',
}

export async function post(url, body, headers = {}) {
  const response = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers },
    body: typeof body === 'string' ? body : JSON.stringify(body),
  })
  return { status: response.status, body: await response.json().catch(() => null) }
}

// The case form of the integration guide, as a browser sends it: in
// `multipart/form-data`, with the empty file field the user left, and one
// `oots_exchange` field per card.
export async function submit(url, exchanges, headers = {}) {
  const form = new FormData()
  form.append('diploma', new Blob([]), '')
  for (const field of exchanges) form.append('oots_exchange', field)
  const response = await fetch(url, { method: 'POST', headers, body: form })
  return { status: response.status, body: await response.json().catch(() => null) }
}
