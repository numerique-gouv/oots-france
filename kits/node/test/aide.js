import { createHash } from 'node:crypto'
import { createServer } from 'node:http'
import * as jose from 'jose'
import { engendrerCleSignature } from '../src/cle.js'

export const SIRET = '12345678900017'

export async function demarrer(gestionnaire) {
  const serveur = createServer(gestionnaire)
  await new Promise((resolve) => serveur.listen(0, '127.0.0.1', resolve))

  return {
    adresse: `http://127.0.0.1:${serveur.address().port}`,
    fermer: () => new Promise((resolve) => serveur.close(resolve)),
  }
}

// What a test of the kit stands against: the key set OOTS-France publishes and
// the state of an exchange, read under a call token whose signature it checks
// against the key the test hands it — as the real one checks it against the
// key set the registration declares.
export async function fauxOots({ clePubliqueDuFournisseur }) {
  const chiffrement = await jose.generateKeyPair('RSA-OAEP-256', { extractable: true })
  let signature = await jose.generateKeyPair('ES256', { extractable: true })
  const publique = async (cle, use, alg) => {
    const jwk = await jose.exportJWK(cle)
    return { ...jwk, use, alg, kid: await jose.calculateJwkThumbprint(jwk) }
  }
  const jeu = {
    keys: [await publique(signature.publicKey, 'sig', 'ES256'), await publique(chiffrement.publicKey, 'enc', 'RSA-OAEP-256')],
  }

  const faux = {
    requetes: [],
    etats: new Map(),
    // What OOTS-France holds, by exchange: `{ format, contenu }`, handed over at
    // every withdrawal until `effaces` names the exchange, its term passed.
    gardes: new Map(),
    effaces: new Set(),
    retraits: [],
    jetonsDAppel: [],
    statutDuJeuDeCles: 200,
    refus: null,
    corpsBrut: undefined,
    jeu,

    async ouvrir(jeton) {
      const { plaintext } = await jose.compactDecrypt(jeton, chiffrement.privateKey)
      const signe = new TextDecoder().decode(plaintext)
      const { payload, protectedHeader } = await jose.jwtVerify(signe, await clePubliqueDuFournisseur(), {
        algorithms: ['ES256'], audience: faux.adresse, issuer: SIRET,
      })
      return { payload, protectedHeader, enTeteJwe: jose.decodeProtectedHeader(jeton) }
    },

    // A new delivery signing key, published in place of the old one.
    async tourner() {
      signature = await jose.generateKeyPair('ES256', { extractable: true })
      jeu.keys[0] = await publique(signature.publicKey, 'sig', 'ES256')
    },

    // A delivery as OOTS-France signs it, for `echange` and `conversation`.
    async remise({ contenu, echange, conversation, reference, cle = signature.privateKey, kid = jeu.keys[0].kid }) {
      const charge = { echange, conversation, empreinte: createHash('sha256').update(contenu).digest('hex'), iat: 0, reference }
      return new jose.CompactSign(new TextEncoder().encode(JSON.stringify(charge)))
        .setProtectedHeader({ alg: 'ES256', kid })
        .sign(cle)
    },
  }

  const serveur = await demarrer(async (req, res) => {
    faux.requetes.push({ methode: req.method, chemin: req.url })
    if (req.url === '/auth/cles_publiques') {
      res.statusCode = faux.statutDuJeuDeCles
      return res.end(JSON.stringify(jeu))
    }

    const demande = req.url.match(/^\/api\/v1\/demandes\/([^/?]+)(\/document)?$/)
    if (req.method === 'GET' && demande) {
      try {
        const jeton = req.headers.authorization?.replace(/^Bearer /, '')
        const { payload } = await jose.jwtVerify(jeton, await clePubliqueDuFournisseur(), {
          algorithms: ['ES256'], audience: faux.adresse, issuer: SIRET,
        })
        faux.jetonsDAppel.push(payload)
      } catch {
        return repondre(res, 401, { code: 'jeton_invalide', erreur: 'jeton refusé' })
      }
      if (faux.refus) return repondre(res, faux.refus.statut, { code: faux.refus.code, erreur: 'refus du faux' })
      if (faux.corpsBrut !== undefined) {
        res.statusCode = 200
        return res.end(faux.corpsBrut)
      }

      const echange = decodeURIComponent(demande[1])
      if (demande[2]) return retirer(res, echange)

      const etat = faux.etats.get(echange)
      if (!etat) return repondre(res, 404, { code: 'demande_inconnue', erreur: 'inconnue' })
      return repondre(res, 200, etat)
    }

    repondre(res, 404, {})
  })
  faux.adresse = serveur.adresse
  faux.fermer = serveur.fermer

  function retirer(res, echange) {
    if (faux.effaces.has(echange)) return repondre(res, 410, { code: 'document_efface', erreur: 'effacé' })
    const garde = faux.gardes.get(echange)
    if (garde) {
      faux.retraits.push(echange)
      res.statusCode = 200
      res.setHeader('Content-Type', garde.format)
      return res.end(garde.contenu)
    }
    if (faux.etats.has(echange)) return repondre(res, 404, { code: 'document_non_garde', erreur: 'non gardé' })
    return repondre(res, 404, { code: 'demande_inconnue', erreur: 'inconnue' })
  }

  return faux
}

function repondre(res, statut, corps) {
  res.statusCode = statut
  res.setHeader('Content-Type', 'application/json')
  res.end(JSON.stringify(corps))
}

export async function cleDeTest() {
  const jwk = await engendrerCleSignature()
  const publique = await jose.importJWK({ kty: jwk.kty, crv: jwk.crv, x: jwk.x, y: jwk.y }, 'ES256')
  return { jwk, publique }
}

export const IDENTITE = {
  acr: 'eidas2',
  family_name: 'Dupont',
  given_name: 'Sophie',
  birthdate: '1965-11-25',
  gender: 'female',
  birthplace: '44109',
}

export async function poster(url, corps, entetes = {}) {
  const reponse = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...entetes },
    body: typeof corps === 'string' ? corps : JSON.stringify(corps),
  })
  return { statut: reponse.status, corps: await reponse.json().catch(() => null) }
}
