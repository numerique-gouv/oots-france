// Handlers are plain `(req, res)` functions of `node:http`, which Express 5
// takes as they are: what Express adds is used when present, never required.

export class CorpsTropLong extends Error {
  constructor(limite) {
    super(`Le corps dépasse ${limite} octets`)
    this.name = 'CorpsTropLong'
  }
}

// A body announced too long is refused before a byte is read. One that
// overruns its announcement is drained to the end rather than abandoned:
// leaving the iterator destroys the socket, and the caller would never get
// its 413 out.
export async function lireOctets(req, limite) {
  if (Buffer.isBuffer(req.body)) {
    if (req.body.byteLength > limite) throw new CorpsTropLong(limite)
    return req.body
  }
  if (req.body !== undefined) {
    throw new TypeError('Le corps a déjà été analysé : ne placez pas un analyseur JSON ou de formulaire devant cette route')
  }
  if (Number(req.headers['content-length']) > limite) throw new CorpsTropLong(limite)

  const morceaux = []
  let taille = 0
  for await (const morceau of req) {
    taille += morceau.length
    if (taille <= limite) morceaux.push(morceau)
  }
  if (taille > limite) throw new CorpsTropLong(limite)
  return Buffer.concat(morceaux)
}

// `undefined` for a body that does not parse, or is no JSON object.
export async function lireObjetJson(req, limite) {
  let corps = req.body
  if (corps === undefined || Buffer.isBuffer(corps) || typeof corps === 'string') {
    const texte = typeof corps === 'string' ? corps : (await lireOctets(req, limite)).toString('utf8')
    try {
      corps = JSON.parse(texte)
    } catch {
      return undefined
    }
  }
  return estObjetJson(corps) ? corps : undefined
}

export function estObjetJson(valeur) {
  return valeur !== null && typeof valeur === 'object' && !Array.isArray(valeur)
}

export function repondreJson(res, statut, corps) {
  res.statusCode = statut
  res.setHeader('Content-Type', 'application/json; charset=utf-8')
  res.setHeader('Cache-Control', 'no-store')
  res.end(JSON.stringify(corps))
}

export function repondreVide(res, statut) {
  res.statusCode = statut
  res.end()
}

// `originalUrl` under Express, where a mounted router rewrites `url`.
export function parametresDeRequete(req) {
  return new URL(req.originalUrl ?? req.url, 'http://serveur').searchParams
}
