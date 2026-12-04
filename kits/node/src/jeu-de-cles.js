import * as jose from 'jose'
import { ALGORITHME_SIGNATURE } from './cle.js'
import { ErreurJeuDeCles } from './erreurs.js'

const DUREE_DE_GARDE = 5 * 60 * 1000
const INTERVALLE_DE_RELECTURE_FORCEE = 60 * 1000
export const DELAI_DE_REPONSE = 10 * 1000

// The keys OOTS-France publishes at `/auth/cles_publiques`: the one the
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
export function jeuDeClesOots(adresse, { maintenant = Date.now } = {}) {
  const url = `${adresse}/auth/cles_publiques`
  let garde = null
  let enCours = null
  let derniereRelectureForcee = -Infinity

  async function telecharger() {
    let reponse
    try {
      reponse = await fetch(url, { signal: AbortSignal.timeout(DELAI_DE_REPONSE) })
    } catch (erreur) {
      throw new ErreurJeuDeCles(`OOTS-France injoignable à ${url}`, { cause: erreur })
    }
    if (!reponse.ok) throw new ErreurJeuDeCles(`${url} a répondu ${reponse.status}`)

    let document
    try {
      document = await reponse.json()
    } catch (erreur) {
      throw new ErreurJeuDeCles(`${url} ne rend pas de JSON lisible`, { cause: erreur })
    }
    const lisible = Array.isArray(document?.keys) && document.keys.every((cle) => cle !== null && typeof cle === 'object')
    if (!lisible) throw new ErreurJeuDeCles(`${url} ne publie pas de jeu de clés`)

    garde = { cles: document.keys, lu: maintenant() }
    return garde.cles
  }

  function lire() {
    enCours ??= telecharger().finally(() => { enCours = null })
    return enCours
  }

  async function cles({ forcer = false } = {}) {
    if (enCours) return enCours
    if (forcer && maintenant() - derniereRelectureForcee >= INTERVALLE_DE_RELECTURE_FORCEE) {
      derniereRelectureForcee = maintenant()
      return lire()
    }
    if (garde && maintenant() - garde.lu < DUREE_DE_GARDE) return garde.cles

    return lire()
  }

  async function importer(publiee, algorithme) {
    try {
      return await jose.importJWK(publiee, algorithme)
    } catch (erreur) {
      throw new ErreurJeuDeCles(`${url} publie une clé ${publiee.use} illisible`, { cause: erreur })
    }
  }

  return {
    async cleDeChiffrement() {
      const publiee = (await cles()).find((cle) => cle.use === 'enc')
      if (!publiee) throw new ErreurJeuDeCles(`${url} ne publie aucune clé sous use: enc`)

      return importer(publiee, 'RSA-OAEP-256')
    },

    // What `jose.compactVerify` calls with the protected header.
    async cleDeSignature({ kid }) {
      if (typeof kid !== 'string') throw new jose.errors.JWKSNoMatchingKey()

      const parmi = (jeu) => jeu.find((cle) => cle.use === 'sig' && cle.kid === kid)
      const publiee = parmi(await cles()) ?? parmi(await cles({ forcer: true }))
      if (!publiee) throw new jose.errors.JWKSNoMatchingKey()

      return importer(publiee, ALGORITHME_SIGNATURE)
    },
  }
}
