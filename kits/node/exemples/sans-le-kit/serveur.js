// Le serveur d'un fournisseur de service, écrit avec la seule bibliothèque jose :
// chaque geste que le kit fait, refait ici à la main, contrôle du dossier
// compris. Mêmes routes que l'exemple « avec le kit », et joué de même par la CI.
import { createHash, randomUUID } from 'node:crypto'
import express from 'express'
import { rateLimit } from 'express-rate-limit'
import * as jose from 'jose'

let OOTS = process.env.OOTS_FRANCE_URL
while (OOTS.endsWith('/')) OOTS = OOTS.slice(0, -1)
const SIRET = process.env.OOTS_SIRET
const DELAI = 10_000

// Votre clé P-256 privée, et son `kid` : l'empreinte RFC 7638 de sa partie publique.
const { kty, crv, x, y, d } = JSON.parse(process.env.OOTS_SIGNING_KEY)
const clePublique = { kty, crv, x, y }
const kid = await jose.calculateJwkThumbprint(clePublique)
const cleSignature = await jose.importJWK({ ...clePublique, d }, 'ES256')

// Les clés d'OOTS-France, chacune choisie par son `use` et jamais par sa place :
// `enc` pour chiffrer le jeton du bénéficiaire, `sig` pour vérifier l'envoi.
// Gardées cinq minutes ; un envoi sous un `kid` inconnu les fait relire, une
// fois par minute au plus, pour qu'aucun envoi forgé ne fasse solliciter
// OOTS-France à chaque appel.
class JeuIllisible extends Error {}

const jeuOots = { cles: null, lu: 0, relu: 0 }

async function clesOots({ forcer = false } = {}) {
  const maintenant = Date.now()
  const relire = !jeuOots.cles || maintenant - jeuOots.lu > 5 * 60_000 || (forcer && maintenant - jeuOots.relu > 60_000)
  if (!relire) return jeuOots.cles
  if (forcer) jeuOots.relu = maintenant

  let keys
  try {
    const reponse = await fetch(`${OOTS}/auth/cles_publiques`, { signal: AbortSignal.timeout(DELAI) })
    if (!reponse.ok) throw new Error(`statut ${reponse.status}`)
    ;({ keys } = await reponse.json())
  } catch (erreur) {
    throw new JeuIllisible(`${OOTS}/auth/cles_publiques ne se lit pas`, { cause: erreur })
  }
  if (!Array.isArray(keys)) throw new JeuIllisible(`${OOTS}/auth/cles_publiques ne publie pas de jeu de clés`)
  Object.assign(jeuOots, { cles: keys, lu: maintenant })
  return keys
}

async function cleOots(use, alg, kidAttendu) {
  const choisir = (keys) => keys.find((k) => k?.use === use && (kidAttendu === undefined || k.kid === kidAttendu))
  const cle = choisir(await clesOots()) ?? (kidAttendu === undefined ? undefined : choisir(await clesOots({ forcer: true })))
  if (!cle) throw new jose.errors.JWKSNoMatchingKey(`OOTS-France ne publie aucune clé ${use}${kidAttendu ? ` sous le kid ${kidAttendu}` : ''}`)
  return jose.importJWK(cle, alg).catch((erreur) => { throw new JeuIllisible(`clé ${use} d'OOTS-France illisible`, { cause: erreur }) })
}

// FranceConnect+ dit le niveau par `acr` ; le contrat l'attend dans le
// vocabulaire des TDD, et refuse tout autre niveau.
const NIVEAUX = new Map([['eidas2', 'Substantial'], ['eidas3', 'High']])

// Ce que le contrat refuserait de toute façon, refusé avant de générer le jeton.
const REFERENCE = /^[\x20-\x7E]{1,128}$/
const texte = (valeur) => typeof valeur === 'string' && valeur !== ''
// Un claim facultatif vide est un claim absent : le contrat refuse un `sexe` ou
// un `lieuNaissance` vides.
const facultatif = (valeur) => (typeof valeur === 'string' && valeur.trim() !== '' ? valeur : undefined)

async function jetonDuBeneficiaire({ identite, reference }) {
  const signe = await new jose.SignJWT({
    niveauGarantie: NIVEAUX.get(identite.acr),
    nomUsage: identite.family_name,
    prenom: identite.given_name,
    dateNaissance: identite.birthdate,
    sexe: facultatif(identite.gender),
    lieuNaissance: facultatif(identite.birthplace),
    reference,
  })
    .setProtectedHeader({ alg: 'ES256', kid })
    .setIssuer(SIRET)
    .setAudience(OOTS)
    .setJti(randomUUID())
    .setExpirationTime('4m')
    .sign(cleSignature)

  return new jose.CompactEncrypt(new TextEncoder().encode(signe))
    .setProtectedHeader({ alg: 'RSA-OAEP-256', enc: 'A256GCM' })
    .encrypt(await cleOots('enc', 'RSA-OAEP-256'))
}

