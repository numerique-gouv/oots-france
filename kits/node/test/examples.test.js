import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { after, before, describe, it } from 'node:test'
import * as jose from 'jose'
import { generateSigningKey } from '../src/key.js'
import { fakeOots, IDENTITY, post, SIRET, submit } from './helpers.js'

// The two example servers, each started as a provider would start it, against
// the fake OOTS-France. The end-to-end scenarios play them against the real
// stack; this proves on a bare runner that they make every gesture the same way.
for (const example of ['with-the-kit', 'without-the-kit']) {
  describe(`l'exemple ${example}`, () => {
    let fake, child, url

    before(async () => {
      fake = await fakeOots({
        providerPublicKey: async () => {
          const { keys } = await (await fetch(`${url}/auth/public_keys`)).json()
          return jose.importJWK(keys[0], 'ES256')
        },
      })
      // On a port the system hands out, which the example announces.
      child = spawn(process.execPath, [new URL(`../examples/${example}/server.js`, import.meta.url).pathname], {
        env: { PATH: process.env.PATH, PORT: '0', OOTS_FRANCE_URL: fake.url, OOTS_SIRET: SIRET,
               OOTS_SIGNING_KEY: JSON.stringify(await generateSigningKey()) },
        stdio: ['ignore', 'pipe', 'inherit'],
      })
      const [line] = await once(child.stdout, 'data')
      url = `http://127.0.0.1:${String(line).match(/port (\d+)/)[1]}`
    })

    after(async () => {
      child.kill()
      await fake.close()
    })

    async function logIn(reference, identity = IDENTITY) {
      const response = await fetch(`${url}/login`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ identity, reference }),
      })
      return { Cookie: response.headers.get('set-cookie').split(';')[0] }
    }

    it('génère pour la session un jeton du bénéficiaire que OOTS-France ouvre', async () => {
      const { status, body } = await post(`${url}/oots/token`, {}, await logIn('CASE-1'))

      assert.equal(status, 200)
      const { payload } = await fake.open(body.token)
      assert.equal(payload.familyName, 'Dupont')
      assert.equal(payload.levelOfAssurance, 'Substantial')
      assert.equal(payload.reference, 'CASE-1')
    })

    it("génère un jeton d'appel pour l'échange du dossier de la session, et refuse celui d'un autre", async () => {
      fake.states.set('ech-1', { exchange: 'ech-1', status: 'sent', reference: 'CASE-1' })

      const { status, body } = await post(`${url}/oots/token`, { exchange: 'ech-1' }, await logIn('CASE-1'))
      assert.equal(status, 200)
      assert.equal(jose.decodeJwt(body.token).exchange, 'ech-1')

      assert.equal((await post(`${url}/oots/token`, { exchange: 'ech-1' }, await logIn('CASE-2'))).status, 403)
      assert.equal((await post(`${url}/oots/token`, {})).status, 401)
    })

    it("lit l'état de l'échange sous un jeton d'appel sans échange", async () => {
      fake.states.set('ech-2', { exchange: 'ech-2', status: 'delivered', reference: 'CASE-3' })
      fake.callTokens.length = 0

      const response = await fetch(`${url}/exchanges/ech-2`, { headers: await logIn('CASE-3') })

      assert.equal(response.status, 200)
      assert.equal((await response.json()).reference, 'CASE-3')
      assert.equal('exchange' in fake.callTokens[0], false)
    })

    it("refuse de générer un jeton sous un acr hors table, sans référence, et pour un échange vide", async () => {
      for (const acr of ['eidas1', 'constructor']) {
        const { status } = await post(`${url}/oots/token`, {}, await logIn('CASE-5', { ...IDENTITY, acr }))
        assert.equal(status, 403, acr)
      }
      assert.equal((await post(`${url}/oots/token`, {}, await logIn(undefined))).body.code, 'missing_reference')
      assert.equal((await post(`${url}/oots/token`, {}, await logIn('case-é'))).body.code, 'invalid_reference')
      assert.equal((await post(`${url}/oots/token`, { exchange: '' }, await logIn('CASE-5'))).status, 400)
    })

    it("refuse l'envoi d'un autre échange, d'une autre conversation, d'une autre clé, ou sans signature", async () => {
      const content = Buffer.from('%PDF-1.7 un justificatif')
      const other = await jose.generateKeyPair('ES256')
      const deliver = (signature, query = 'exchange=ech-4&conversation=conv-4') => fetch(`${url}/oots/document?${query}`, {
        method: 'POST', headers: { 'Content-Type': 'application/pdf', ...(signature && { 'Oots-Signature': signature }) }, body: content,
      })
      const signed = await fake.delivery({ content, exchange: 'ech-4', conversation: 'conv-4', reference: 'CASE-6' })

      assert.equal((await deliver(signed, 'exchange=ech-5&conversation=conv-4')).status, 401)
      assert.equal((await deliver(signed, 'exchange=ech-4&conversation=conv-5')).status, 401)
      assert.equal((await deliver(await fake.delivery({ content, exchange: 'ech-4', conversation: 'conv-4', key: other.privateKey }))).status, 401)
      assert.equal((await deliver(undefined)).status, 401)
      assert.equal((await deliver(signed, 'exchange=ech-4')).status, 401)
    })

    it("récupère à la soumission du dossier le justificatif qu'OOTS-France garde, pour les seuls échanges du dossier", async () => {
      fake.states.set('ech-6', { exchange: 'ech-6', conversation: 'conv-6', status: 'delivered', reference: 'CASE-7',
                                 heldUntil: '2026-12-05T10:00:00Z' })
      fake.states.set('ech-7', { exchange: 'ech-7', status: 'delivered', reference: 'CASE-OTHER' })
      fake.held.set('ech-6', { format: 'application/pdf', content: Buffer.from('%PDF-1.7 gardé') })
      const cookie = await logIn('CASE-7')

      assert.equal((await submit(`${url}/case`, ['ech-7'], cookie)).status, 403)
      const { status, body } = await submit(`${url}/case`, ['ech-6'], cookie)

      assert.equal(status, 200)
      assert.deepEqual(body.map(({ exchange, conversation, format }) => ({ exchange, conversation, format })),
        [{ exchange: 'ech-6', conversation: 'conv-6', format: 'application/pdf' }])
      assert.equal(fake.retrievals.filter((exchange) => exchange === 'ech-6').length, 1)
      assert.equal((await submit(`${url}/case`, [])).status, 401)
    })

    it("ne récupère pas le justificatif que la route d'envoi a reçu, bien que l'état porte heldUntil", async () => {
      const content = Buffer.from('%PDF-1.7 remis')
      const signature = await fake.delivery({ content, exchange: 'ech-11', conversation: 'conv-11', reference: 'CASE-11' })
      const delivered = await fetch(`${url}/oots/document?exchange=ech-11&conversation=conv-11`, {
        method: 'POST', headers: { 'Content-Type': 'application/pdf', 'Oots-Signature': signature }, body: content,
      })
      assert.equal(delivered.status, 204)
      fake.states.set('ech-11', { exchange: 'ech-11', conversation: 'conv-11', status: 'delivered', reference: 'CASE-11',
                                  heldUntil: '2026-12-05T10:00:00Z' })
      fake.held.set('ech-11', { format: 'application/pdf', content })

      const { status, body } = await submit(`${url}/case`, ['ech-11'], await logIn('CASE-11'))

      assert.equal(status, 200)
      assert.deepEqual(body.map(({ exchange }) => exchange), ['ech-11'])
      assert.equal(fake.retrievals.includes('ech-11'), false)
    })

    function holdTwo(reference, first, second) {
      for (const exchange of [first, second]) {
        fake.states.set(exchange, { exchange, conversation: `conv-${exchange}`, status: 'delivered', reference,
                                    heldUntil: '2026-12-05T10:00:00Z' })
        fake.held.set(exchange, { format: 'application/pdf', content: Buffer.from(`%PDF-1.7 ${exchange}`) })
      }
    }
    const calls = (exchange) => fake.requests.filter((request) => request.path.startsWith(`/api/v1/evidence_requests/${exchange}`))
    const oneReadOneRetrieval = (exchange) => [
      { method: 'GET', path: `/api/v1/evidence_requests/${exchange}` },
      { method: 'GET', path: `/api/v1/evidence_requests/${exchange}/document` },
    ]

    it("récupère les justificatifs de deux échanges qu'un même champ oots_exchange sépare d'une espace", async () => {
      holdTwo('CASE-20', 'ech-20', 'ech-21')

      const { status, body } = await submit(`${url}/case`, ['', 'ech-20  ech-21 '], await logIn('CASE-20'))

      assert.equal(status, 200)
      assert.deepEqual(body.map(({ exchange }) => exchange), ['ech-20', 'ech-21'])
      for (const exchange of ['ech-20', 'ech-21']) assert.deepEqual(calls(exchange), oneReadOneRetrieval(exchange))
      assert.equal(fake.requests.some(({ path }) => path === '/api/v1/evidence_requests/'), false)
    })

    it('récupère les justificatifs de deux champs oots_exchange, un par carte', async () => {
      holdTwo('CASE-22', 'ech-22', 'ech-23')

      const { status, body } = await submit(`${url}/case`, ['ech-22', 'ech-23'], await logIn('CASE-22'))

      assert.equal(status, 200)
      assert.deepEqual(body.map(({ exchange }) => exchange), ['ech-22', 'ech-23'])
      for (const exchange of ['ech-22', 'ech-23']) assert.deepEqual(calls(exchange), oneReadOneRetrieval(exchange))
    })

    it("refuse le dossier qui nomme l'échange d'un autre dossier, quel que soit l'ordre, sans rien récupérer", async () => {
      holdTwo('CASE-24', 'ech-24', 'ech-25')
      fake.states.set('ech-25', { ...fake.states.get('ech-25'), reference: 'CASE-OTHER' })
      const cookie = await logIn('CASE-24')

      assert.equal((await submit(`${url}/case`, ['ech-24 ech-25'], cookie)).status, 403)
      assert.equal((await submit(`${url}/case`, ['ech-25', 'ech-24'], cookie)).status, 403)
      assert.equal(fake.retrievals.some((exchange) => ['ech-24', 'ech-25'].includes(exchange)), false)
    })

    it("répond 200 sans rien demander à OOTS-France quand le formulaire n'a pas de oots_exchange", async () => {
      const cookie = await logIn('CASE-26')
      fake.requests.length = 0

      const { status, body } = await submit(`${url}/case`, [], cookie)

      assert.equal(status, 200)
      assert.deepEqual(body, [])
      assert.deepEqual(fake.requests, [])
    })

    it('vérifie la session avant de lire le formulaire', async () => {
      const response = await fetch(`${url}/case`, {
        method: 'POST', headers: { 'Content-Type': 'multipart/form-data; boundary=b' }, body: '--b\r\ntronqué',
      })

      assert.equal(response.status, 401)
    })

    it("refuse le dossier qui nomme un échange qu'OOTS-France ne connaît pas, sans rien récupérer", async () => {
      holdTwo('CASE-28', 'ech-28', 'ech-29')
      fake.states.delete('ech-29')

      assert.equal((await submit(`${url}/case`, ['ech-28 ech-29'], await logIn('CASE-28'))).status, 403)
      assert.equal(fake.retrievals.includes('ech-28'), false)
    })

    it("refuse un dossier qui n'arrive pas en formulaire, ou dont le formulaire ne se lit pas", async () => {
      const cookie = await logIn('CASE-27')
      const broken = await fetch(`${url}/case`, {
        method: 'POST', headers: { ...cookie, 'Content-Type': 'multipart/form-data; boundary=b' }, body: '--b\r\ntronqué',
      })

      assert.deepEqual(await post(`${url}/case`, { oots_exchange: 'ech-6' }, cookie), { status: 400, body: { code: 'unreadable_body' } })
      const urlencoded = await fetch(`${url}/case`, { method: 'POST', headers: cookie, body: new URLSearchParams({ oots_exchange: 'ech-6' }) })
      assert.equal(urlencoded.status, 400)
      assert.deepEqual({ status: broken.status, body: await broken.json() }, { status: 400, body: { code: 'unreadable_body' } })
    })

    it("reçoit l'envoi signé, et refuse celui dont le corps a changé", async () => {
      const content = Buffer.from('%PDF-1.7 un justificatif')
      const signature = await fake.delivery({ content, exchange: 'ech-3', conversation: 'conv-3', reference: 'CASE-4' })
      const deliver = (body) => fetch(`${url}/oots/document?exchange=ech-3&conversation=conv-3`, {
        method: 'POST', headers: { 'Content-Type': 'application/pdf', 'Oots-Signature': signature }, body,
      })

      assert.equal((await deliver(Buffer.from('%PDF-1.7 un autre'))).status, 401)
      assert.equal((await deliver(content)).status, 204)

      const pieces = await (await fetch(`${url}/case`, { headers: await logIn('CASE-4') })).json()
      assert.deepEqual(pieces.map(({ exchange, format }) => ({ exchange, format })), [{ exchange: 'ech-3', format: 'application/pdf' }])
    })
  })
}
