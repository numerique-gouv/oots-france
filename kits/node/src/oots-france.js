import { createHash } from 'node:crypto'
import * as jose from 'jose'
import { ALGORITHME_SIGNATURE, importerCleSignature, lireCleSignature } from './cle.js'
import { ErreurJeuDeCles, ErreurOots } from './erreurs.js'
import { claimsDuBeneficiaire, exigerReference, RefusDeScellement } from './identite.js'
import { CorpsTropLong, estObjetJson, lireObjetJson, lireOctets, parametresDeRequete, repondreJson, repondreVide } from './http.js'
import { DELAI_DE_REPONSE, jeuDeClesOots } from './jeu-de-cles.js'
import { jetonDAppel, jetonDuBeneficiaire } from './jetons.js'

const LIMITE_DU_CORPS_DE_JETON = 16 * 1024
const LIMITE_DE_REMISE = 20 * 1024 * 1024

// One instance per deployment of OOTS-France the service provider is
// registered with. `adresse` is that deployment's public address, the `aud`
// of every token; `siret` the one the registration carries, their `iss`.
export function ootsFrance({ adresse, siret, cleSignature }) {
  const base = lireAdresse(adresse)
  if (typeof siret !== 'string' || !/^\d{14}$/.test(siret)) throw new TypeError('siret doit compter 14 chiffres')
  const jwk = lireCleSignature(cleSignature)
  let cle
  const cleImportee = () => (cle ??= importerCleSignature(jwk))
  const jeu = jeuDeClesOots(base)

  // Under a call token narrowed to no exchange, which never leaves the server.
  async function lire(chemin) {
    const jeton = await jetonDAppel({ cle: await cleImportee(), siret, adresse: base })
    const reponse = await fetch(`${base}${chemin}`, {
      headers: { Authorization: `Bearer ${jeton}` },
      signal: AbortSignal.timeout(DELAI_DE_REPONSE),
    })
    if (reponse.status !== 200) {
      const corps = await reponse.json().catch(() => null)
      const refus = estObjetJson(corps) ? corps : {}
      throw new ErreurOots(reponse.status, chaine(refus.code), chaine(refus.erreur))
    }
    return reponse
  }

  async function etat(echange) {
    const reponse = await lire(`/api/v1/demandes/${encodeURIComponent(echange)}`)
    const corps = await reponse.json().catch(() => null)
    if (!estObjetJson(corps)) throw new ErreurOots(reponse.status, 'reponse_illisible', "OOTS-France a rendu un état qui n'est pas un objet JSON")

    return corps
  }

  // The evidence OOTS-France holds for twenty-four hours after it arrived,
  // delivered or not: handed over at every call until then, which the state
  // says by `documentARetirerAvant`. A provider the evidence was delivered to
  // has no need to call this.
  async function retirer(echange) {
    const reponse = await lire(`/api/v1/demandes/${encodeURIComponent(echange)}/document`)

    return { format: reponse.headers.get('content-type'), contenu: Buffer.from(await reponse.arrayBuffer()) }
  }

  // Chapter 4.9 §5 has the portal confirm that whoever comes back is the user
  // executing the procedure; the same check guards every reading the browser
  // asks for. The state is read under the server's own, unnarrowed call token.
  async function jetonPourEchange(res, echange, reference) {
    let lu
    try {
      lu = await etat(echange)
    } catch (erreur) {
      if (erreur instanceof ErreurOots && erreur.code === 'demande_inconnue') return refuserEchange(res, echange)
      console.error("[oots-france] lecture de l'état impossible :", erreur)
      return refuser(res, 502, 'etat_illisible')
    }
    if (lu.reference !== reference) return refuserEchange(res, echange)

    repondreJson(res, 200, { jeton: await jetonDAppel({ cle: await cleImportee(), siret, adresse: base, echange }) })
  }

  async function jetonDuBeneficiaireDeLaSession(res, { identite, reference }) {
    const claims = claimsDuBeneficiaire(identite, reference)
    const jeton = await jetonDuBeneficiaire({
      cle: await cleImportee(), siret, adresse: base, claims, cleDeChiffrement: await jeu.cleDeChiffrement(),
    })
    repondreJson(res, 200, { jeton })
  }

  return {
    // The key set OOTS-France reads at the address the registration declares.
    clesPubliques() {
      return async (_req, res) => {
        try {
          repondreJson(res, 200, { keys: [(await cleImportee()).publique] })
        } catch (erreur) {
          echec(res, erreur)
        }
      }
    },

    // The token route the page of the portal calls with the user's cookie.
    // `fn` reads the session and returns `{ identite, reference }` — the claims
    // FranceConnect+ returned, `acr` included, and the case reference — or
    // nothing when there is no session.
    jeton(fn) {
      exigerFonction(fn)
      return async (req, res) => {
        try {
          const session = await fn(req)
          if (!session) return refuser(res, 401, 'session_absente')

          const corps = await lireObjetJson(req, LIMITE_DU_CORPS_DE_JETON)
          if (corps === undefined) return refuser(res, 400, 'corps_illisible')
          if (!('echange' in corps)) return await jetonDuBeneficiaireDeLaSession(res, session)
          if (typeof corps.echange !== 'string' || corps.echange === '') return refuser(res, 400, 'corps_illisible')

          exigerReference(session.reference)
          return await jetonPourEchange(res, corps.echange, session.reference)
        } catch (erreur) {
          return echec(res, erreur)
        }
      }
    },

    // The delivery of the evidence, at the address the registration declares.
    // `fn` is called only once the delivery is verified, then `204`. OOTS-France
    // sends the same delivery again when it is not acknowledged, so `fn` may
    // see one exchange twice.
    reception(fn, { limite = LIMITE_DE_REMISE } = {}) {
      exigerFonction(fn)
      if (!Number.isSafeInteger(limite) || limite <= 0) throw new TypeError('limite doit être un nombre entier positif d\'octets')
      return async (req, res) => {
        let remise
        try {
          remise = await verifierRemise(req, jeu, limite)
        } catch (erreur) {
          if (erreur instanceof RemiseRefusee) {
            console.warn(`[oots-france] remise refusée : ${erreur.message}`)
            return repondreVide(res, 401)
          }
          if (erreur instanceof ErreurJeuDeCles) {
            console.error(`[oots-france] remise non vérifiée : ${erreur.message}`)
            return repondreVide(res, 503)
          }
          if (erreur instanceof CorpsTropLong) {
            console.warn(`[oots-france] remise refusée : ${erreur.message}, que l'option limite de reception relève`)
            return repondreVide(res, 413)
          }
          console.error('[oots-france] remise non vérifiée :', erreur)
          return repondreVide(res, 500)
        }

        try {
          await fn(remise)
        } catch (erreur) {
          console.error('[oots-france] la fonction de réception a échoué :', erreur)
          return repondreVide(res, 500)
        }
        repondreVide(res, 204)
      }
    },

    etat,
    retirer,
  }
}

