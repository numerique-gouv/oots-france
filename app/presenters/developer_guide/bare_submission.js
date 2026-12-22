// The submission of the case: the form of the page, sent as
// `multipart/form-data` and read by the `Response` of Node, with no other
// library. Each card adds its own `oots_exchange`, which carries its exchanges
// separated by a space. Every state is read again and its reference compared
// before anything is retrieved, so that a refused case retrieves nothing; then
// each evidence is retrieved when the state carries `heldUntil` and the
// delivery route did not receive it.
// The session is checked before the form, up to 20 MB, is read.
const signedIn = (req, res, next) => (session(req) ? next() : res.sendStatus(401))

app.post('/case', signedIn, express.raw({ type: 'multipart/form-data', limit: '20mb' }), async (req, res) => {
  const current = session(req)
  // A body in any other type would read as an empty form, without `oots_exchange`.
  if (!req.is('multipart/form-data')) return res.status(400).json({ code: 'unreadable_body' })
  const form = await new Response(req.body, { headers: { 'Content-Type': req.get('Content-Type') } }).formData()
    .catch((error) => { console.warn('dossier refusé, formulaire illisible :', error.message); return null })
  if (!form) return res.status(400).json({ code: 'unreadable_body' })
  const exchanges = form.getAll('oots_exchange').filter(text).flatMap((value) => value.split(' ')).filter(text)

  const reads = []
  for (const exchange of exchanges) {
    const { refusal, state: read } = await exchangeOfCase(exchange, current.reference)
    if (refusal) return res.sendStatus(refusal)
    reads.push({ exchange, read })
  }

  for (const { exchange, read } of reads) {
    if (!read.heldUntil || received(current.reference, exchange)) continue

    try {
      const { format, content } = await retrieve(exchange)
      attach(current.reference, { exchange, conversation: read.conversation, format, digest: digestOf(content) })
    } catch (error) {
      console.error('récupération du justificatif impossible :', error)
      return res.sendStatus(502)
    }
  }
  res.json(cases.get(current.reference) ?? [])
})
