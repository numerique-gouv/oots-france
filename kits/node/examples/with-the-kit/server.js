// A service provider's server, built on the kit. The CI plays it against the
// whole stack (features/kit_node.feature); the example "without the kit" does
// the same with the jose library alone.
import { createHash, randomUUID } from 'node:crypto'
import express from 'express'
import { rateLimit } from 'express-rate-limit'
import { OotsError, ootsFrance } from '@oots-france/server'

const oots = ootsFrance({
  url: process.env.OOTS_FRANCE_URL,
  siret: process.env.OOTS_SIRET,
  signingKey: process.env.OOTS_SIGNING_KEY,
})

// In memory, for the example: a real server keeps its sessions and its cases.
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

// 1. Your public key, against which OOTS-France verifies your tokens.
app.get('/auth/public_keys', oots.publicKeys())

// Stands for the return from FranceConnect+: the login stays your portal's.
// `identity` carries the claims of the ID Token and the UserInfo, `acr` included.
app.post('/login', express.json(), (req, res) => {
  const id = randomUUID()
  sessions.set(id, { identity: req.body.identity, reference: req.body.reference })
  res.setHeader('Set-Cookie', `session=${id}; HttpOnly; SameSite=Lax; Path=/`)
  res.sendStatus(204)
})

// 2. The token of a session, which your portal's page asks for with the user's cookie.
app.post('/oots/token', oots.tokenRoute(session))

// 3. The evidence, pushed by OOTS-France and verified before the function is
// called.
app.post('/oots/document', deliveryLimit, oots.delivery(async ({ reference, exchange, conversation, format, content }) => {
  attach(reference, { exchange, conversation, format, digest: digestOf(content) })
}))

// 4. The submission of the case: the form of the page, sent as
// `multipart/form-data` and read by the `Response` of Node, with no other
// library. Each card adds its own `oots_exchange`, which carries its exchanges
// separated by a space. OOTS-France holds each evidence twenty-four hours,
// delivered or not: the server reads every state again and checks each
// exchange is one of the session's case before anything is retrieved, then
// retrieves the evidence when the state carries `heldUntil` and the delivery
// route did not receive it — no delivery address registered, or the delivery
// failed.
// The session is checked before the form, up to 20 MB, is read.
const signedIn = (req, res, next) => (session(req) ? next() : res.sendStatus(401))

app.post('/case', signedIn, express.raw({ type: 'multipart/form-data', limit: '20mb' }), async (req, res) => {
  const current = session(req)
  // A body in any other type would read as an empty form, without `oots_exchange`.
  if (!req.is('multipart/form-data')) return res.status(400).json({ code: 'unreadable_body' })
  const form = await new Response(req.body, { headers: { 'Content-Type': req.get('Content-Type') } }).formData()
    .catch((error) => { console.warn('dossier refusé, formulaire illisible :', error.message); return null })
  if (!form) return res.status(400).json({ code: 'unreadable_body' })
  const text = (value) => typeof value === 'string' && value !== ''
  const exchanges = form.getAll('oots_exchange').filter(text).flatMap((value) => value.split(' ')).filter(text)

  try {
    const states = []
    for (const exchange of exchanges) {
      const state = await oots.state(exchange)
      if (state.reference !== current.reference) return res.sendStatus(403)
      states.push({ exchange, state })
    }

    for (const { exchange, state } of states) {
      if (!state.heldUntil || received(current.reference, exchange)) continue

      const { format, content } = await oots.retrieve(exchange)
      attach(current.reference, { exchange, conversation: state.conversation, format, digest: digestOf(content) })
    }
  } catch (error) {
    if (error instanceof OotsError && error.code === 'unknown_exchange') return res.sendStatus(403)
    console.error('récupération du justificatif impossible :', error)
    return res.sendStatus(502)
  }
  res.json(cases.get(current.reference) ?? [])
})

// The state of an exchange, read by the server under its own call token, and
// only for the session's case.
app.get('/exchanges/:exchange', async (req, res) => {
  const current = session(req)
  if (!current) return res.sendStatus(401)

  let state
  try {
    state = await oots.state(req.params.exchange)
  } catch (error) {
    if (error instanceof OotsError && error.code === 'unknown_exchange') return res.sendStatus(403)
    console.error("lecture de l'état impossible :", error)
    return res.sendStatus(502)
  }
  if (state.reference !== current.reference) return res.sendStatus(403)
  res.json(state)
})

// What the server received or retrieved for the session's case.
app.get('/case', (req, res) => {
  const current = session(req)
  if (!current) return res.sendStatus(401)

  res.json(cases.get(current.reference) ?? [])
})

const server = app.listen(Number(process.env.PORT ?? 4100), () => {
  console.log(`À l'écoute sur le port ${server.address().port}`)
})
