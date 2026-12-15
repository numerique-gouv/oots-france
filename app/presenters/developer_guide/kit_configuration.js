import { OotsError, ootsFrance } from '@oots-france/server'

const oots = ootsFrance({
  url: process.env.OOTS_FRANCE_URL,
  siret: process.env.OOTS_SIRET,
  signingKey: process.env.OOTS_SIGNING_KEY,
})
