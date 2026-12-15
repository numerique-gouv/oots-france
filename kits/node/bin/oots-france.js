#!/usr/bin/env node
import { randomUUID } from 'node:crypto'
import { appendFileSync, chmodSync, existsSync, readFileSync } from 'node:fs'
import { parseArgs } from 'node:util'
import { generateSigningKey, importSigningKey, readSigningKey } from '../src/key.js'
import { OotsError } from '../src/errors.js'
import { RESPONSE_TIMEOUT } from '../src/key-set.js'
import { ootsFrance } from '../src/oots-france.js'

const FILE = '.env'
const VARIABLE = 'OOTS_SIGNING_KEY'

const USAGE = `Usage :
  oots-france key                      engendre la clé de signature et l'écrit dans .env
  oots-france check --keys <url>       vérifie l'installation auprès d'OOTS-France
      [--url <url>]      à défaut, OOTS_FRANCE_URL
      [--siret <siret>]  à défaut, OOTS_SIRET`

// Never overwrites: a key already in `.env` may be the one OOTS-France reads
// at the registered address, and replacing it would break the registration.
async function key() {
  const existing = existsSync(FILE) ? readFileSync(FILE, 'utf8') : ''
  if (new RegExp(`^\\s*(export\\s+)?${VARIABLE}\\s*=`, 'm').test(existing)) {
    console.error(`${FILE} porte déjà ${VARIABLE} : la clé n'est pas remplacée, une clé publiée doit le rester.`)
    return 1
  }

  const jwk = await generateSigningKey()
  const separator = existing === '' || existing.endsWith('\n') ? '' : '\n'
  appendFileSync(FILE, `${separator}${VARIABLE}='${JSON.stringify(jwk)}'\n`, { mode: 0o600 })
  // `mode` applies only to a file the write creates; an existing `.env` now
  // holds a private key too.
  chmodSync(FILE, 0o600)

  const { kid } = await importSigningKey(jwk)
  console.log(`Clé de signature écrite dans ${FILE}, sous ${VARIABLE}. Son kid : ${kid}`)
  return 0
}

// One line per check — the published key, then the registration — each
// saying what holds or what is wrong, in words a developer acts on. The
// second reads the state of an exchange that cannot exist: OOTS-France then
// says whether it knows the SIRET and verifies a token signed with this key,
// which it reads at the address the registration declares — and no request
// is sent, so no exchange opened and nobody named.
async function check(options) {
  if (existsSync(FILE)) process.loadEnvFile(FILE)
  const { values } = parseArgs({
    args: options,
    options: { keys: { type: 'string' }, url: { type: 'string' }, siret: { type: 'string' } },
  })
  const url = values.url ?? process.env.OOTS_FRANCE_URL
  const siret = values.siret ?? process.env.OOTS_SIRET
  const signingKey = process.env[VARIABLE]
  const missing = [
    !values.keys && '--keys <url de votre clé publique>',
    !url && 'OOTS_FRANCE_URL ou --url',
    !siret && 'OOTS_SIRET ou --siret',
    !signingKey && VARIABLE,
  ].filter(Boolean)
  if (missing.length > 0) {
    console.error(`Il manque : ${missing.join(', ')}.\n\n${USAGE}`)
    return 2
  }

  const { kid } = await importSigningKey(readSigningKey(signingKey))
  if (!(await checkPublishedKey(values.keys, kid))) return 1

  const oots = ootsFrance({ url, siret, signingKey })
  return (await checkRegistration(oots, url, siret)) ? 0 : 1
}

async function checkPublishedKey(url, kid) {
  let keySet
  try {
    const response = await fetch(url, { signal: AbortSignal.timeout(RESPONSE_TIMEOUT) })
    if (!response.ok) return failure(`Clé publique : ${url} répond ${response.status}.`)
    keySet = await response.json()
  } catch (error) {
    return failure(`Clé publique : ${url} est injoignable ou ne rend pas de JSON (${reason(error)}).`)
  }

  if (!Array.isArray(keySet?.keys) || !keySet.keys.some((key) => key?.kid === kid && key.use === 'sig')) {
    return failure(`Clé publique : ${url} ne publie pas sous use: sig la clé de ${VARIABLE}, dont le kid est ${kid}.`)
  }
  return success(`Clé publique : publiée à ${url}, sous le kid ${kid}.`)
}

const DIAGNOSES = {
  service_closed: () => "le contrat du requêteur est fermé sur ce déploiement : rien n'est à corriger de votre côté.",
  unknown_requester: (siret) =>
    `OOTS-France ne connaît pas le SIRET ${siret} : vérifiez OOTS_SIRET, ou faites inscrire ce SIRET.`,
  requester_keys_unreachable: () =>
    "OOTS-France ne lit pas vos clés à l'adresse que déclare votre inscription : elle doit être joignable depuis OOTS-France.",
  invalid_token: () =>
    "OOTS-France ne vérifie pas votre jeton : la clé publiée à l'adresse de votre inscription n'est pas celle " +
    `de ${VARIABLE}, ou OOTS_FRANCE_URL n'est pas exactement l'adresse du déploiement.`,
}

async function checkRegistration(oots, url, siret) {
  try {
    await oots.state(randomUUID())
  } catch (error) {
    if (error instanceof OotsError && error.code === 'unknown_exchange') {
      return success(`Inscription : OOTS-France connaît le SIRET ${siret} et vérifie un jeton signé de votre clé.`)
    }
    if (error instanceof OotsError) {
      const diagnosis = Object.hasOwn(DIAGNOSES, error.code ?? '') ? DIAGNOSES[error.code](siret) : `OOTS-France refuse la lecture : ${error.message}`
      return failure(`Inscription : ${diagnosis} (${[error.status, error.code].filter(Boolean).join(' ')})`)
    }
    if (unreachable(error)) {
      return failure(`Inscription : OOTS-France est injoignable à ${url} (${reason(error)}).`)
    }
    throw error
  }
  return failure("Inscription : OOTS-France a rendu l'état d'un échange qui ne peut pas exister.")
}

// What `fetch` throws when nothing answers, as opposed to a fault of the kit.
function unreachable(error) {
  return error.name === 'TimeoutError' || (error instanceof TypeError && error.message === 'fetch failed')
}

function reason(error) {
  return error.cause?.code ?? error.message
}

function success(line) {
  console.log(`OK     ${line}`)
  return true
}

function failure(line) {
  console.log(`ÉCHEC  ${line}`)
  return false
}

const [command, ...options] = process.argv.slice(2)

try {
  if (command === 'key') process.exitCode = await key()
  else if (command === 'check') process.exitCode = await check(options)
  else {
    console.error(USAGE)
    process.exitCode = 2
  }
} catch (error) {
  console.error(error.stack ?? error)
  if (error.cause) console.error('cause :', error.cause)
  process.exitCode = 1
}