// Un jeton d'appel : signé, non chiffré, sans `jti`. Restreint par `echange`
// quand il part vers le navigateur ; sans, pour ce que le serveur lit lui-même.
function jetonDAppel(echange) {
  return new jose.SignJWT(echange === undefined ? {} : { echange })
    .setProtectedHeader({ alg: 'ES256', kid })
    .setIssuer(SIRET)
    .setAudience(OOTS)
    .setExpirationTime('4m')
    .sign(cleSignature)
}

async function etat(echange) {
  const reponse = await fetch(`${OOTS}/api/v1/demandes/${encodeURIComponent(echange)}`, {
    headers: { Authorization: `Bearer ${await jetonDAppel()}` },
    signal: AbortSignal.timeout(DELAI),
  })
  return { statut: reponse.status, corps: await reponse.json().catch(() => null) }
}

// Le justificatif qu'OOTS-France garde vingt-quatre heures, envoyé ou non, et
// rend à chaque appel jusque-là : sous un jeton d'appel sans `echange`, celui du
// serveur.
async function retirer(echange) {
  const reponse = await fetch(`${OOTS}/api/v1/demandes/${encodeURIComponent(echange)}/document`, {
    headers: { Authorization: `Bearer ${await jetonDAppel()}` },
    signal: AbortSignal.timeout(DELAI),
  })
  if (reponse.status !== 200) {
    const corps = await reponse.json().catch(() => null)
    throw new Error(`récupération refusée : ${reponse.status} ${corps?.code ?? ''}`)
  }
  return { format: reponse.headers.get('content-type'), contenu: Buffer.from(await reponse.arrayBuffer()) }
}

// Seule `unknown_exchange` dit l'échange étranger ; tout autre refus, ou un état
// illisible, est une panne à journaliser.
async function echangeDuDossier(echange, reference) {
  let lu
  try {
    lu = await etat(echange)
  } catch (erreur) {
    console.error("lecture de l'état impossible :", erreur)
    return { refus: 502 }
  }
  if (lu.statut === 404 && lu.corps?.code === 'unknown_exchange') return { refus: 403 }
  if (lu.statut !== 200 || !lu.corps) {
    console.error(`lecture de l'état refusée : ${lu.statut} ${lu.corps?.code ?? ''}`)
    return { refus: 502 }
  }
  if (lu.corps.reference !== reference) return { refus: 403 }
  return { etat: lu.corps }
}

const sessions = new Map()
const dossiers = new Map()

const joindre = (reference, piece) => dossiers.set(reference, [...(dossiers.get(reference) ?? []), piece])
const recu = (reference, echange) => (dossiers.get(reference) ?? []).some((piece) => piece.echange === echange)
const empreinteDe = (contenu) => createHash('sha256').update(contenu).digest('hex')

const session = (req) => sessions.get(req.headers.cookie?.match(/(?:^|;\s*)session=([^;]+)/)?.[1])

const app = express()

// La route d'envoi est publique, et chaque appel y vérifie une signature :
// bornée, comme votre frontal le ferait.
const limiteDeRemises = rateLimit({ windowMs: 60_000, limit: 120 })

app.get('/auth/cles_publiques', (_req, res) => {
  res.json({ keys: [{ ...clePublique, kid, use: 'sig', alg: 'ES256' }] })
})

app.post('/connexion', express.json(), (req, res) => {
  const id = randomUUID()
  sessions.set(id, { identite: req.body.identite, reference: req.body.reference })
  res.setHeader('Set-Cookie', `session=${id}; HttpOnly; SameSite=Lax; Path=/`)
  res.sendStatus(204)
})

