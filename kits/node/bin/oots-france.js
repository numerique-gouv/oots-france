#!/usr/bin/env node
import { randomUUID } from 'node:crypto'
import { appendFileSync, chmodSync, existsSync, readFileSync } from 'node:fs'
import { parseArgs } from 'node:util'
import { engendrerCleSignature, importerCleSignature, lireCleSignature } from '../src/cle.js'
import { ErreurOots } from '../src/erreurs.js'
import { DELAI_DE_REPONSE } from '../src/jeu-de-cles.js'
import { ootsFrance } from '../src/oots-france.js'

const FICHIER = '.env'
const VARIABLE = 'OOTS_CLE_SIGNATURE'

const USAGE = `Usage :
  oots-france cle                      engendre la clé de signature et l'écrit dans .env
  oots-france verifier --cles <url>    vérifie l'installation auprès d'OOTS-France
      [--adresse <url>]  à défaut, OOTS_FRANCE_URL
      [--siret <siret>]  à défaut, OOTS_SIRET`

// Never overwrites: a key already in `.env` may be the one OOTS-France reads
// at the registered address, and replacing it would break the registration.
async function cle() {
  const existant = existsSync(FICHIER) ? readFileSync(FICHIER, 'utf8') : ''
  if (new RegExp(`^\\s*(export\\s+)?${VARIABLE}\\s*=`, 'm').test(existant)) {
    console.error(`${FICHIER} porte déjà ${VARIABLE} : la clé n'est pas remplacée, une clé publiée doit le rester.`)
    return 1
  }

  const jwk = await engendrerCleSignature()
  const separateur = existant === '' || existant.endsWith('\n') ? '' : '\n'
  appendFileSync(FICHIER, `${separateur}${VARIABLE}='${JSON.stringify(jwk)}'\n`, { mode: 0o600 })
  // `mode` applies only to a file the write creates; an existing `.env` now
  // holds a private key too.
  chmodSync(FICHIER, 0o600)

  const { kid } = await importerCleSignature(jwk)
  console.log(`Clé de signature écrite dans ${FICHIER}, sous ${VARIABLE}. Son kid : ${kid}`)
  return 0
}

// One line per check — the published key, then the registration — each
// saying what holds or what is wrong, in words a developer acts on. The
// second reads the state of an exchange that cannot exist: OOTS-France then
// says whether it knows the SIRET and verifies a token signed with this key,
// which it reads at the address the registration declares — and no request
// is sent, so no exchange opened and nobody named.
async function verifier(options) {
  if (existsSync(FICHIER)) process.loadEnvFile(FICHIER)
  const { values } = parseArgs({
    args: options,
    options: { cles: { type: 'string' }, adresse: { type: 'string' }, siret: { type: 'string' } },
  })
  const adresse = values.adresse ?? process.env.OOTS_FRANCE_URL
  const siret = values.siret ?? process.env.OOTS_SIRET
  const cleSignature = process.env[VARIABLE]
  const manquant = [
    !values.cles && '--cles <url de votre clé publique>',
    !adresse && 'OOTS_FRANCE_URL ou --adresse',
    !siret && 'OOTS_SIRET ou --siret',
    !cleSignature && VARIABLE,
  ].filter(Boolean)
  if (manquant.length > 0) {
    console.error(`Il manque : ${manquant.join(', ')}.\n\n${USAGE}`)
    return 2
  }

  const { kid } = await importerCleSignature(lireCleSignature(cleSignature))
  if (!(await verifierClePubliee(values.cles, kid))) return 1

  const oots = ootsFrance({ adresse, siret, cleSignature })
  return (await verifierInscription(oots, adresse, siret)) ? 0 : 1
}

async function verifierClePubliee(url, kid) {
  let jeu
  try {
    const reponse = await fetch(url, { signal: AbortSignal.timeout(DELAI_DE_REPONSE) })
    if (!reponse.ok) return echec(`Clé publique : ${url} répond ${reponse.status}.`)
    jeu = await reponse.json()
  } catch (erreur) {
    return echec(`Clé publique : ${url} est injoignable ou ne rend pas de JSON (${raison(erreur)}).`)
  }

  if (!Array.isArray(jeu?.keys) || !jeu.keys.some((cle) => cle?.kid === kid && cle.use === 'sig')) {
    return echec(`Clé publique : ${url} ne publie pas sous use: sig la clé de ${VARIABLE}, dont le kid est ${kid}.`)
  }
  return reussite(`Clé publique : publiée à ${url}, sous le kid ${kid}.`)
}

const DIAGNOSTICS = {
  service_ferme: () => "le contrat du requêteur est fermé sur ce déploiement : rien n'est à corriger de votre côté.",
  requeteur_inconnu: (siret) =>
    `OOTS-France ne connaît pas le SIRET ${siret} : vérifiez OOTS_SIRET, ou faites inscrire ce SIRET.`,
  cles_requeteur_injoignables: () =>
    "OOTS-France ne lit pas vos clés à l'adresse que déclare votre inscription : elle doit être joignable depuis OOTS-France.",
  jeton_invalide: () =>
    "OOTS-France ne vérifie pas votre jeton : la clé publiée à l'adresse de votre inscription n'est pas celle " +
    `de ${VARIABLE}, ou OOTS_FRANCE_URL n'est pas exactement l'adresse du déploiement.`,
}

async function verifierInscription(oots, adresse, siret) {
  try {
    await oots.etat(randomUUID())
  } catch (erreur) {
    if (erreur instanceof ErreurOots && erreur.code === 'demande_inconnue') {
      return reussite(`Inscription : OOTS-France connaît le SIRET ${siret} et vérifie un jeton signé de votre clé.`)
    }
    if (erreur instanceof ErreurOots) {
      const diagnostic = Object.hasOwn(DIAGNOSTICS, erreur.code ?? '') ? DIAGNOSTICS[erreur.code](siret) : `OOTS-France refuse la lecture : ${erreur.message}`
      return echec(`Inscription : ${diagnostic} (${[erreur.statut, erreur.code].filter(Boolean).join(' ')})`)
    }
    if (injoignable(erreur)) {
      return echec(`Inscription : OOTS-France est injoignable à ${adresse} (${raison(erreur)}).`)
    }
    throw erreur
  }
  return echec("Inscription : OOTS-France a rendu l'état d'un échange qui ne peut pas exister.")
}

// What `fetch` throws when nothing answers, as opposed to a fault of the kit.
function injoignable(erreur) {
  return erreur.name === 'TimeoutError' || (erreur instanceof TypeError && erreur.message === 'fetch failed')
}

function raison(erreur) {
  return erreur.cause?.code ?? erreur.message
}

function reussite(ligne) {
  console.log(`OK     ${ligne}`)
  return true
}

function echec(ligne) {
  console.log(`ÉCHEC  ${ligne}`)
  return false
}

const [commande, ...options] = process.argv.slice(2)

try {
  if (commande === 'cle') process.exitCode = await cle()
  else if (commande === 'verifier') process.exitCode = await verifier(options)
  else {
    console.error(USAGE)
    process.exitCode = 2
  }
} catch (erreur) {
  console.error(erreur.stack ?? erreur)
  if (erreur.cause) console.error('cause :', erreur.cause)
  process.exitCode = 1
}
