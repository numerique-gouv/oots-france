app.post('/oots/jeton', express.json({ limit: '16kb' }), async (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)
  if (!texte(courante.reference)) return res.status(500).json({ code: 'reference_manquante' })
  if (!REFERENCE.test(courante.reference)) return res.status(500).json({ code: 'reference_invalide' })
  if (req.body === null || typeof req.body !== 'object' || Array.isArray(req.body)) {
    return res.status(400).json({ code: 'unreadable_body' })
  }
  res.setHeader('Cache-Control', 'no-store')

  if (req.body.echange === undefined) {
    const identite = courante.identite ?? {}
    if (!NIVEAUX.has(identite.acr)) return res.status(403).json({ code: 'niveau_non_atteste' })
    if (![identite.family_name, identite.given_name, identite.birthdate].every(texte)) {
      return res.status(500).json({ code: 'identite_incomplete' })
    }
    return res.json({ jeton: await jetonDuBeneficiaire({ identite, reference: courante.reference }) })
  }
  if (!texte(req.body.echange)) return res.status(400).json({ code: 'unreadable_body' })

  // Le jeton d'un échange n'est généré que pour un échange du dossier de la
  // session : le serveur relit son état et compare la référence.
  const { refus } = await echangeDuDossier(req.body.echange, courante.reference)
  if (refus) return res.sendStatus(refus)
  res.json({ jeton: await jetonDAppel(req.body.echange) })
})