app.post('/oots/jeton', express.json({ limit: '16kb' }), async (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)
  if (!texte(courante.reference)) return res.status(500).json({ code: 'reference_manquante' })
  if (!REFERENCE.test(courante.reference)) return res.status(500).json({ code: 'reference_invalide' })
  if (req.body === null || typeof req.body !== 'object' || Array.isArray(req.body)) {
    return res.status(400).json({ code: 'unreadable_body' })
  }
  res.setHeader('Cache-Control', 'no-store')

  if (req.body.echange === undefined) {
    const identite = courante.identite ?? {}
    if (!NIVEAUX.has(identite.acr)) return res.status(403).json({ code: 'niveau_non_atteste' })
    if (![identite.family_name, identite.given_name, identite.birthdate].every(texte)) {
      return res.status(500).json({ code: 'identite_incomplete' })
    }
    return res.json({ jeton: await jetonDuBeneficiaire({ identite, reference: courante.reference }) })
  }
  if (!texte(req.body.echange)) return res.status(400).json({ code: 'unreadable_body' })

  // Le jeton d'un échange n'est généré que pour un échange du dossier de la
  // session : le serveur relit son état et compare la référence.
  const { refus } = await echangeDuDossier(req.body.echange, courante.reference)
  if (refus) return res.sendStatus(refus)
  res.json({ jeton: await jetonDAppel(req.body.echange) })
})

// L'envoi, en deux temps. D'abord la signature, contre la clé `sig`
// d'OOTS-France, en ES256 et pas dans l'algorithme que l'en-tête annoncerait,
// et l'échange et la conversation signés contre ceux de l'adresse — avant de
// lire le corps, la charge signée étant jointe à l'en-tête.
async function verifierSignature(req, res, suite) {
  try {
    const { payload } = await jose.compactVerify(req.get('Oots-Signature') ?? '',
      (entete) => cleOots('sig', 'ES256', entete.kid), { algorithms: ['ES256'] })
    const charge = JSON.parse(new TextDecoder().decode(payload))
    const { echange, conversation } = req.query
    if (!echange || !conversation || charge?.echange !== echange || charge.conversation !== conversation) {
      console.warn("envoi refusé : échange ou conversation de l'adresse différents de ceux signés")
      return res.sendStatus(401)
    }
    res.locals.charge = charge
    suite()
  } catch (erreur) {
    // Seul ce qui prouve que l'envoi est invalide vaut 401 ; tant que les clés
    // d'OOTS-France ne servent pas, 503 ; le reste est une panne d'ici, et son
    // 500 fait recommencer l'envoi.
    if (erreur instanceof jose.errors.JOSEError || erreur instanceof SyntaxError) {
      console.warn('envoi refusé :', erreur.message)
      return res.sendStatus(401)
    }
    console.error('envoi non vérifié :', erreur)
    res.sendStatus(erreur instanceof JeuIllisible ? 503 : 500)
  }
}

// Puis l'empreinte signée contre le corps reçu.
app.post('/oots/document', limiteDeRemises, verifierSignature, express.raw({ type: '*/*', limit: '20mb' }), (req, res) => {
  const { charge } = res.locals
  const empreinte = empreinteDe(req.body)
  if (charge.empreinte !== empreinte) {
    console.warn('envoi refusé : empreinte signée différente de celle du corps reçu')
    return res.sendStatus(401)
  }

  joindre(charge.reference, { echange: charge.echange, conversation: charge.conversation, format: req.get('Content-Type'), empreinte })
  res.sendStatus(204)
})

// La soumission du dossier, qui porte dans `oots_exchange` l'échange de chaque
// justificatif demandé : pour chacun, l'état relu et la référence comparée, puis
// la récupération du justificatif quand l'état porte `documentARetirerAvant`
// et que la route d'envoi ne l'a pas reçu.
app.post('/dossier', express.json(), async (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  for (const echange of [req.body?.oots_exchange].flat().filter(texte)) {
    const { refus, etat: lu } = await echangeDuDossier(echange, courante.reference)
    if (refus) return res.sendStatus(refus)
    if (!lu.documentARetirerAvant || recu(courante.reference, echange)) continue

    try {
      const { format, contenu } = await retirer(echange)
      joindre(courante.reference, { echange, conversation: lu.conversation, format, empreinte: empreinteDe(contenu) })
    } catch (erreur) {
      console.error('récupération du justificatif impossible :', erreur)
      return res.sendStatus(502)
    }
  }
  res.json(dossiers.get(courante.reference) ?? [])
})

app.get('/echanges/:echange', async (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  const { refus, etat: lu } = await echangeDuDossier(req.params.echange, courante.reference)
  if (refus) return res.sendStatus(refus)
  res.json(lu)
})

app.get('/dossier', (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  res.json(dossiers.get(courante.reference) ?? [])
})

const serveur = app.listen(Number(process.env.PORT ?? 4200), () => {
  console.log(`À l'écoute sur le port ${serveur.address().port}`)
})
