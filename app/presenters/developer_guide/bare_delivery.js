// La remise, en deux temps. D'abord la signature, contre la clé `sig`
// d'OOTS-France, en ES256 et pas dans l'algorithme que l'en-tête annoncerait,
// et l'échange et la conversation signés contre ceux de l'adresse — avant de
// lire le corps, la charge signée étant jointe à l'en-tête.
async function verifierSignature(req, res, suite) {
  try {
    const { payload } = await jose.compactVerify(req.get('Oots-Signature') ?? '',
      (entete) => cleOots('sig', 'ES256', entete.kid), { algorithms: ['ES256'] })
    const charge = JSON.parse(new TextDecoder().decode(payload))
    const { echange, conversation } = req.query
    if (!echange || !conversation || charge?.echange !== echange || charge.conversation !== conversation) {
      console.warn("remise refusée : échange ou conversation de l'adresse différents de ceux signés")
      return res.sendStatus(401)
    }
    res.locals.charge = charge
    suite()
  } catch (erreur) {
    // Seul ce qui prouve la remise mauvaise vaut 401 ; tant que les clés
    // d'OOTS-France ne servent pas, 503 ; le reste est une panne d'ici, et son
    // 500 fait renvoyer la remise.
    if (erreur instanceof jose.errors.JOSEError || erreur instanceof SyntaxError) {
      console.warn('remise refusée :', erreur.message)
      return res.sendStatus(401)
    }
    console.error('remise non vérifiée :', erreur)
    res.sendStatus(erreur instanceof JeuIllisible ? 503 : 500)
  }
}

// Puis l'empreinte signée contre le corps reçu.
app.post('/oots/document', limiteDeRemises, verifierSignature, express.raw({ type: '*/*', limit: '20mb' }), (req, res) => {
  const { charge } = res.locals
  const empreinte = empreinteDe(req.body)
  if (charge.empreinte !== empreinte) {
    console.warn('remise refusée : empreinte signée différente de celle du corps reçu')
    return res.sendStatus(401)
  }

  joindre(charge.reference, { echange: charge.echange, conversation: charge.conversation, format: req.get('Content-Type'), empreinte })
  res.sendStatus(204)
})
