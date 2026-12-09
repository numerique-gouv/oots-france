import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { after, before, beforeEach, describe, it, mock } from 'node:test'
import express from 'express'
import * as jose from 'jose'
import { ErreurOots, ootsFrance } from '@oots-france/serveur'
import { cleDeTest, demarrer, fauxOots, IDENTITE, poster, SIRET } from './aide.js'

describe('le paquet', () => {
  it('se nomme @oots-france/serveur, a pour commande oots-france, et exporte ootsFrance', () => {
    const manifeste = JSON.parse(readFileSync(new URL('../package.json', import.meta.url)))

    assert.equal(manifeste.name, '@oots-france/serveur')
    assert.deepEqual(Object.keys(manifeste.bin), ['oots-france'])
    assert.deepEqual(Object.keys(manifeste.dependencies), ['jose'])
    assert.equal(typeof ootsFrance, 'function')
  })

  it("rend une instance qui porte clesPubliques, jeton, reception, etat et retirer", async () => {
    const { jwk } = await cleDeTest()
    const oots = ootsFrance({ adresse: 'https://oots.example', siret: SIRET, cleSignature: JSON.stringify(jwk) })

    for (const methode of ['clesPubliques', 'jeton', 'reception', 'etat', 'retirer']) assert.equal(typeof oots[methode], 'function')
  })

  it("refuse dès sa construction une clé qui n'est pas une clé P-256 privée", async () => {
    const { jwk } = await cleDeTest()
    const { d: _d, ...publique } = jwk

    assert.throws(() => ootsFrance({ adresse: 'https://oots.example', siret: SIRET, cleSignature: publique }), TypeError)
    assert.throws(() => ootsFrance({ adresse: 'https://oots.example', siret: SIRET, cleSignature: 'pas du json' }), TypeError)
    assert.throws(() => ootsFrance({ adresse: 'https://oots.example', siret: SIRET, cleSignature: { ...jwk, x: 'AAAA', y: 'AAAA' } }), TypeError)
  })

  it('refuse dès sa construction une adresse ou un SIRET mal formés, et des gestionnaires mal configurés', async () => {
    const { jwk } = await cleDeTest()
    const construire = (adresse, siret) => () => ootsFrance({ adresse, siret, cleSignature: jwk })

    for (const adresse of [undefined, 'oots.example', 'ftp://oots.example', 'https://u:p@oots.example', 'https://oots.example?x=1']) {
      assert.throws(construire(adresse, SIRET), TypeError, String(adresse))
    }
    for (const siret of [undefined, '123 456 789 00017', '1234567890001']) assert.throws(construire('https://oots.example', siret), TypeError)

    const oots = ootsFrance({ adresse: 'https://oots.example/', siret: SIRET, cleSignature: jwk })
    assert.throws(() => oots.jeton('pas une fonction'), TypeError)
    assert.throws(() => oots.reception(async () => {}, { limite: Number.NaN }), TypeError)
  })
})

