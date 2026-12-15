// Handlers are plain `(req, res)` functions of `node:http`, which Express 5
// takes as they are: what Express adds is used when present, never required.

export class BodyTooLong extends Error {
  constructor(limit) {
    super(`Le corps dépasse ${limit} octets`)
    this.name = 'BodyTooLong'
  }
}

// A body announced too long is refused before a byte is read. One that
// overruns its announcement is drained to the end rather than abandoned:
// leaving the iterator destroys the socket, and the caller would never get
// its 413 out.
export async function readBytes(req, limit) {
  if (Buffer.isBuffer(req.body)) {
    if (req.body.byteLength > limit) throw new BodyTooLong(limit)
    return req.body
  }
  if (req.body !== undefined) {
    throw new TypeError('Le corps a déjà été analysé : ne placez pas un analyseur JSON ou de formulaire devant cette route')
  }
  if (Number(req.headers['content-length']) > limit) throw new BodyTooLong(limit)

  const chunks = []
  let size = 0
  for await (const chunk of req) {
    size += chunk.length
    if (size <= limit) chunks.push(chunk)
  }
  if (size > limit) throw new BodyTooLong(limit)
  return Buffer.concat(chunks)
}

// `undefined` for a body that does not parse, or is no JSON object.
export async function readJsonObject(req, limit) {
  let body = req.body
  if (body === undefined || Buffer.isBuffer(body) || typeof body === 'string') {
    const text = typeof body === 'string' ? body : (await readBytes(req, limit)).toString('utf8')
    try {
      body = JSON.parse(text)
    } catch {
      return undefined
    }
  }
  return isJsonObject(body) ? body : undefined
}

export function isJsonObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
}

export function respondJson(res, status, body) {
  res.statusCode = status
  res.setHeader('Content-Type', 'application/json; charset=utf-8')
  res.setHeader('Cache-Control', 'no-store')
  res.end(JSON.stringify(body))
}

export function respondEmpty(res, status) {
  res.statusCode = status
  res.end()
}

// `originalUrl` under Express, where a mounted router rewrites `url`.
export function queryParameters(req) {
  return new URL(req.originalUrl ?? req.url, 'http://server').searchParams
}
