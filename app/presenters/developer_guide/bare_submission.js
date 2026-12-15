// La soumission du dossier, qui porte dans `oots_exchange` l'échange de chaque
// justificatif demandé : pour chacun, l'état relu et la référence comparée, puis
// la récupération du justificatif quand l'état porte `documentARetirerAvant`
// et que la route d'envoi ne l'a pas reçu.
app.post('/dossier', express.json(), async (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  for (const echange of [req.body?.oots_exchange].flat().filter(texte)) {
    const { refus, etat: lu } = await echangeDuDossier(echange, courante.reference)
    if (refus) return res.sendStatus(refus)
    if (!lu.documentARetirerAvant || recu(courante.reference, echange)) continue

    try {
      const { format, contenu } = await retirer(echange)
      joindre(courante.reference, { echange, conversation: lu.conversation, format, empreinte: empreinteDe(contenu) })
    } catch (erreur) {
      console.error('récupération du justificatif impossible :', erreur)
      return res.sendStatus(502)
    }
  }
  res.json(dossiers.get(courante.reference) ?? [])
})
