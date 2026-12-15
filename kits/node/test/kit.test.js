import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { after, before, beforeEach, describe, it, mock } from 'node:test'
import express from 'express'
import * as jose from 'jose'
import { OotsError, ootsFrance } from '@oots-france/server'
import { testKey, start, fakeOots, IDENTITY, post, SIRET } from './helpers.js'

describe('le paquet', () => {
  it('se nomme @oots-france/server, a pour commande oots-france, et exporte ootsFrance', () => {
    const manifest = JSON.parse(readFileSync(new URL('../package.json', import.meta.url)))

    assert.equal(manifest.name, '@oots-france/server')
    assert.deepEqual(Object.keys(manifest.bin), ['oots-france'])
    assert.deepEqual(Object.keys(manifest.dependencies), ['jose'])
    assert.equal(typeof ootsFrance, 'function')
  })

  it("rend une instance qui porte publicKeys, tokenRoute, delivery, state et retrieve", async () => {
    const { jwk } = await testKey()
    const oots = ootsFrance({ url: 'https://oots.example', siret: SIRET, signingKey: JSON.stringify(jwk) })

    for (const method of ['publicKeys', 'tokenRoute', 'delivery', 'state', 'retrieve']) assert.equal(typeof oots[method], 'function')
  })

  it("refuse dès sa construction une clé qui n'est pas une clé P-256 privée", async () => {
    const { jwk } = await testKey()
    const { d: _d, ...publicJwk } = jwk

    assert.throws(() => ootsFrance({ url: 'https://oots.example', siret: SIRET, signingKey: publicJwk }), TypeError)
    assert.throws(() => ootsFrance({ url: 'https://oots.example', siret: SIRET, signingKey: 'pas du json' }), TypeError)
    assert.throws(() => ootsFrance({ url: 'https://oots.example', siret: SIRET, signingKey: { ...jwk, x: 'AAAA', y: 'AAAA' } }), TypeError)
  })

  it('refuse dès sa construction une adresse ou un SIRET mal formés, et des gestionnaires mal configurés', async () => {
    const { jwk } = await testKey()
    const build = (url, siret) => () => ootsFrance({ url, siret, signingKey: jwk })

    for (const url of [undefined, 'oots.example', 'ftp://oots.example', 'https://u:p@oots.example', 'https://oots.example?x=1']) {
      assert.throws(build(url, SIRET), TypeError, String(url))
    }
    for (const siret of [undefined, '123 456 789 00017', '1234567890001']) assert.throws(build('https://oots.example', siret), TypeError)

    const oots = ootsFrance({ url: 'https://oots.example/', siret: SIRET, signingKey: jwk })
    assert.throws(() => oots.tokenRoute('pas une fonction'), TypeError)
    assert.throws(() => oots.delivery(async () => {}, { limit: Number.NaN }), TypeError)
  })
})