describe('le kit, contre OOTS-France', () => {
  let cle, faux, oots, serveur, session

  before(async () => {
    cle = await cleDeTest()
    faux = await fauxOots({ clePubliqueDuFournisseur: async () => cle.publique })
    oots = ootsFrance({ adresse: `${faux.adresse}/`, siret: SIRET, cleSignature: cle.jwk })
    const routes = {
      '/auth/cles_publiques': oots.clesPubliques(),
      '/oots/jeton': oots.jeton(() => session),
      '/oots/document': oots.reception(async (remise) => { routes.recues.push(remise) }),
      recues: [],
    }
    serveur = await demarrer((req, res) => routes[new URL(req.url, 'http://x').pathname](req, res))
    serveur.recues = routes.recues
  })

  after(async () => {
    await serveur.fermer()
    await faux.fermer()
  })

  beforeEach(() => {
    session = { identite: { ...IDENTITE }, reference: 'DOSSIER-42' }
    faux.etats.clear()
    faux.jetonsDAppel.length = 0
    faux.refus = null
    faux.corpsBrut = undefined
    faux.requetes.length = 0
    faux.statutDuJeuDeCles = 200
    serveur.recues.length = 0
  })

  describe('clesPubliques', () => {
    it("publie la clé publique sous un kid qui est son empreinte, sans sa partie privée", async () => {
      const { keys } = await (await fetch(`${serveur.adresse}/auth/cles_publiques`)).json()

      assert.equal(keys.length, 1)
      assert.deepEqual(Object.keys(keys[0]).sort(), ['alg', 'crv', 'kid', 'kty', 'use', 'x', 'y'])
      assert.equal(keys[0].use, 'sig')
      assert.equal(keys[0].kid, await jose.calculateJwkThumbprint(keys[0]))
    })
  })

  describe('jeton, pour une session sans échange', () => {
    it('rend un jeton du bénéficiaire, chiffré pour la clé enc même quand la clé sig la précède', async () => {
      assert.equal(faux.jeu.keys[0].use, 'sig')

      const { statut, corps } = await poster(`${serveur.adresse}/oots/jeton`, {})
      assert.equal(statut, 200)

      const { payload, protectedHeader, enTeteJwe } = await faux.ouvrir(corps.jeton)
      assert.deepEqual(enTeteJwe, { alg: 'RSA-OAEP-256', enc: 'A256GCM' })
      assert.equal(protectedHeader.alg, 'ES256')
      const { keys } = await (await fetch(`${serveur.adresse}/auth/cles_publiques`)).json()
      assert.equal(protectedHeader.kid, keys[0].kid)
      assert.equal(payload.iss, SIRET)
      assert.equal(payload.aud, faux.adresse)
      assert.match(payload.jti, /^[0-9a-f-]{36}$/)
      const restant = payload.exp - Date.now() / 1000
      assert.ok(restant > 60 && restant <= 5 * 60)
    })

    it('traduit les claims de FranceConnect+ en ceux du contrat', async () => {
      const { corps } = await poster(`${serveur.adresse}/oots/jeton`, {})
      const { payload } = await faux.ouvrir(corps.jeton)

      assert.deepEqual(
        { niveauGarantie: payload.niveauGarantie, nomUsage: payload.nomUsage, prenom: payload.prenom,
          dateNaissance: payload.dateNaissance, sexe: payload.sexe, lieuNaissance: payload.lieuNaissance,
          reference: payload.reference },
        { niveauGarantie: 'Substantial', nomUsage: 'Dupont', prenom: 'Sophie', dateNaissance: '1965-11-25',
          sexe: 'female', lieuNaissance: '44109', reference: 'DOSSIER-42' },
      )
    })

    it("n'écrit pas lieuNaissance quand FranceConnect+ ne l'a pas rendu", async () => {
      delete session.identite.birthplace
      const { corps } = await poster(`${serveur.adresse}/oots/jeton`, {})
      const { payload } = await faux.ouvrir(corps.jeton)

      assert.equal('lieuNaissance' in payload, false)
    })

    it("n'écrit ni sexe ni lieuNaissance que FranceConnect+ a rendus vides", async () => {
      session.identite.gender = ''
      session.identite.birthplace = '  '
      const { corps } = await poster(`${serveur.adresse}/oots/jeton`, {})
      const { payload } = await faux.ouvrir(corps.jeton)

      assert.equal('sexe' in payload, false)
      assert.equal('lieuNaissance' in payload, false)
    })

    it("ne lit le jeu de clés d'OOTS-France qu'une fois pour plusieurs jetons", async () => {
      const isole = ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: cle.jwk })
      const local = await demarrer(isole.jeton(() => session))
      try {
        await Promise.all([poster(local.adresse, {}), poster(local.adresse, {}), poster(local.adresse, {})])

        assert.equal(faux.requetes.filter((requete) => requete.chemin === '/auth/cles_publiques').length, 1)
      } finally {
        await local.fermer()
      }
    })

    it('lit le corps que express.json a déjà analysé', async () => {
      const app = express()
      app.post('/', express.json(), oots.jeton(() => session))
      const local = await demarrer(app)
      try {
        assert.equal((await poster(local.adresse, {})).statut, 200)
      } finally {
        await local.fermer()
      }
    })

    it("écrit High sous eidas3", async () => {
      session.identite.acr = 'eidas3'
      const { corps } = await poster(`${serveur.adresse}/oots/jeton`, {})

      assert.equal((await faux.ouvrir(corps.jeton)).payload.niveauGarantie, 'High')
    })

    it('refuse de sceller sous eidas1', async () => {
      session.identite.acr = 'eidas1'

      assert.deepEqual(await poster(`${serveur.adresse}/oots/jeton`, {}), { statut: 403, corps: { code: 'niveau_non_atteste' } })
    })

    it('refuse de sceller sans référence de dossier', async () => {
      delete session.reference

      assert.deepEqual(await poster(`${serveur.adresse}/oots/jeton`, {}), { statut: 500, corps: { code: 'reference_manquante' } })
    })

    it('répond 401 sans session', async () => {
      session = undefined

      assert.equal((await poster(`${serveur.adresse}/oots/jeton`, {})).statut, 401)
    })

    it('répond 400 à un corps illisible', async () => {
      assert.equal((await poster(`${serveur.adresse}/oots/jeton`, '{pas du json')).statut, 400)
      for (const corps of [{ echange: 42 }, '[]', 'null', { echange: '' }, { echange: null }]) {
        assert.equal((await poster(`${serveur.adresse}/oots/jeton`, corps)).statut, 400, JSON.stringify(corps))
      }
    })

    it('scelle un jeton neuf à chaque appel', async () => {
      const premier = await faux.ouvrir((await poster(`${serveur.adresse}/oots/jeton`, {})).corps.jeton)
      const second = await faux.ouvrir((await poster(`${serveur.adresse}/oots/jeton`, {})).corps.jeton)

      assert.notEqual(premier.payload.jti, second.payload.jti)
    })
  })

  describe('jeton, pour un échange', () => {
    it("rend un jeton d'appel restreint à l'échange du dossier de la session", async () => {
      faux.etats.set('ech-1', { echange: 'ech-1', statut: 'sent', reference: 'DOSSIER-42' })

      const { statut, corps } = await poster(`${serveur.adresse}/oots/jeton`, { echange: 'ech-1' })
      assert.equal(statut, 200)

      const { payload } = await jose.jwtVerify(corps.jeton, cle.publique, { audience: faux.adresse, issuer: SIRET })
      assert.equal(payload.echange, 'ech-1')
      assert.equal('jti' in payload, false)
      assert.equal('echange' in faux.jetonsDAppel[0], false)
    })

    it("refuse l'échange d'un autre dossier, et ne scelle rien", async () => {
      faux.etats.set('ech-1', { echange: 'ech-1', statut: 'sent', reference: 'DOSSIER-7' })

      assert.deepEqual(await poster(`${serveur.adresse}/oots/jeton`, { echange: 'ech-1' }),
        { statut: 403, corps: { code: 'echange_etranger' } })
    })

    it("refuse un échange qu'OOTS-France ne rend pas", async () => {
      assert.equal((await poster(`${serveur.adresse}/oots/jeton`, { echange: 'inconnu' })).statut, 403)
    })

    it("répond 502 quand l'état ne se lit pas", async () => {
      faux.refus = { statut: 501, code: 'service_ferme' }

      assert.equal((await poster(`${serveur.adresse}/oots/jeton`, { echange: 'ech-1' })).statut, 502)
    })

    it("refuse une session sans référence, même pour un échange sans référence", async () => {
      faux.etats.set('ech-1', { echange: 'ech-1', statut: 'sent' })
      delete session.reference

      assert.equal((await poster(`${serveur.adresse}/oots/jeton`, { echange: 'ech-1' })).statut, 500)
    })
  })

  describe('jeton, refus de sceller', () => {
    beforeEach(() => { mock.method(console, 'error', () => {}) })
    after(() => mock.restoreAll())

    for (const acr of ['constructor', '__proto__', 'eidas4', 2, undefined]) {
      it(`refuse un acr ${String(acr)} qui n'est pas un niveau attesté`, async () => {
        session.identite.acr = acr

        assert.deepEqual(await poster(`${serveur.adresse}/oots/jeton`, {}), { statut: 403, corps: { code: 'niveau_non_atteste' } })
      })
    }

    for (const reference of ['x'.repeat(129), 'dossier-é', 'ligne\ncoupée', 42]) {
      it(`refuse la référence ${JSON.stringify(reference).slice(0, 20)}, hors de la forme du contrat`, async () => {
        session.reference = reference

        assert.deepEqual(await poster(`${serveur.adresse}/oots/jeton`, {}), { statut: 500, corps: { code: 'reference_invalide' } })
      })
    }

    for (const [nom, modifier] of [
      ['sans family_name', (identite) => { delete identite.family_name }],
      ['avec un given_name vide', (identite) => { identite.given_name = '' }],
      ['sans birthdate', (identite) => { delete identite.birthdate }],
      ['avec un gender qui n\'est pas une chaîne', (identite) => { identite.gender = 1 }],
    ]) {
      it(`refuse une identité ${nom}`, async () => {
        modifier(session.identite)

        assert.deepEqual(await poster(`${serveur.adresse}/oots/jeton`, {}), { statut: 500, corps: { code: 'identite_incomplete' } })
      })
    }

    it('refuse une session sans identité', async () => {
      delete session.identite

      assert.deepEqual(await poster(`${serveur.adresse}/oots/jeton`, {}), { statut: 500, corps: { code: 'identite_manquante' } })
    })

    it('répond 413 à un corps trop long', async () => {
      assert.equal((await poster(`${serveur.adresse}/oots/jeton`, { echange: 'x'.repeat(17 * 1024) })).statut, 413)
    })

    it("répond 502 quand le jeu de clés d'OOTS-France ne se lit pas, sans rien sceller", async () => {
      faux.statutDuJeuDeCles = 500
      const isole = ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: cle.jwk })
      const local = await demarrer(isole.jeton(() => session))
      try {
        assert.deepEqual(await poster(local.adresse, {}), { statut: 502, corps: { code: 'cles_oots_inutilisables' } })
      } finally {
        await local.fermer()
      }
    })
  })

  describe('jeton, pour un échange, ce qui n\'est pas un échange étranger', () => {
    beforeEach(() => { mock.method(console, 'error', () => {}) })
    after(() => mock.restoreAll())

    it("répond 502 à un 404 qui n'est pas demande_inconnue", async () => {
      faux.refus = { statut: 404 }

      assert.deepEqual(await poster(`${serveur.adresse}/oots/jeton`, { echange: 'ech-1' }), { statut: 502, corps: { code: 'etat_illisible' } })
    })

    it("répond 502 à un état qui n'est pas du JSON", async () => {
      faux.corpsBrut = '<html>'

      assert.deepEqual(await poster(`${serveur.adresse}/oots/jeton`, { echange: 'ech-1' }), { statut: 502, corps: { code: 'etat_illisible' } })
    })

    it("encode l'identifiant de l'échange dans l'adresse qu'il lit", async () => {
      await poster(`${serveur.adresse}/oots/jeton`, { echange: '../auth/x' })

      assert.ok(faux.requetes.some((requete) => requete.chemin === '/api/v1/demandes/..%2Fauth%2Fx'))
    })
  })

  describe('etat', () => {
    it("lit l'état sous un jeton d'appel sans claim echange", async () => {
      faux.etats.set('ech-1', { echange: 'ech-1', statut: 'delivered', reference: 'DOSSIER-42' })

      assert.deepEqual(await oots.etat('ech-1'), { echange: 'ech-1', statut: 'delivered', reference: 'DOSSIER-42' })
      assert.equal(faux.jetonsDAppel.length, 1)
      assert.equal('echange' in faux.jetonsDAppel[0], false)
    })

    it('lève une ErreurOots qui porte le statut et le code du refus', async () => {
      await assert.rejects(oots.etat('inconnu'), (erreur) => erreur instanceof ErreurOots &&
        erreur.statut === 404 && erreur.code === 'demande_inconnue')
    })
  })

  describe('retirer', () => {
    it("rend le format et le contenu du justificatif gardé, sous un jeton d'appel sans claim echange", async () => {
      faux.gardes.set('ech-7', { format: 'application/pdf', contenu: Buffer.from('%PDF-1.7 gardé') })
      faux.jetonsDAppel.length = 0

      const { format, contenu } = await oots.retirer('ech-7')

      assert.equal(format, 'application/pdf')
      assert.deepEqual(contenu, Buffer.from('%PDF-1.7 gardé'))
      assert.equal('echange' in faux.jetonsDAppel[0], false)
    })

    it('rend le justificatif à un second retrait avant le terme', async () => {
      faux.gardes.set('ech-8', { format: 'application/pdf', contenu: Buffer.from('%PDF') })
      await oots.retirer('ech-8')

      assert.deepEqual((await oots.retirer('ech-8')).contenu, Buffer.from('%PDF'))
    })

    it('lève une ErreurOots document_efface passé le terme', async () => {
      faux.gardes.set('ech-10', { format: 'application/pdf', contenu: Buffer.from('%PDF') })
      faux.effaces.add('ech-10')

      await assert.rejects(oots.retirer('ech-10'), (erreur) => erreur instanceof ErreurOots &&
        erreur.statut === 410 && erreur.code === 'document_efface')
    })

    it("lève une ErreurOots document_non_garde pour un échange qui n'en garde pas", async () => {
      faux.etats.set('ech-9', { echange: 'ech-9', statut: 'delivered' })

      await assert.rejects(oots.retirer('ech-9'), (erreur) => erreur instanceof ErreurOots &&
        erreur.statut === 404 && erreur.code === 'document_non_garde')
    })
  })

  describe('reception', () => {
    const contenu = Buffer.from('%PDF-1.7 un justificatif')

    async function remettre({ echange = 'ech-1', conversation = 'conv-1', corps = contenu, signature } = {}) {
      const entete = signature ?? await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1', reference: 'DOSSIER-42' })
      const reponse = await fetch(`${serveur.adresse}/oots/document?echange=${echange}&conversation=${conversation}`, {
        method: 'POST', headers: { 'Content-Type': 'application/pdf', 'Oots-Signature': entete }, body: corps,
      })
      return reponse.status
    }

    it('appelle la fonction du fournisseur pour une remise intacte, puis répond 204', async () => {
      assert.equal(await remettre(), 204)

      assert.deepEqual(serveur.recues, [{ reference: 'DOSSIER-42', echange: 'ech-1', conversation: 'conv-1',
        format: 'application/pdf', contenu }])
    })

    it("refuse une remise dont l'adresse nomme un autre échange que la signature", async () => {
      assert.equal(await remettre({ echange: 'ech-2' }), 401)
      assert.deepEqual(serveur.recues, [])
    })

    it("refuse une remise dont l'adresse nomme une autre conversation que la signature", async () => {
      assert.equal(await remettre({ conversation: 'conv-2' }), 401)
      assert.deepEqual(serveur.recues, [])
    })

    it('refuse une remise dont le corps a changé depuis la signature', async () => {
      assert.equal(await remettre({ corps: Buffer.from('%PDF-1.7 un autre') }), 401)
      assert.deepEqual(serveur.recues, [])
    })

    it("refuse une remise signée d'une autre clé, sous le kid publié", async () => {
      const autre = await jose.generateKeyPair('ES256')
      const signature = await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1', cle: autre.privateKey })

      assert.equal(await remettre({ signature }), 401)
      assert.deepEqual(serveur.recues, [])
    })

    it('refuse une remise sans signature', async () => {
      const reponse = await fetch(`${serveur.adresse}/oots/document?echange=ech-1&conversation=conv-1`, { method: 'POST', body: contenu })

      assert.equal(reponse.status, 401)
    })

    it("refuse une remise dont l'adresse ne nomme ni échange ni conversation", async () => {
      const signature = await faux.remise({ contenu })
      const reponse = await fetch(`${serveur.adresse}/oots/document`, {
        method: 'POST', headers: { 'Oots-Signature': signature }, body: contenu,
      })

      assert.equal(reponse.status, 401)
      assert.deepEqual(serveur.recues, [])
    })

    it("refuse une remise signée dans un autre algorithme qu'ES256, ou pas signée", async () => {
      const charge = new TextEncoder().encode(JSON.stringify({ echange: 'ech-1', conversation: 'conv-1',
        empreinte: createHash('sha256').update(contenu).digest('hex') }))
      const hmac = await new jose.CompactSign(charge).setProtectedHeader({ alg: 'HS256', kid: faux.jeu.keys[0].kid })
        .sign(new TextEncoder().encode('un secret'))
      const nue = `${Buffer.from(JSON.stringify({ alg: 'none', kid: faux.jeu.keys[0].kid })).toString('base64url')}.${Buffer.from(charge).toString('base64url')}.`

      assert.equal(await remettre({ signature: hmac }), 401)
      assert.equal(await remettre({ signature: nue }), 401)
      assert.deepEqual(serveur.recues, [])
    })

    it('refuse une remise signée sous le kid de la clé de chiffrement', async () => {
      const signature = await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1', kid: faux.jeu.keys[1].kid })

      assert.equal(await remettre({ signature }), 401)
    })

    // On an instance of its own: a forced reading made by another test within
    // the minute would hold this one back.
    it('accepte aussitôt une remise signée de la clé qui vient de tourner, sans relire le jeu à chaque kid inconnu', async () => {
      const isole = ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: cle.jwk })
      const recues = []
      const local = await demarrer(isole.reception(async (remise) => { recues.push(remise) }))
      const remettreA = async (signature) => (await fetch(`${local.adresse}/?echange=ech-1&conversation=conv-1`, {
        method: 'POST', headers: { 'Oots-Signature': signature }, body: contenu,
      })).status
      const lectures = () => faux.requetes.filter((requete) => requete.chemin === '/auth/cles_publiques').length
      mock.method(console, 'warn', () => {})
      try {
        assert.equal(await remettreA(await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1' })), 204)
        await faux.tourner()
        assert.equal(await remettreA(await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1' })), 204)

        const avant = lectures()
        for (const kid of ['inconnu-1', 'inconnu-2', 'inconnu-3']) {
          assert.equal(await remettreA(await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1', kid })), 401)
        }
        assert.equal(lectures(), avant)
        assert.equal(recues.length, 2)
      } finally {
        mock.restoreAll()
        await local.fermer()
      }
    })

    it('répond 413 à une remise plus longue que la limite, sans appeler la fonction', async () => {
      const isole = ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: cle.jwk })
      const recues = []
      const local = await demarrer(isole.reception(async (remise) => { recues.push(remise) }, { limite: 8 }))
      try {
        const signature = await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1' })
        const reponse = await fetch(`${local.adresse}/?echange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: contenu,
        })

        assert.equal(reponse.status, 413)
        assert.deepEqual(recues, [])
      } finally {
        await local.fermer()
      }
    })

    it('répond 413 à une remise envoyée par morceaux, qui dépasse la limite sans l\'annoncer', async () => {
      const isole = ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: cle.jwk })
      const recues = []
      const local = await demarrer(isole.reception(async (remise) => { recues.push(remise) }, { limite: 8 }))
      mock.method(console, 'warn', () => {})
      try {
        const signature = await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1' })
        async function* morceaux() { yield contenu.subarray(0, 6); yield contenu.subarray(6) }
        const reponse = await fetch(`${local.adresse}/?echange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: morceaux(), duplex: 'half',
        })

        assert.equal(reponse.status, 413)
        assert.deepEqual(recues, [])
      } finally {
        mock.restoreAll()
        await local.fermer()
      }
    })

    it("lit le corps que express.raw a déjà lu, et répond 500 derrière express.json", async () => {
      const isole = ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: cle.jwk })
      const recues = []
      const app = express()
      app.post('/brut', express.raw({ type: '*/*' }), isole.reception(async (remise) => { recues.push(remise) }))
      app.post('/json', express.json({ type: '*/*' }), isole.reception(async (remise) => { recues.push(remise) }))
      const local = await demarrer(app)
      mock.method(console, 'error', () => {})
      try {
        const signature = await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1' })
        const remettreA = async (chemin, corps) => (await fetch(`${local.adresse}${chemin}?echange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature, 'Content-Type': 'application/pdf' }, body: corps,
        })).status

        assert.equal(await remettreA('/brut', contenu), 204)
        assert.equal(recues.length, 1)
        assert.equal(await remettreA('/json', '{}'), 500)
      } finally {
        mock.restoreAll()
        await local.fermer()
      }
    })

    it("répond 503 quand OOTS-France publie une clé de signature que jose n'importe pas, et la route de jeton 502", async () => {
      const isole = ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: cle.jwk })
      const recues = []
      const app = express()
      app.post('/remise', isole.reception(async (remise) => { recues.push(remise) }))
      app.post('/jeton', isole.jeton(() => session))
      const local = await demarrer(app)
      const signature = await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1' })
      const sauves = faux.jeu.keys.map((cle) => ({ ...cle }))
      faux.jeu.keys.forEach((cle) => { delete cle[cle.kty === 'RSA' ? 'n' : 'x'] })
      mock.method(console, 'error', () => {})
      try {
        const reponse = await fetch(`${local.adresse}/remise?echange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: contenu,
        })
        assert.equal(reponse.status, 503)
        assert.deepEqual(recues, [])
        assert.deepEqual(await poster(`${local.adresse}/jeton`, {}), { statut: 502, corps: { code: 'cles_oots_inutilisables' } })
      } finally {
        faux.jeu.keys.splice(0, faux.jeu.keys.length, ...sauves)
        mock.restoreAll()
        await local.fermer()
      }
    })

    it("répond 503 tant que le jeu de clés d'OOTS-France ne se lit pas", async () => {
      faux.statutDuJeuDeCles = 500
      const isole = ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: cle.jwk })
      const recues = []
      const local = await demarrer(isole.reception(async (remise) => { recues.push(remise) }))
      try {
        const signature = await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1' })
        const reponse = await fetch(`${local.adresse}/?echange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: contenu,
        })

        assert.equal(reponse.status, 503)
        assert.deepEqual(recues, [])
      } finally {
        await local.fermer()
      }
    })

    it('répond 500 quand la fonction du fournisseur échoue', async () => {
      const isole = ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: cle.jwk })
      const local = await demarrer(isole.reception(async () => { throw new Error('disque plein') }))
      mock.method(console, 'error', () => {})
      try {
        const signature = await faux.remise({ contenu, echange: 'ech-1', conversation: 'conv-1' })
        const reponse = await fetch(`${local.adresse}/?echange=ech-1&conversation=conv-1`, {
          method: 'POST', headers: { 'Oots-Signature': signature }, body: contenu,
        })

        assert.equal(reponse.status, 500)
      } finally {
        mock.restoreAll()
        await local.fermer()
      }
    })
  })
})