class RemiseRefusee extends Error {
  constructor(message) {
    super(message)
    this.name = 'RemiseRefusee'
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
async function verifierRemise(req, jeu, limite) {
  const signature = req.headers['oots-signature']
  if (typeof signature !== 'string' || signature === '') throw new RemiseRefusee('en-tête Oots-Signature absent')

  let charge
  try {
    const { payload } = await jose.compactVerify(signature, jeu.cleDeSignature, { algorithms: [ALGORITHME_SIGNATURE] })
    charge = JSON.parse(new TextDecoder().decode(payload))
  } catch (erreur) {
    if (erreur instanceof jose.errors.JOSEError || erreur instanceof SyntaxError) {
      throw new RemiseRefusee(`signature invalide (${erreur.code ?? erreur.message})`)
    }
    throw erreur
  }
  if (!estObjetJson(charge)) throw new RemiseRefusee("la charge signée n'est pas un objet JSON")

  const parametres = parametresDeRequete(req)
  const adresse = { echange: parametres.get('echange'), conversation: parametres.get('conversation') }
  for (const [claim, valeur] of Object.entries(adresse)) {
    if (!valeur || charge[claim] !== valeur) throw new RemiseRefusee(`${claim} de l'adresse différent de celui signé`)
  }

  const contenu = await lireOctets(req, limite)
  if (charge.empreinte !== createHash('sha256').update(contenu).digest('hex')) {
    throw new RemiseRefusee("empreinte signée différente de celle du corps reçu")
  }

  return { reference: charge.reference, ...adresse, format: req.headers['content-type'], contenu }
}

// The deployment's public address, which every token names as its `aud`:
// nothing but a scheme, a host and a path. Kept as written, trailing slashes
// aside — OOTS-France compares the `aud` with its own address character for
// character, and `URL` would rewrite a default port or a capital.
function lireAdresse(adresse) {
  let url
  try {
    url = new URL(adresse)
  } catch {
    throw new TypeError("adresse doit être l'adresse http(s) du déploiement d'OOTS-France")
  }
  const nue = ['http:', 'https:'].includes(url.protocol) && url.hostname !== '' &&
    !url.username && !url.password && !url.search && !url.hash
  if (!nue) throw new TypeError("adresse doit être l'adresse http(s) du déploiement d'OOTS-France, sans identifiants, paramètres ni ancre")

  let base = adresse
  while (base.endsWith('/')) base = base.slice(0, -1)
  return base
}

function exigerFonction(fn) {
  if (typeof fn !== 'function') throw new TypeError('une fonction est attendue')
}

function chaine(valeur) {
  return typeof valeur === 'string' ? valeur : undefined
}

function refuser(res, statut, code) {
  repondreJson(res, statut, { code })
}

function refuserEchange(res, echange) {
  console.warn(`[oots-france] jeton refusé pour l'échange ${JSON.stringify(echange.slice(0, 128))}, étranger au dossier de la session`)
  refuser(res, 403, 'echange_etranger')
}

function echec(res, erreur) {
  if (erreur instanceof RefusDeScellement) {
    if (erreur.statut >= 500) console.error(`[oots-france] ${erreur.message}`)
    return refuser(res, erreur.statut, erreur.code)
  }
  if (erreur instanceof CorpsTropLong) return refuser(res, 413, 'corps_trop_long')
  if (erreur instanceof ErreurJeuDeCles) {
    console.error(`[oots-france] ${erreur.message}`)
    return refuser(res, 502, 'cles_oots_inutilisables')
  }
  console.error('[oots-france]', erreur)
  return refuser(res, 500, 'erreur_interne')
}
