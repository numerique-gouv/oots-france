// A service provider's server, written with the jose library alone: every
// gesture the kit makes, made here by hand, the case check included. Same
// routes as the example "with the kit", and played the same way by the CI.
import { createHash, randomUUID } from 'node:crypto'
import express from 'express'
import { rateLimit } from 'express-rate-limit'
import * as jose from 'jose'

let OOTS = process.env.OOTS_FRANCE_URL
while (OOTS.endsWith('/')) OOTS = OOTS.slice(0, -1)
const SIRET = process.env.OOTS_SIRET
const TIMEOUT = 10_000

// Your private P-256 key, and its `kid`: the RFC 7638 thumbprint of its public part.
const { kty, crv, x, y, d } = JSON.parse(process.env.OOTS_SIGNING_KEY)
const publicKey = { kty, crv, x, y }
const kid = await jose.calculateJwkThumbprint(publicKey)
const signingKey = await jose.importJWK({ ...publicKey, d }, 'ES256')

// The keys of OOTS-France, each chosen by its `use` and never by its place:
// `enc` to encrypt the beneficiary token, `sig` to verify the delivery. Kept
// five minutes; a delivery under an unknown `kid` has them read again, once a
// minute at most, so that no forged delivery has OOTS-France called at every
// request.
class UnreadableKeySet extends Error {}

const ootsKeySet = { keys: null, readAt: 0, rereadAt: 0 }

async function ootsKeys({ force = false } = {}) {
  const now = Date.now()
  const reread = !ootsKeySet.keys || now - ootsKeySet.readAt > 5 * 60_000 || (force && now - ootsKeySet.rereadAt > 60_000)
  if (!reread) return ootsKeySet.keys
  if (force) ootsKeySet.rereadAt = now

  let keys
  try {
    const response = await fetch(`${OOTS}/auth/public_keys`, { signal: AbortSignal.timeout(TIMEOUT) })
    if (!response.ok) throw new Error(`statut ${response.status}`)
    ;({ keys } = await response.json())
  } catch (error) {
    throw new UnreadableKeySet(`${OOTS}/auth/public_keys ne se lit pas`, { cause: error })
  }
  if (!Array.isArray(keys)) throw new UnreadableKeySet(`${OOTS}/auth/public_keys ne publie pas de jeu de clés`)
  Object.assign(ootsKeySet, { keys, readAt: now })
  return keys
}

async function ootsKey(use, alg, expectedKid) {
  const pick = (keys) => keys.find((k) => k?.use === use && (expectedKid === undefined || k.kid === expectedKid))
  const key = pick(await ootsKeys()) ?? (expectedKid === undefined ? undefined : pick(await ootsKeys({ force: true })))
  if (!key) throw new jose.errors.JWKSNoMatchingKey(`OOTS-France ne publie aucune clé ${use}${expectedKid ? ` sous le kid ${expectedKid}` : ''}`)
  return jose.importJWK(key, alg).catch((error) => { throw new UnreadableKeySet(`clé ${use} d'OOTS-France illisible`, { cause: error }) })
}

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

async function state(exchange) {
  const response = await fetch(`${OOTS}/api/v1/evidence_requests/${encodeURIComponent(exchange)}`, {
    headers: { Authorization: `Bearer ${await callToken()}` },
    signal: AbortSignal.timeout(TIMEOUT),
  })
  return { status: response.status, body: await response.json().catch(() => null) }
}

// The evidence OOTS-France holds twenty-four hours, delivered or not, and hands
// over at every call until then: under a call token without `exchange`, the
// server's own.
async function retrieve(exchange) {
  const response = await fetch(`${OOTS}/api/v1/evidence_requests/${encodeURIComponent(exchange)}/document`, {
    headers: { Authorization: `Bearer ${await callToken()}` },
    signal: AbortSignal.timeout(TIMEOUT),
  })
  if (response.status !== 200) {
    const body = await response.json().catch(() => null)
    throw new Error(`récupération refusée : ${response.status} ${body?.code ?? ''}`)
  }
  return { format: response.headers.get('content-type'), content: Buffer.from(await response.arrayBuffer()) }
}

