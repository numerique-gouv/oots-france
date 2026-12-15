// The submission of the case, whose `oots_exchange` carries the exchange of each
// evidence requested: for each, the state read again and the reference
// compared, then the evidence retrieved when the state carries `heldUntil` and
// the delivery route did not receive it.
app.post('/case', express.json(), async (req, res) => {
  const current = session(req)
  if (!current) return res.sendStatus(401)

  for (const exchange of [req.body?.oots_exchange].flat().filter(text)) {
    const { refusal, state: read } = await exchangeOfCase(exchange, current.reference)
    if (refusal) return res.sendStatus(refusal)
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
