// Only `unknown_exchange` says the exchange is foreign; any other refusal, or
// an unreadable state, is a failure to log.
async function exchangeOfCase(exchange, reference) {
  let read
  try {
    read = await state(exchange)
  } catch (error) {
    console.error("lecture de l'état impossible :", error)
    return { refusal: 502 }
  }
  if (read.status === 404 && read.body?.code === 'unknown_exchange') return { refusal: 403 }
  if (read.status !== 200 || !read.body) {
    console.error(`lecture de l'état refusée : ${read.status} ${read.body?.code ?? ''}`)
    return { refusal: 502 }
  }
  if (read.body.reference !== reference) return { refusal: 403 }
  return { state: read.body }
}
