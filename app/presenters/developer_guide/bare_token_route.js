app.post('/oots/token', express.json({ limit: '16kb' }), async (req, res) => {
  const current = session(req)
  if (!current) return res.sendStatus(401)
  if (!text(current.reference)) return res.status(500).json({ code: 'missing_reference' })
  if (!REFERENCE.test(current.reference)) return res.status(500).json({ code: 'invalid_reference' })
  if (req.body === null || typeof req.body !== 'object' || Array.isArray(req.body)) {
    return res.status(400).json({ code: 'unreadable_body' })
  }
  res.setHeader('Cache-Control', 'no-store')

  if (req.body.exchange === undefined) {
    const identity = current.identity ?? {}
    if (!LEVELS.has(identity.acr)) return res.status(403).json({ code: 'level_not_attested' })
    if (![identity.family_name, identity.given_name, identity.birthdate].every(text)) {
      return res.status(500).json({ code: 'incomplete_identity' })
    }
    return res.json({ token: await beneficiaryToken({ identity, reference: current.reference }) })
  }
  if (!text(req.body.exchange)) return res.status(400).json({ code: 'unreadable_body' })

  // The token of an exchange is generated only for an exchange of the
  // session's case: the server reads its state again and compares the reference.
  const { refusal } = await exchangeOfCase(req.body.exchange, current.reference)
  if (refusal) return res.sendStatus(refusal)
  res.json({ token: await callToken(req.body.exchange) })
})
