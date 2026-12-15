import assert from 'node:assert/strict'
import { execFile } from 'node:child_process'
import { mkdtempSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { after, before, beforeEach, describe, it } from 'node:test'
import * as jose from 'jose'
import { ootsFrance } from '@oots-france/server'
import { start, fakeOots, SIRET } from './helpers.js'

const COMMAND = new URL('../bin/oots-france.js', import.meta.url).pathname

// Asynchronous on purpose: the fakes the command calls run in this process.
function run(args, { cwd, env = {} }) {
  return new Promise((resolve) => {
    execFile(process.execPath, [COMMAND, ...args], { cwd, env: { PATH: process.env.PATH, ...env } },
      (error, stdout, stderr) => resolve({ code: error?.code ?? 0, stdout, stderr }))
  })
}

function readKey(directory) {
  const line = readFileSync(join(directory, '.env'), 'utf8').match(/^OOTS_SIGNING_KEY='(.*)'$/m)
  return JSON.parse(line[1])
}

describe('oots-france key', () => {
  it('écrit dans .env une clé P-256 privée en JWK, dont le kit publie la partie publique', async () => {
    const directory = mkdtempSync(join(tmpdir(), 'oots-key-'))

    const { code, stdout } = await run(['key'], { cwd: directory })
    assert.equal(code, 0)

    const jwk = readKey(directory)
    assert.equal(jwk.kty, 'EC')
    assert.equal(jwk.crv, 'P-256')
    assert.ok(jwk.d)

    const oots = ootsFrance({ url: 'https://oots.example', siret: SIRET, signingKey: jwk })
    const server = await start(oots.publicKeys())
    try {
      const { keys } = await (await fetch(server.url)).json()
      assert.equal(keys[0].x, jwk.x)
      assert.ok(stdout.includes(keys[0].kid))
    } finally {
      await server.close()
    }
  })

  it("ajoute la clé à un .env existant sans rien y retirer, et le rend lisible de son seul propriétaire", async () => {
    const directory = mkdtempSync(join(tmpdir(), 'oots-key-'))
    writeFileSync(join(directory, '.env'), 'PORT=4100', { mode: 0o644 })

    await run(['key'], { cwd: directory })

    assert.match(readFileSync(join(directory, '.env'), 'utf8'), /^PORT=4100\nOOTS_SIGNING_KEY='/)
    assert.equal(statSync(join(directory, '.env')).mode & 0o777, 0o600)
  })

  it("ne prend pas pour la clé une ligne commentée ni une autre variable", async () => {
    const directory = mkdtempSync(join(tmpdir(), 'oots-key-'))
    writeFileSync(join(directory, '.env'), "# OOTS_SIGNING_KEY='old'\nOOTS_SIGNING_KEY_OLD=x\n")

    assert.equal((await run(['key'], { cwd: directory })).code, 0)
  })

  it('refuse de remplacer une clé que .env porte déjà', async () => {
    const directory = mkdtempSync(join(tmpdir(), 'oots-key-'))
    await run(['key'], { cwd: directory })
    const before = readFileSync(join(directory, '.env'), 'utf8')

    const { code } = await run(['key'], { cwd: directory })

    assert.equal(code, 1)
    assert.equal(readFileSync(join(directory, '.env'), 'utf8'), before)
  })
})

describe('oots-france check', () => {
  let directory, fake, keys, env

  before(async () => {
    directory = mkdtempSync(join(tmpdir(), 'oots-check-'))
    await run(['key'], { cwd: directory })
    const jwk = readKey(directory)
    const { d: _d, ...publicJwk } = jwk
    fake = await fakeOots({ providerPublicKey: () => jose.importJWK(publicJwk, 'ES256') })
    keys = await start(ootsFrance({ url: fake.url, siret: SIRET, signingKey: jwk }).publicKeys())
    env = { OOTS_FRANCE_URL: fake.url, OOTS_SIRET: SIRET }
  })

  after(async () => {
    await keys.close()
    await fake.close()
  })

  beforeEach(() => {
    fake.refusal = null
    fake.requests.length = 0
  })

  it("dit tout en ordre quand OOTS-France répond unknown_exchange, sans rien demander d'autre qu'une lecture", async () => {
    const { code, stdout } = await run(['check', '--keys', keys.url], { cwd: directory, env })

    assert.equal(code, 0, stdout)
    assert.match(stdout, /^OK {5}Clé publique/m)
    assert.match(stdout, new RegExp(`^OK {5}Inscription : OOTS-France connaît le SIRET ${SIRET}`, 'm'))
    assert.deepEqual(fake.requests.map((request) => request.method), ['GET'])
  })

  it("fait échouer la ligne du SIRET quand OOTS-France ne le connaît pas", async () => {
    fake.refusal = { status: 403, code: 'unknown_requester' }

    const { code, stdout } = await run(['check', '--keys', keys.url], { cwd: directory, env })

    assert.equal(code, 1)
    assert.match(stdout, new RegExp(`^ÉCHEC  Inscription : OOTS-France ne connaît pas le SIRET ${SIRET}`, 'm'))
    assert.deepEqual(fake.requests.map((request) => request.method), ['GET'])
  })

  it('dit le service fermé', async () => {
    fake.refusal = { status: 501, code: 'service_closed' }

    const { code, stdout } = await run(['check', '--keys', keys.url], { cwd: directory, env })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Inscription : le contrat du requêteur est fermé/m)
  })

  it('dit la clé publiée différente de celle qu\'OOTS-France lit, sur un invalid_token', async () => {
    fake.refusal = { status: 401, code: 'invalid_token' }

    const { code, stdout } = await run(['check', '--keys', keys.url], { cwd: directory, env })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Inscription : OOTS-France ne vérifie pas votre jeton/m)
  })

  it("ne dit pas l'inscription en ordre sur un 404 qui n'est pas unknown_exchange", async () => {
    fake.refusal = { status: 404 }

    const { code, stdout } = await run(['check', '--keys', keys.url], { cwd: directory, env })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Inscription : OOTS-France refuse la lecture/m)
  })

  it("dit OOTS-France injoignable à une adresse où rien n'écoute", async () => {
    const closed = await start(() => {})
    await closed.close()

    const { code, stdout } = await run(['check', '--keys', keys.url],
      { cwd: directory, env: { ...env, OOTS_FRANCE_URL: closed.url } })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Inscription : OOTS-France est injoignable/m)
  })

  it('dit ce qui manque, en code 2, sans rien demander', async () => {
    const { code, stderr } = await run(['check'], { cwd: mkdtempSync(join(tmpdir(), 'oots-empty-')) })

    assert.equal(code, 2)
    assert.match(stderr, /--keys .*OOTS_FRANCE_URL.*OOTS_SIRET.*OOTS_SIGNING_KEY/)
  })

  it("fait échouer la ligne de la clé quand l'adresse donnée ne la publie pas", async () => {
    const { code, stdout } = await run(['check', '--keys', `${fake.url}/auth/public_keys`], { cwd: directory, env })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Clé publique : .* ne publie pas sous use: sig la clé de OOTS_SIGNING_KEY/m)
    assert.doesNotMatch(stdout, /Inscription/)
  })
})