describe('le kit, contre OOTS-France', () => {
  let key, fake, oots, server, session

  before(async () => {
    key = await testKey()
    fake = await fakeOots({ providerPublicKey: async () => key.publicKey })
    oots = ootsFrance({ url: `${fake.url}/`, siret: SIRET, signingKey: key.jwk })
    const routes = {
      '/auth/public_keys': oots.publicKeys(),
      '/oots/token': oots.tokenRoute(() => session),
      '/oots/document': oots.delivery(async (delivered) => { routes.received.push(delivered) }),
      received: [],
    }
    server = await start((req, res) => routes[new URL(req.url, 'http://x').pathname](req, res))
    server.received = routes.received
  })

  after(async () => {
    await server.close()
    await fake.close()
  })

  beforeEach(() => {
    session = { identity: { ...IDENTITY }, reference: 'CASE-42' }
    fake.states.clear()
    fake.callTokens.length = 0
    fake.refusal = null
    fake.rawBody = undefined
    fake.requests.length = 0
    fake.keySetStatus = 200
    server.received.length = 0
  })

  describe('publicKeys', () => {
    it("publie la clé publique sous un kid qui est son empreinte, sans sa partie privée", async () => {
      const { keys } = await (await fetch(`${server.url}/auth/public_keys`)).json()

      assert.equal(keys.length, 1)
      assert.deepEqual(Object.keys(keys[0]).sort(), ['alg', 'crv', 'kid', 'kty', 'use', 'x', 'y'])
      assert.equal(keys[0].use, 'sig')
      assert.equal(keys[0].kid, await jose.calculateJwkThumbprint(keys[0]))
    })
  })

  describe('tokenRoute, pour une session sans échange', () => {
    it('rend un jeton du bénéficiaire, chiffré pour la clé enc même quand la clé sig la précède', async () => {
      assert.equal(fake.keySet.keys[0].use, 'sig')

      const { status, body } = await post(`${server.url}/oots/token`, {})
      assert.equal(status, 200)

      const { payload, protectedHeader, jweHeader } = await fake.open(body.token)
      assert.deepEqual(jweHeader, { alg: 'RSA-OAEP-256', enc: 'A256GCM' })
      assert.equal(protectedHeader.alg, 'ES256')
      const { keys } = await (await fetch(`${server.url}/auth/public_keys`)).json()
      assert.equal(protectedHeader.kid, keys[0].kid)
      assert.equal(payload.iss, SIRET)
      assert.equal(payload.aud, fake.url)
      assert.match(payload.jti, /^[0-9a-f-]{36}$/)
      const remaining = payload.exp - Date.now() / 1000
      assert.ok(remaining > 60 && remaining <= 5 * 60)
    })

    it('traduit les claims de FranceConnect+ en ceux du contrat', async () => {
      const { body } = await post(`${server.url}/oots/token`, {})
      const { payload } = await fake.open(body.token)

      assert.deepEqual(
        { levelOfAssurance: payload.levelOfAssurance, familyName: payload.familyName, givenName: payload.givenName,
          dateOfBirth: payload.dateOfBirth, gender: payload.gender, placeOfBirth: payload.placeOfBirth,
          reference: payload.reference },
        { levelOfAssurance: 'Substantial', familyName: 'Dupont', givenName: 'Sophie', dateOfBirth: '1965-11-25',
          gender: 'female', placeOfBirth: '44109', reference: 'CASE-42' },
      )
    })

    it("n'écrit pas placeOfBirth quand FranceConnect+ ne l'a pas rendu", async () => {
      delete session.identity.birthplace
      const { body } = await post(`${server.url}/oots/token`, {})
      const { payload } = await fake.open(body.token)

      assert.equal('placeOfBirth' in payload, false)
    })

    it("n'écrit ni gender ni placeOfBirth que FranceConnect+ a rendus vides", async () => {
      session.identity.gender = ''
      session.identity.birthplace = '  '
      const { body } = await post(`${server.url}/oots/token`, {})
      const { payload } = await fake.open(body.token)

      assert.equal('gender' in payload, false)
      assert.equal('placeOfBirth' in payload, false)
    })

    it("ne lit le jeu de clés d'OOTS-France qu'une fois pour plusieurs jetons", async () => {
      const isolated = ootsFrance({ url: fake.url, siret: SIRET, signingKey: key.jwk })
      const local = await start(isolated.tokenRoute(() => session))
      try {
        await Promise.all([post(local.url, {}), post(local.url, {}), post(local.url, {})])

        assert.equal(fake.requests.filter((request) => request.path === '/auth/public_keys').length, 1)
      } finally {
        await local.close()
      }
    })

    it('lit le corps que express.json a déjà analysé', async () => {
      const app = express()
      app.post('/', express.json(), oots.tokenRoute(() => session))
      const local = await start(app)
      try {
        assert.equal((await post(local.url, {})).status, 200)
      } finally {
        await local.close()
      }
    })

    it("écrit High sous eidas3", async () => {
      session.identity.acr = 'eidas3'
      const { body } = await post(`${server.url}/oots/token`, {})

      assert.equal((await fake.open(body.token)).payload.levelOfAssurance, 'High')
    })

    it('refuse de générer un jeton sous eidas1', async () => {
      session.identity.acr = 'eidas1'

      assert.deepEqual(await post(`${server.url}/oots/token`, {}), { status: 403, body: { code: 'level_not_attested' } })
    })

    it('refuse de générer un jeton sans référence de dossier', async () => {
      delete session.reference

      assert.deepEqual(await post(`${server.url}/oots/token`, {}), { status: 500, body: { code: 'missing_reference' } })
    })

    it('répond 401 sans session', async () => {
      session = undefined

      assert.deepEqual(await post(`${server.url}/oots/token`, {}), { status: 401, body: { code: 'no_session' } })
    })

    it('répond 400 à un corps illisible', async () => {
      assert.deepEqual(await post(`${server.url}/oots/token`, '{pas du json'), { status: 400, body: { code: 'unreadable_body' } })
      for (const body of [{ exchange: 42 }, '[]', 'null', { exchange: '' }, { exchange: null }]) {
        assert.deepEqual(await post(`${server.url}/oots/token`, body), { status: 400, body: { code: 'unreadable_body' } }, JSON.stringify(body))
      }
    })

    it('génère un jeton neuf à chaque appel', async () => {
      const first = await fake.open((await post(`${server.url}/oots/token`, {})).body.token)
      const second = await fake.open((await post(`${server.url}/oots/token`, {})).body.token)

      assert.notEqual(first.payload.jti, second.payload.jti)
    })
  })

  describe('tokenRoute, pour un échange', () => {
    it("rend un jeton d'appel restreint à l'échange du dossier de la session", async () => {
      fake.states.set('ech-1', { exchange: 'ech-1', status: 'sent', reference: 'CASE-42' })

      const { status, body } = await post(`${server.url}/oots/token`, { exchange: 'ech-1' })
      assert.equal(status, 200)

      const { payload } = await jose.jwtVerify(body.token, key.publicKey, { audience: fake.url, issuer: SIRET })
      assert.equal(payload.exchange, 'ech-1')
      assert.equal('jti' in payload, false)
      assert.equal('exchange' in fake.callTokens[0], false)
    })

    it("refuse l'échange d'un autre dossier, et ne génère aucun jeton", async () => {
      fake.states.set('ech-1', { exchange: 'ech-1', status: 'sent', reference: 'CASE-7' })

      assert.deepEqual(await post(`${server.url}/oots/token`, { exchange: 'ech-1' }),
        { status: 403, body: { code: 'foreign_exchange' } })
    })

    it("refuse un échange qu'OOTS-France ne rend pas", async () => {
      assert.equal((await post(`${server.url}/oots/token`, { exchange: 'inconnu' })).status, 403)
    })

    it("répond 502 quand l'état ne se lit pas", async () => {
      fake.refusal = { status: 501, code: 'service_closed' }

      assert.equal((await post(`${server.url}/oots/token`, { exchange: 'ech-1' })).status, 502)
    })

    it("refuse une session sans référence, même pour un échange sans référence", async () => {
      fake.states.set('ech-1', { exchange: 'ech-1', status: 'sent' })
      delete session.reference

      assert.equal((await post(`${server.url}/oots/token`, { exchange: 'ech-1' })).status, 500)
    })
  })

  describe('tokenRoute, refus de générer', () => {
    beforeEach(() => { mock.method(console, 'error', () => {}) })
    after(() => mock.restoreAll())

    for (const acr of ['constructor', '__proto__', 'eidas4', 2, undefined]) {
      it(`refuse un acr ${String(acr)} qui n'est pas un niveau attesté`, async () => {
        session.identity.acr = acr

        assert.deepEqual(await post(`${server.url}/oots/token`, {}), { status: 403, body: { code: 'level_not_attested' } })
      })
    }

    for (const reference of ['x'.repeat(129), 'case-é', 'ligne\ncoupée', 42]) {
      it(`refuse la référence ${JSON.stringify(reference).slice(0, 20)}, hors de la forme du contrat`, async () => {
        session.reference = reference

        assert.deepEqual(await post(`${server.url}/oots/token`, {}), { status: 500, body: { code: 'invalid_reference' } })
      })
    }

    for (const [name, alter] of [
      ['sans family_name', (identity) => { delete identity.family_name }],
      ['avec un given_name vide', (identity) => { identity.given_name = '' }],
      ['sans birthdate', (identity) => { delete identity.birthdate }],
      ['avec un gender qui n\'est pas une chaîne', (identity) => { identity.gender = 1 }],
    ]) {
      it(`refuse une identité ${name}`, async () => {
        alter(session.identity)

        assert.deepEqual(await post(`${server.url}/oots/token`, {}), { status: 500, body: { code: 'incomplete_identity' } })
      })
    }

    it('refuse une session sans identité', async () => {
      delete session.identity

      assert.deepEqual(await post(`${server.url}/oots/token`, {}), { status: 500, body: { code: 'missing_identity' } })
    })

    it('répond 413 à un corps trop long', async () => {
      assert.deepEqual(await post(`${server.url}/oots/token`, { exchange: 'x'.repeat(17 * 1024) }), { status: 413, body: { code: 'body_too_long' } })
    })

    it("répond 502 quand le jeu de clés d'OOTS-France ne se lit pas, sans générer de jeton", async () => {
      fake.keySetStatus = 500
      const isolated = ootsFrance({ url: fake.url, siret: SIRET, signingKey: key.jwk })
      const local = await start(isolated.tokenRoute(() => session))
      try {
        assert.deepEqual(await post(local.url, {}), { status: 502, body: { code: 'oots_keys_unusable' } })
      } finally {
        await local.close()
      }
    })
  })

  describe('tokenRoute, pour un échange, ce qui n\'est pas un échange étranger', () => {
    beforeEach(() => { mock.method(console, 'error', () => {}) })
    after(() => mock.restoreAll())

    it("répond 502 à un 404 qui n'est pas unknown_exchange", async () => {
      fake.refusal = { status: 404 }

      assert.deepEqual(await post(`${server.url}/oots/token`, { exchange: 'ech-1' }), { status: 502, body: { code: 'unreadable_state' } })
    })

    it("répond 502 à un état qui n'est pas du JSON", async () => {
      fake.rawBody = '<html>'

      assert.deepEqual(await post(`${server.url}/oots/token`, { exchange: 'ech-1' }), { status: 502, body: { code: 'unreadable_state' } })
    })

    it("encode l'identifiant de l'échange dans l'adresse qu'il lit", async () => {
      await post(`${server.url}/oots/token`, { exchange: '../auth/x' })

      assert.ok(fake.requests.some((request) => request.path === '/api/v1/evidence_requests/..%2Fauth%2Fx'))
    })
  })

  describe('state', () => {
    it("lit l'état sous un jeton d'appel sans claim exchange", async () => {
      fake.states.set('ech-1', { exchange: 'ech-1', status: 'delivered', reference: 'CASE-42' })

      assert.deepEqual(await oots.state('ech-1'), { exchange: 'ech-1', status: 'delivered', reference: 'CASE-42' })
      assert.equal(fake.callTokens.length, 1)
      assert.equal('exchange' in fake.callTokens[0], false)
    })

    it('lève une OotsError qui porte le statut et le code du refus', async () => {
      await assert.rejects(oots.state('inconnu'), (error) => error instanceof OotsError &&
        error.status === 404 && error.code === 'unknown_exchange')
    })
  })

  describe('retrieve', () => {
    it("rend le format et le contenu du justificatif gardé, sous un jeton d'appel sans claim exchange", async () => {
      fake.held.set('ech-7', { format: 'application/pdf', content: Buffer.from('%PDF-1.7 gardé') })
      fake.callTokens.length = 0

      const { format, content } = await oots.retrieve('ech-7')

      assert.equal(format, 'application/pdf')
      assert.deepEqual(content, Buffer.from('%PDF-1.7 gardé'))
      assert.equal('exchange' in fake.callTokens[0], false)
    })

    it('rend le justificatif à une seconde récupération avant le terme', async () => {
      fake.held.set('ech-8', { format: 'application/pdf', content: Buffer.from('%PDF') })
      await oots.retrieve('ech-8')

      assert.deepEqual((await oots.retrieve('ech-8')).content, Buffer.from('%PDF'))
    })

    it('lève une OotsError evidence_erased passé le terme', async () => {
      fake.held.set('ech-10', { format: 'application/pdf', content: Buffer.from('%PDF') })
      fake.erased.add('ech-10')

      await assert.rejects(oots.retrieve('ech-10'), (error) => error instanceof OotsError &&
        error.status === 410 && error.code === 'evidence_erased')
    })

    it("lève une OotsError evidence_not_held pour un échange qui n'en garde pas", async () => {
      fake.states.set('ech-9', { exchange: 'ech-9', status: 'delivered' })

      await assert.rejects(oots.retrieve('ech-9'), (error) => error instanceof OotsError &&
        error.status === 404 && error.code === 'evidence_not_held')
    })
  })

  describe('delivery', () => {
    const content = Buffer.from('%PDF-1.7 un justificatif')

    async function deliver({ exchange = 'ech-1', conversation = 'conv-1', body = content, signature } = {}) {
      const header = signature ?? await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1', reference: 'CASE-42' })
      const response = await fetch(`${server.url}/oots/document?exchange=${exchange}&conversation=${conversation}`, {
        method: 'POST', headers: { 'Content-Type': 'application/pdf', 'Oots-Signature': header }, body,
      })
      return response.status
    }

    it('appelle la fonction du fournisseur pour un envoi intact, puis répond 204', async () => {
      assert.equal(await deliver(), 204)

      assert.deepEqual(server.received, [{ reference: 'CASE-42', exchange: 'ech-1', conversation: 'conv-1',
        format: 'application/pdf', content }])
    })

    it("refuse un envoi dont l'adresse nomme un autre échange que la signature", async () => {
      assert.equal(await deliver({ exchange: 'ech-2' }), 401)
      assert.deepEqual(server.received, [])
    })

    it("refuse un envoi dont l'adresse nomme une autre conversation que la signature", async () => {
      assert.equal(await deliver({ conversation: 'conv-2' }), 401)
      assert.deepEqual(server.received, [])
    })

    it('refuse un envoi dont le corps a changé depuis la signature', async () => {
      assert.equal(await deliver({ body: Buffer.from('%PDF-1.7 un autre') }), 401)
      assert.deepEqual(server.received, [])
    })

    it("refuse un envoi signé d'une autre clé, sous le kid publié", async () => {
      const other = await jose.generateKeyPair('ES256')
      const signature = await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1', key: other.privateKey })

      assert.equal(await deliver({ signature }), 401)
      assert.deepEqual(server.received, [])
    })

    it('refuse un envoi sans signature', async () => {
      const response = await fetch(`${server.url}/oots/document?exchange=ech-1&conversation=conv-1`, { method: 'POST', body: content })

      assert.equal(response.status, 401)
    })

    it("refuse un envoi dont l'adresse ne nomme ni échange ni conversation", async () => {
      const signature = await fake.delivery({ content })
      const response = await fetch(`${server.url}/oots/document`, {
        method: 'POST', headers: { 'Oots-Signature': signature }, body: content,
      })

      assert.equal(response.status, 401)
      assert.deepEqual(server.received, [])
    })

    it("refuse un envoi signé dans un autre algorithme qu'ES256, ou non signé", async () => {
      const payload = new TextEncoder().encode(JSON.stringify({ exchange: 'ech-1', conversation: 'conv-1',
        digest: createHash('sha256').update(content).digest('hex') }))
      const hmac = await new jose.CompactSign(payload).setProtectedHeader({ alg: 'HS256', kid: fake.keySet.keys[0].kid })
        .sign(new TextEncoder().encode('un secret'))
      const unsigned = `${Buffer.from(JSON.stringify({ alg: 'none', kid: fake.keySet.keys[0].kid })).toString('base64url')}.${Buffer.from(payload).toString('base64url')}.`

      assert.equal(await deliver({ signature: hmac }), 401)
      assert.equal(await deliver({ signature: unsigned }), 401)
      assert.deepEqual(server.received, [])
    })

    it('refuse un envoi signé sous le kid de la clé de chiffrement', async () => {
      const signature = await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1', kid: fake.keySet.keys[1].kid })

      assert.equal(await deliver({ signature }), 401)
    })

    // On an instance of its own: a forced reading made by another test within
    // the minute would hold this one back.
    it('accepte aussitôt un envoi signé de la clé qui vient de tourner, sans relire le jeu à chaque kid inconnu', async () => {
      const isolated = ootsFrance({ url: fake.url, siret: SIRET, signingKey: key.jwk })
      const received = []
      const local = await start(isolated.delivery(async (delivered) => { received.push(delivered) }))
      const deliverTo = async (signature) => (await fetch(`${local.url}/?exchange=ech-1&conversation=conv-1`, {
        method: 'POST', headers: { 'Oots-Signature': signature }, body: content,
      })).status
      const readings = () => fake.requests.filter((request) => request.path === '/auth/public_keys').length
      mock.method(console, 'warn', () => {})
      try {
        assert.equal(await deliverTo(await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1' })), 204)
        await fake.rotate()
        assert.equal(await deliverTo(await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1' })), 204)

        const before = readings()
        for (const kid of ['inconnu-1', 'inconnu-2', 'inconnu-3']) {
          assert.equal(await deliverTo(await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1', kid })), 401)
        }
        assert.equal(readings(), before)
        assert.equal(received.length, 2)
      } finally {
        mock.restoreAll()
        await local.close()
      }
    })

    it('répond 413 à un envoi plus long que la limite, sans appeler la fonction', async () => {
      const isolated = ootsFrance({ url: fake.url, siret: SIRET, signingKey: key.jwk })
      const received = []
      const local = await start(isolated.delivery(async (delivered) => { received.push(delivered) }, { limit: 8 }))
      try {
        const signature = await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1' })
        const response = await fetch(`${local.url}/?exchange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: content,
        })

        assert.equal(response.status, 413)
        assert.deepEqual(received, [])
      } finally {
        await local.close()
      }
    })

    it('répond 413 à un envoi par morceaux, qui dépasse la limite sans l\'annoncer', async () => {
      const isolated = ootsFrance({ url: fake.url, siret: SIRET, signingKey: key.jwk })
      const received = []
      const local = await start(isolated.delivery(async (delivered) => { received.push(delivered) }, { limit: 8 }))
      mock.method(console, 'warn', () => {})
      try {
        const signature = await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1' })
        async function* chunks() { yield content.subarray(0, 6); yield content.subarray(6) }
        const response = await fetch(`${local.url}/?exchange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: chunks(), duplex: 'half',
        })

        assert.equal(response.status, 413)
        assert.deepEqual(received, [])
      } finally {
        mock.restoreAll()
        await local.close()
      }
    })

    it("lit le corps que express.raw a déjà lu, et répond 500 derrière express.json", async () => {
      const isolated = ootsFrance({ url: fake.url, siret: SIRET, signingKey: key.jwk })
      const received = []
      const app = express()
      app.post('/raw', express.raw({ type: '*/*' }), isolated.delivery(async (delivered) => { received.push(delivered) }))
      app.post('/json', express.json({ type: '*/*' }), isolated.delivery(async (delivered) => { received.push(delivered) }))
      const local = await start(app)
      mock.method(console, 'error', () => {})
      try {
        const signature = await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1' })
        const deliverTo = async (path, body) => (await fetch(`${local.url}${path}?exchange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature, 'Content-Type': 'application/pdf' }, body,
        })).status

        assert.equal(await deliverTo('/raw', content), 204)
        assert.equal(received.length, 1)
        assert.equal(await deliverTo('/json', '{}'), 500)
      } finally {
        mock.restoreAll()
        await local.close()
      }
    })

    it("répond 503 quand OOTS-France publie une clé de signature que jose n'importe pas, et la route de jeton 502", async () => {
      const isolated = ootsFrance({ url: fake.url, siret: SIRET, signingKey: key.jwk })
      const received = []
      const app = express()
      app.post('/delivery', isolated.delivery(async (delivered) => { received.push(delivered) }))
      app.post('/token', isolated.tokenRoute(() => session))
      const local = await start(app)
      const signature = await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1' })
      const saved = fake.keySet.keys.map((published) => ({ ...published }))
      fake.keySet.keys.forEach((published) => { delete published[published.kty === 'RSA' ? 'n' : 'x'] })
      mock.method(console, 'error', () => {})
      try {
        const response = await fetch(`${local.url}/delivery?exchange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: content,
        })
        assert.equal(response.status, 503)
        assert.deepEqual(received, [])
        assert.deepEqual(await post(`${local.url}/token`, {}), { status: 502, body: { code: 'oots_keys_unusable' } })
      } finally {
        fake.keySet.keys.splice(0, fake.keySet.keys.length, ...saved)
        mock.restoreAll()
        await local.close()
      }
    })

    it("répond 503 tant que le jeu de clés d'OOTS-France ne se lit pas", async () => {
      fake.keySetStatus = 500
      const isolated = ootsFrance({ url: fake.url, siret: SIRET, signingKey: key.jwk })
      const received = []
      const local = await start(isolated.delivery(async (delivered) => { received.push(delivered) }))
      try {
        const signature = await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1' })
        const response = await fetch(`${local.url}/?exchange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: content,
        })

        assert.equal(response.status, 503)
        assert.deepEqual(received, [])
      } finally {
        await local.close()
      }
    })

    it('répond 500 quand la fonction du fournisseur échoue', async () => {
      const isolated = ootsFrance({ url: fake.url, siret: SIRET, signingKey: key.jwk })
      const local = await start(isolated.delivery(async () => { throw new Error('disque plein') }))
      mock.method(console, 'error', () => {})
      try {
        const signature = await fake.delivery({ content, exchange: 'ech-1', conversation: 'conv-1' })
        const response = await fetch(`${local.url}/?exchange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: content,
        })

        assert.equal(response.status, 500)
      } finally {
        mock.restoreAll()
        await local.close()
      }
    })
  })
})
