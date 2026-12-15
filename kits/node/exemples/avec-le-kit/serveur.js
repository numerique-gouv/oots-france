// Le serveur d'un fournisseur de service, bâti sur le kit. La CI le joue contre
// la pile entière (features/kit_node.feature) ; l'exemple « sans le kit » fait
// la même chose avec la seule bibliothèque jose.
import { createHash, randomUUID } from 'node:crypto'
import express from 'express'
import { rateLimit } from 'express-rate-limit'
import { ErreurOots, ootsFrance } from '@oots-france/serveur'

const oots = ootsFrance({
  adresse: process.env.OOTS_FRANCE_URL,
  siret: process.env.OOTS_SIRET,
  cleSignature: process.env.OOTS_SIGNING_KEY,
})

// En mémoire, pour l'exemple : un vrai serveur garde ses sessions et ses dossiers.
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

// 1. Votre clé publique, où OOTS-France vérifie vos jetons.
app.get('/auth/cles_publiques', oots.clesPubliques())

// Tient lieu du retour de FranceConnect+ : la connexion reste celle de votre
// portail. `identite` porte les claims de l'ID Token et du UserInfo, dont `acr`.
app.post('/connexion', express.json(), (req, res) => {
  const id = randomUUID()
  sessions.set(id, { identite: req.body.identite, reference: req.body.reference })
  res.setHeader('Set-Cookie', `session=${id}; HttpOnly; SameSite=Lax; Path=/`)
  res.sendStatus(204)
})

// 2. Le jeton d'une session, que la page de votre portail demande avec le cookie de l'usager.
app.post('/oots/jeton', oots.jeton(session))

// 3. Le justificatif, poussé par OOTS-France et vérifié avant que la fonction
// soit appelée.
app.post('/oots/document', limiteDeRemises, oots.reception(async ({ reference, echange, conversation, format, contenu }) => {
  joindre(reference, { echange, conversation, format, empreinte: empreinteDe(contenu) })
}))

// 4. La soumission du dossier, qui porte dans `oots_exchange` l'échange de chaque
// justificatif demandé. OOTS-France garde chaque justificatif vingt-quatre
// heures, envoyé ou non : le serveur relit l'état, vérifie que l'échange est
// celui du dossier de la session, et récupère le justificatif quand l'état porte
// `documentARetirerAvant` et que la route d'envoi ne l'a pas reçu — sans
// adresse de réception inscrite, ou quand l'envoi a échoué.
app.post('/dossier', express.json(), async (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  for (const echange of [req.body?.oots_exchange].flat().filter((valeur) => typeof valeur === 'string' && valeur !== '')) {
    try {
      const etat = await oots.etat(echange)
      if (etat.reference !== courante.reference) return res.sendStatus(403)
      if (!etat.documentARetirerAvant || recu(courante.reference, echange)) continue

      const { format, contenu } = await oots.retirer(echange)
      joindre(courante.reference, { echange, conversation: etat.conversation, format, empreinte: empreinteDe(contenu) })
    } catch (erreur) {
      if (erreur instanceof ErreurOots && erreur.code === 'unknown_exchange') return res.sendStatus(403)
      console.error('récupération du justificatif impossible :', erreur)
      return res.sendStatus(502)
    }
  }
  res.json(dossiers.get(courante.reference) ?? [])
})

// L'état d'un échange, lu par le serveur sous son propre jeton d'appel, et
// seulement pour le dossier de la session.
app.get('/echanges/:echange', async (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  let etat
  try {
    etat = await oots.etat(req.params.echange)
  } catch (erreur) {
    if (erreur instanceof ErreurOots && erreur.code === 'unknown_exchange') return res.sendStatus(403)
    console.error("lecture de l'état impossible :", erreur)
    return res.sendStatus(502)
  }
  if (etat.reference !== courante.reference) return res.sendStatus(403)
  res.json(etat)
})

// Ce que le serveur a reçu ou récupéré pour le dossier de la session.
app.get('/dossier', (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  res.json(dossiers.get(courante.reference) ?? [])
})

const serveur = app.listen(Number(process.env.PORT ?? 4100), () => {
  console.log(`À l'écoute sur le port ${serveur.address().port}`)
})
