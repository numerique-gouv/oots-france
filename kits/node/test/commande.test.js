import assert from 'node:assert/strict'
import { execFile } from 'node:child_process'
import { mkdtempSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { after, before, beforeEach, describe, it } from 'node:test'
import * as jose from 'jose'
import { ootsFrance } from '@oots-france/serveur'
import { demarrer, fauxOots, SIRET } from './aide.js'

const COMMANDE = new URL('../bin/oots-france.js', import.meta.url).pathname

// Asynchronous on purpose: the fakes the command calls run in this process.
function jouer(args, { cwd, env = {} }) {
  return new Promise((resolve) => {
    execFile(process.execPath, [COMMANDE, ...args], { cwd, env: { PATH: process.env.PATH, ...env } },
      (erreur, stdout, stderr) => resolve({ code: erreur?.code ?? 0, stdout, stderr }))
  })
}

function lireCle(repertoire) {
  const ligne = readFileSync(join(repertoire, '.env'), 'utf8').match(/^OOTS_CLE_SIGNATURE='(.*)'$/m)
  return JSON.parse(ligne[1])
}

describe('oots-france cle', () => {
  it('écrit dans .env une clé P-256 privée en JWK, dont le kit publie la partie publique', async () => {
    const repertoire = mkdtempSync(join(tmpdir(), 'oots-cle-'))

    const { code, stdout } = await jouer(['cle'], { cwd: repertoire })
    assert.equal(code, 0)

    const jwk = lireCle(repertoire)
    assert.equal(jwk.kty, 'EC')
    assert.equal(jwk.crv, 'P-256')
    assert.ok(jwk.d)

    const oots = ootsFrance({ adresse: 'https://oots.example', siret: SIRET, cleSignature: jwk })
    const serveur = await demarrer(oots.clesPubliques())
    try {
      const { keys } = await (await fetch(serveur.adresse)).json()
      assert.equal(keys[0].x, jwk.x)
      assert.ok(stdout.includes(keys[0].kid))
    } finally {
      await serveur.fermer()
    }
  })

  it("ajoute la clé à un .env existant sans rien y retirer, et le rend lisible de son seul propriétaire", async () => {
    const repertoire = mkdtempSync(join(tmpdir(), 'oots-cle-'))
    writeFileSync(join(repertoire, '.env'), 'PORT=4100', { mode: 0o644 })

    await jouer(['cle'], { cwd: repertoire })

    assert.match(readFileSync(join(repertoire, '.env'), 'utf8'), /^PORT=4100\nOOTS_CLE_SIGNATURE='/)
    assert.equal(statSync(join(repertoire, '.env')).mode & 0o777, 0o600)
  })

  it("ne prend pas pour la clé une ligne commentée ni une autre variable", async () => {
    const repertoire = mkdtempSync(join(tmpdir(), 'oots-cle-'))
    writeFileSync(join(repertoire, '.env'), "# OOTS_CLE_SIGNATURE='ancienne'\nOOTS_CLE_SIGNATURE_ANCIENNE=x\n")

    assert.equal((await jouer(['cle'], { cwd: repertoire })).code, 0)
  })

  it('refuse de remplacer une clé que .env porte déjà', async () => {
    const repertoire = mkdtempSync(join(tmpdir(), 'oots-cle-'))
    await jouer(['cle'], { cwd: repertoire })
    const avant = readFileSync(join(repertoire, '.env'), 'utf8')

    const { code } = await jouer(['cle'], { cwd: repertoire })

    assert.equal(code, 1)
    assert.equal(readFileSync(join(repertoire, '.env'), 'utf8'), avant)
  })
})

describe('oots-france verifier', () => {
  let repertoire, faux, cles, env

  before(async () => {
    repertoire = mkdtempSync(join(tmpdir(), 'oots-verifier-'))
    await jouer(['cle'], { cwd: repertoire })
    const jwk = lireCle(repertoire)
    const { d: _d, ...publique } = jwk
    faux = await fauxOots({ clePubliqueDuFournisseur: () => jose.importJWK(publique, 'ES256') })
    cles = await demarrer(ootsFrance({ adresse: faux.adresse, siret: SIRET, cleSignature: jwk }).clesPubliques())
    env = { OOTS_FRANCE_URL: faux.adresse, OOTS_SIRET: SIRET }
  })

  after(async () => {
    await cles.fermer()
    await faux.fermer()
  })

  beforeEach(() => {
    faux.refus = null
    faux.requetes.length = 0
  })

  it("dit tout en ordre quand OOTS-France répond demande_inconnue, sans rien demander d'autre qu'une lecture", async () => {
    const { code, stdout } = await jouer(['verifier', '--cles', cles.adresse], { cwd: repertoire, env })

    assert.equal(code, 0, stdout)
    assert.match(stdout, /^OK {5}Clé publique/m)
    assert.match(stdout, new RegExp(`^OK {5}Inscription : OOTS-France connaît le SIRET ${SIRET}`, 'm'))
    assert.deepEqual(faux.requetes.map((requete) => requete.methode), ['GET'])
  })

  it("fait échouer la ligne du SIRET quand OOTS-France ne le connaît pas", async () => {
    faux.refus = { statut: 403, code: 'requeteur_inconnu' }

    const { code, stdout } = await jouer(['verifier', '--cles', cles.adresse], { cwd: repertoire, env })

    assert.equal(code, 1)
    assert.match(stdout, new RegExp(`^ÉCHEC  Inscription : OOTS-France ne connaît pas le SIRET ${SIRET}`, 'm'))
    assert.deepEqual(faux.requetes.map((requete) => requete.methode), ['GET'])
  })

  it('dit le service fermé', async () => {
    faux.refus = { statut: 501, code: 'service_ferme' }

    const { code, stdout } = await jouer(['verifier', '--cles', cles.adresse], { cwd: repertoire, env })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Inscription : le contrat du requêteur est fermé/m)
  })

  it('dit la clé publiée différente de celle qu\'OOTS-France lit, sur un jeton_invalide', async () => {
    faux.refus = { statut: 401, code: 'jeton_invalide' }

    const { code, stdout } = await jouer(['verifier', '--cles', cles.adresse], { cwd: repertoire, env })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Inscription : OOTS-France ne vérifie pas votre jeton/m)
  })

  it("ne dit pas l'inscription en ordre sur un 404 qui n'est pas demande_inconnue", async () => {
    faux.refus = { statut: 404 }

    const { code, stdout } = await jouer(['verifier', '--cles', cles.adresse], { cwd: repertoire, env })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Inscription : OOTS-France refuse la lecture/m)
  })

  it("dit OOTS-France injoignable à une adresse où rien n'écoute", async () => {
    const ferme = await demarrer(() => {})
    await ferme.fermer()

    const { code, stdout } = await jouer(['verifier', '--cles', cles.adresse],
      { cwd: repertoire, env: { ...env, OOTS_FRANCE_URL: ferme.adresse } })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Inscription : OOTS-France est injoignable/m)
  })

  it('dit ce qui manque, en code 2, sans rien demander', async () => {
    const { code, stderr } = await jouer(['verifier'], { cwd: mkdtempSync(join(tmpdir(), 'oots-vide-')) })

    assert.equal(code, 2)
    assert.match(stderr, /--cles .*OOTS_FRANCE_URL.*OOTS_SIRET.*OOTS_CLE_SIGNATURE/)
  })

  it("fait échouer la ligne de la clé quand l'adresse donnée ne la publie pas", async () => {
    const { code, stdout } = await jouer(['verifier', '--cles', `${faux.adresse}/auth/cles_publiques`], { cwd: repertoire, env })

    assert.equal(code, 1)
    assert.match(stdout, /^ÉCHEC {2}Clé publique : .* ne publie pas sous use: sig la clé de OOTS_CLE_SIGNATURE/m)
    assert.doesNotMatch(stdout, /Inscription/)
  })
})
