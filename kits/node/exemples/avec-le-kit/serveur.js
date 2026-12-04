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
  cleSignature: process.env.OOTS_CLE_SIGNATURE,
})

// En mémoire, pour l'exemple : un vrai serveur garde ses sessions et ses dossiers.
const sessions = new Map()
const dossiers = new Map()

const session = (req) => sessions.get(req.headers.cookie?.match(/(?:^|;\s*)session=([^;]+)/)?.[1])

const app = express()

// La route de remise est publique, et chaque appel y vérifie une signature :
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
  const empreinte = createHash('sha256').update(contenu).digest('hex')
  dossiers.set(reference, [...(dossiers.get(reference) ?? []), { echange, conversation, format, empreinte }])
}))

// L'état d'un échange, lu par le serveur sous son propre jeton d'appel, et
// seulement pour le dossier de la session.
app.get('/echanges/:echange', async (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  let etat
  try {
    etat = await oots.etat(req.params.echange)
  } catch (erreur) {
    if (erreur instanceof ErreurOots && erreur.code === 'demande_inconnue') return res.sendStatus(403)
    console.error("lecture de l'état impossible :", erreur)
    return res.sendStatus(502)
  }
  if (etat.reference !== courante.reference) return res.sendStatus(403)
  res.json(etat)
})

// Ce que le serveur a reçu pour le dossier de la session.
app.get('/dossier', (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  res.json(dossiers.get(courante.reference) ?? [])
})

const serveur = app.listen(Number(process.env.PORT ?? 4100), () => {
  console.log(`À l'écoute sur le port ${serveur.address().port}`)
})
