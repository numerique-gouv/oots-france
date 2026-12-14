import { ErreurOots, ootsFrance } from '@oots-france/serveur'

const oots = ootsFrance({
  adresse: process.env.OOTS_FRANCE_URL,
  siret: process.env.OOTS_SIRET,
  cleSignature: process.env.OOTS_CLE_SIGNATURE,
})