// Only `unknown_exchange` says the exchange is foreign; any other refusal, or
// an unreadable state, is a failure to log.
async function exchangeOfCase(exchange, reference) {
  let read
  try {
    read = await state(exchange)
  } catch (error) {
    console.error("lecture de l'état impossible :", error)
    return { refusal: 502 }
  }
  if (read.status === 404 && read.body?.code === 'unknown_exchange') return { refusal: 403 }
  if (read.status !== 200 || !read.body) {
    console.error(`lecture de l'état refusée : ${read.status} ${read.body?.code ?? ''}`)
    return { refusal: 502 }
  }
  if (read.body.reference !== reference) return { refusal: 403 }
  return { state: read.body }
}

const sessions = new Map()
const cases = new Map()

const attach = (reference, piece) => cases.set(reference, [...(cases.get(reference) ?? []), piece])
const received = (reference, exchange) => (cases.get(reference) ?? []).some((piece) => piece.exchange === exchange)
const digestOf = (content) => createHash('sha256').update(content).digest('hex')

const session = (req) => sessions.get(req.headers.cookie?.match(/(?:^|;\s*)session=([^;]+)/)?.[1])

const app = express()

// The delivery route is public, and each call verifies a signature there:
// rate-limited, as your front end would do.
const deliveryLimit = rateLimit({ windowMs: 60_000, limit: 120 })

app.get('/auth/public_keys', (_req, res) => {
  res.json({ keys: [{ ...publicKey, kid, use: 'sig', alg: 'ES256' }] })
})

app.post('/login', express.json(), (req, res) => {
  const id = randomUUID()
  sessions.set(id, { identity: req.body.identity, reference: req.body.reference })
  res.setHeader('Set-Cookie', `session=${id}; HttpOnly; SameSite=Lax; Path=/`)
  res.sendStatus(204)
})

app.post('/oots/token', express.json({ limit: '16kb' }), async (req, res) => {
  const current = session(req)
  if (!current) return res.sendStatus(401)
  if (!text(current.reference)) return res.status(500).json({ code: 'missing_reference' })
  if (!REFERENCE.test(current.reference)) return res.status(500).json({ code: 'invalid_reference' })
  if (req.body === null || typeof req.body !== 'object' || Array.isArray(req.body)) {
    return res.status(400).json({ code: 'unreadable_body' })
  }
  res.setHeader('Cache-Control', 'no-store')

  if (req.body.exchange === undefined) {
    const identity = current.identity ?? {}
    if (!LEVELS.has(identity.acr)) return res.status(403).json({ code: 'level_not_attested' })
    if (![identity.family_name, identity.given_name, identity.birthdate].every(text)) {
      return res.status(500).json({ code: 'incomplete_identity' })
    }
    return res.json({ token: await beneficiaryToken({ identity, reference: current.reference }) })
  }
  if (!text(req.body.exchange)) return res.status(400).json({ code: 'unreadable_body' })

  // The token of an exchange is generated only for an exchange of the
  // session's case: the server reads its state again and compares the reference.
  const { refusal } = await exchangeOfCase(req.body.exchange, current.reference)
  if (refusal) return res.sendStatus(refusal)
  res.json({ token: await callToken(req.body.exchange) })
})

