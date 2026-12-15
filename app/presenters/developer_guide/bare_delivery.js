// The delivery, in two steps. First the signature, against the `sig` key of
// OOTS-France, in ES256 and not in the algorithm the header would announce,
// and the signed exchange and conversation against those of the address —
// before the body is read, the signed payload being attached to the header.
async function verifySignature(req, res, next) {
  try {
    const { payload } = await jose.compactVerify(req.get('Oots-Signature') ?? '',
      (header) => ootsKey('sig', 'ES256', header.kid), { algorithms: ['ES256'] })
    const signed = JSON.parse(new TextDecoder().decode(payload))
    const { exchange, conversation } = req.query
    if (!exchange || !conversation || signed?.exchange !== exchange || signed.conversation !== conversation) {
      console.warn("envoi refusé : échange ou conversation de l'adresse différents de ceux signés")
      return res.sendStatus(401)
    }
    res.locals.signed = signed
    next()
  } catch (error) {
    // Only what proves the delivery invalid is worth a 401; as long as the keys
    // of OOTS-France do not work, 503; the rest is a failure on this side, and
    // its 500 has the delivery made again.
    if (error instanceof jose.errors.JOSEError || error instanceof SyntaxError) {
      console.warn('envoi refusé :', error.message)
      return res.sendStatus(401)
    }
    console.error('envoi non vérifié :', error)
    res.sendStatus(error instanceof UnreadableKeySet ? 503 : 500)
  }
}

// Then the signed digest against the body received.
app.post('/oots/document', deliveryLimit, verifySignature, express.raw({ type: '*/*', limit: '20mb' }), (req, res) => {
  const { signed } = res.locals
  const digest = digestOf(req.body)
  if (signed.digest !== digest) {
    console.warn('envoi refusé : empreinte signée différente de celle du corps reçu')
    return res.sendStatus(401)
  }

  attach(signed.reference, { exchange: signed.exchange, conversation: signed.conversation, format: req.get('Content-Type'), digest })
  res.sendStatus(204)
})
