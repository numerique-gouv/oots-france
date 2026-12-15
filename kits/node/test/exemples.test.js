import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { after, before, describe, it } from 'node:test'
import * as jose from 'jose'
import { engendrerCleSignature } from '../src/cle.js'
import { fauxOots, IDENTITE, poster, SIRET } from './aide.js'

// The two example servers, each started as a provider would start it, against
// the fake OOTS-France. The end-to-end scenarios play them against the real
// stack; this proves on a bare runner that they make every gesture the same way.
for (const exemple of ['avec-le-kit', 'sans-le-kit']) {
  describe(`l'exemple ${exemple}`, () => {
    let faux, processus, adresse

    before(async () => {
      faux = await fauxOots({
        clePubliqueDuFournisseur: async () => {
          const { keys } = await (await fetch(`${adresse}/auth/cles_publiques`)).json()
          return jose.importJWK(keys[0], 'ES256')
        },
      })
      // On a port the system hands out, which the example announces.
      processus = spawn(process.execPath, [new URL(`../exemples/${exemple}/serveur.js`, import.meta.url).pathname], {
        env: { PATH: process.env.PATH, PORT: '0', OOTS_FRANCE_URL: faux.adresse, OOTS_SIRET: SIRET,
               OOTS_SIGNING_KEY: JSON.stringify(await engendrerCleSignature()) },
        stdio: ['ignore', 'pipe', 'inherit'],
      })
      const [ligne] = await once(processus.stdout, 'data')
      adresse = `http://127.0.0.1:${String(ligne).match(/port (\d+)/)[1]}`
    })

    after(async () => {
      processus.kill()
      await faux.fermer()
    })

    async function connecter(reference, identite = IDENTITE) {
      const reponse = await fetch(`${adresse}/connexion`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ identite, reference }),
      })
      return { Cookie: reponse.headers.get('set-cookie').split(';')[0] }
    }

    it('génère pour la session un jeton du bénéficiaire que OOTS-France ouvre', async () => {
      const { statut, corps } = await poster(`${adresse}/oots/jeton`, {}, await connecter('DOSSIER-1'))

      assert.equal(statut, 200)
      const { payload } = await faux.ouvrir(corps.jeton)
      assert.equal(payload.nomUsage, 'Dupont')
      assert.equal(payload.niveauGarantie, 'Substantial')
      assert.equal(payload.reference, 'DOSSIER-1')
    })

    it("génère un jeton d'appel pour l'échange du dossier de la session, et refuse celui d'un autre", async () => {
      faux.etats.set('ech-1', { echange: 'ech-1', statut: 'sent', reference: 'DOSSIER-1' })

      const { statut, corps } = await poster(`${adresse}/oots/jeton`, { echange: 'ech-1' }, await connecter('DOSSIER-1'))
      assert.equal(statut, 200)
      assert.equal(jose.decodeJwt(corps.jeton).echange, 'ech-1')

      assert.equal((await poster(`${adresse}/oots/jeton`, { echange: 'ech-1' }, await connecter('DOSSIER-2'))).statut, 403)
      assert.equal((await poster(`${adresse}/oots/jeton`, {})).statut, 401)
    })

    it("lit l'état de l'échange sous un jeton d'appel sans échange", async () => {
      faux.etats.set('ech-2', { echange: 'ech-2', statut: 'delivered', reference: 'DOSSIER-3' })
      faux.jetonsDAppel.length = 0

      const reponse = await fetch(`${adresse}/echanges/ech-2`, { headers: await connecter('DOSSIER-3') })

      assert.equal(reponse.status, 200)
      assert.equal((await reponse.json()).reference, 'DOSSIER-3')
      assert.equal('echange' in faux.jetonsDAppel[0], false)
    })

    it("refuse de générer un jeton sous un acr hors table, sans référence, et pour un échange vide", async () => {
      for (const acr of ['eidas1', 'constructor']) {
        const { statut } = await poster(`${adresse}/oots/jeton`, {}, await connecter('DOSSIER-5', { ...IDENTITE, acr }))
        assert.equal(statut, 403, acr)
      }
      assert.equal((await poster(`${adresse}/oots/jeton`, {}, await connecter(undefined))).corps.code, 'reference_manquante')
      assert.equal((await poster(`${adresse}/oots/jeton`, {}, await connecter('dossier-é'))).corps.code, 'reference_invalide')
      assert.equal((await poster(`${adresse}/oots/jeton`, { echange: '' }, await connecter('DOSSIER-5'))).statut, 400)
    })

    it("refuse l'envoi d'un autre échange, d'une autre conversation, d'une autre clé, ou sans signature", async () => {
      const contenu = Buffer.from('%PDF-1.7 un justificatif')
      const autre = await jose.generateKeyPair('ES256')
      const remettre = (signature, requete = 'echange=ech-4&conversation=conv-4') => fetch(`${adresse}/oots/document?${requete}`, {
        method: 'POST', headers: { 'Content-Type': 'application/pdf', ...(signature && { 'Oots-Signature': signature }) }, body: contenu,
      })
      const signee = await faux.remise({ contenu, echange: 'ech-4', conversation: 'conv-4', reference: 'DOSSIER-6' })

      assert.equal((await remettre(signee, 'echange=ech-5&conversation=conv-4')).status, 401)
      assert.equal((await remettre(signee, 'echange=ech-4&conversation=conv-5')).status, 401)
      assert.equal((await remettre(await faux.remise({ contenu, echange: 'ech-4', conversation: 'conv-4', cle: autre.privateKey }))).status, 401)
      assert.equal((await remettre(undefined)).status, 401)
      assert.equal((await remettre(signee, 'echange=ech-4')).status, 401)
    })

    it("récupère à la soumission du dossier le justificatif qu'OOTS-France garde, pour les seuls échanges du dossier", async () => {
      faux.etats.set('ech-6', { echange: 'ech-6', conversation: 'conv-6', statut: 'delivered', reference: 'DOSSIER-7',
                               documentARetirerAvant: '2026-12-05T10:00:00Z' })
      faux.etats.set('ech-7', { echange: 'ech-7', statut: 'delivered', reference: 'DOSSIER-AUTRE' })
      faux.gardes.set('ech-6', { format: 'application/pdf', contenu: Buffer.from('%PDF-1.7 gardé') })
      const cookie = await connecter('DOSSIER-7')

      assert.equal((await poster(`${adresse}/dossier`, { oots_exchange: 'ech-7' }, cookie)).statut, 403)
      const { statut, corps } = await poster(`${adresse}/dossier`, { oots_exchange: ['ech-6'] }, cookie)

      assert.equal(statut, 200)
      assert.deepEqual(corps.map(({ echange, conversation, format }) => ({ echange, conversation, format })),
        [{ echange: 'ech-6', conversation: 'conv-6', format: 'application/pdf' }])
      assert.equal(faux.retraits.filter((echange) => echange === 'ech-6').length, 1)
      assert.equal((await poster(`${adresse}/dossier`, {}, {})).statut, 401)
    })

    it("ne récupère pas le justificatif que la route d'envoi a reçu, bien que l'état porte documentARetirerAvant", async () => {
      const contenu = Buffer.from('%PDF-1.7 remis')
      const signature = await faux.remise({ contenu, echange: 'ech-11', conversation: 'conv-11', reference: 'DOSSIER-11' })
      const remise = await fetch(`${adresse}/oots/document?echange=ech-11&conversation=conv-11`, {
        method: 'POST', headers: { 'Content-Type': 'application/pdf', 'Oots-Signature': signature }, body: contenu,
      })
      assert.equal(remise.status, 204)
      faux.etats.set('ech-11', { echange: 'ech-11', conversation: 'conv-11', statut: 'delivered', reference: 'DOSSIER-11',
                                documentARetirerAvant: '2026-12-05T10:00:00Z' })
      faux.gardes.set('ech-11', { format: 'application/pdf', contenu })

      const { statut, corps } = await poster(`${adresse}/dossier`, { oots_exchange: ['ech-11'] }, await connecter('DOSSIER-11'))

      assert.equal(statut, 200)
      assert.deepEqual(corps.map(({ echange }) => echange), ['ech-11'])
      assert.equal(faux.retraits.includes('ech-11'), false)
    })

    it("reçoit l'envoi signé, et refuse celui dont le corps a changé", async () => {
      const contenu = Buffer.from('%PDF-1.7 un justificatif')
      const signature = await faux.remise({ contenu, echange: 'ech-3', conversation: 'conv-3', reference: 'DOSSIER-4' })
      const remettre = (corps) => fetch(`${adresse}/oots/document?echange=ech-3&conversation=conv-3`, {
        method: 'POST', headers: { 'Content-Type': 'application/pdf', 'Oots-Signature': signature }, body: corps,
      })

      assert.equal((await remettre(Buffer.from('%PDF-1.7 un autre'))).status, 401)
      assert.equal((await remettre(contenu)).status, 204)

      const dossier = await (await fetch(`${adresse}/dossier`, { headers: await connecter('DOSSIER-4') })).json()
      assert.deepEqual(dossier.map(({ echange, format }) => ({ echange, format })), [{ echange: 'ech-3', format: 'application/pdf' }])
    })
  })
}