// The delivery, in two steps. First the signature, against the `sig` key of
// OOTS-France, in ES256 and not in the algorithm the header would announce,
// and the signed exchange and conversation against those of the address —
// before the body is read, the signed payload being attached to the header.
async function verifySignature(req, res, next) {
  try {
    const { payload } = await jose.compactVerify(req.get('Oots-Signature') ?? '',
      (header) => ootsKey('sig', 'ES256', header.kid), { algorithms: ['ES256'] })
    const signed = JSON.parse(new TextDecoder().decode(payload))
    const { exchange, conversation } = req.query
    if (!exchange || !conversation || signed?.exchange !== exchange || signed.conversation !== conversation) {
      console.warn("envoi refusé : échange ou conversation de l'adresse différents de ceux signés")
      return res.sendStatus(401)
    }
    res.locals.signed = signed
    next()
  } catch (error) {
    // Only what proves the delivery invalid is worth a 401; as long as the keys
    // of OOTS-France do not work, 503; the rest is a failure on this side, and
    // its 500 has the delivery made again.
    if (error instanceof jose.errors.JOSEError || error instanceof SyntaxError) {
      console.warn('envoi refusé :', error.message)
      return res.sendStatus(401)
    }
    console.error('envoi non vérifié :', error)
    res.sendStatus(error instanceof UnreadableKeySet ? 503 : 500)
  }
}

// Then the signed digest against the body received.
app.post('/oots/document', deliveryLimit, verifySignature, express.raw({ type: '*/*', limit: '20mb' }), (req, res) => {
  const { signed } = res.locals
  const digest = digestOf(req.body)
  if (signed.digest !== digest) {
    console.warn('envoi refusé : empreinte signée différente de celle du corps reçu')
    return res.sendStatus(401)
  }

  attach(signed.reference, { exchange: signed.exchange, conversation: signed.conversation, format: req.get('Content-Type'), digest })
  res.sendStatus(204)
})

// The submission of the case: the form of the page, sent as
// `multipart/form-data` and read by the `Response` of Node, with no other
// library. Each card adds its own `oots_exchange`, which carries its exchanges
// separated by a space. Every state is read again and its reference compared
// before anything is retrieved, so that a refused case retrieves nothing; then
// each evidence is retrieved when the state carries `heldUntil` and the
// delivery route did not receive it.
// The session is checked before the form, up to 20 MB, is read.
const signedIn = (req, res, next) => (session(req) ? next() : res.sendStatus(401))

app.post('/case', signedIn, express.raw({ type: 'multipart/form-data', limit: '20mb' }), async (req, res) => {
  const current = session(req)
  // A body in any other type would read as an empty form, without `oots_exchange`.
  if (!req.is('multipart/form-data')) return res.status(400).json({ code: 'unreadable_body' })
  const form = await new Response(req.body, { headers: { 'Content-Type': req.get('Content-Type') } }).formData()
    .catch((error) => { console.warn('dossier refusé, formulaire illisible :', error.message); return null })
  if (!form) return res.status(400).json({ code: 'unreadable_body' })
  const exchanges = form.getAll('oots_exchange').filter(text).flatMap((value) => value.split(' ')).filter(text)

  const reads = []
  for (const exchange of exchanges) {
    const { refusal, state: read } = await exchangeOfCase(exchange, current.reference)
    if (refusal) return res.sendStatus(refusal)
    reads.push({ exchange, read })
  }

  for (const { exchange, read } of reads) {
    if (!read.heldUntil || received(current.reference, exchange)) continue

    try {
      const { format, content } = await retrieve(exchange)
      attach(current.reference, { exchange, conversation: read.conversation, format, digest: digestOf(content) })
    } catch (error) {
      console.error('récupération du justificatif impossible :', error)
      return res.sendStatus(502)
    }
  }
  res.json(cases.get(current.reference) ?? [])
})

app.get('/exchanges/:exchange', async (req, res) => {
  const current = session(req)
  if (!current) return res.sendStatus(401)

  const { refusal, state: read } = await exchangeOfCase(req.params.exchange, current.reference)
  if (refusal) return res.sendStatus(refusal)
  res.json(read)
})

app.get('/case', (req, res) => {
  const current = session(req)
  if (!current) return res.sendStatus(401)

  res.json(cases.get(current.reference) ?? [])
})

const server = app.listen(Number(process.env.PORT ?? 4200), () => {
  console.log(`À l'écoute sur le port ${server.address().port}`)
})
