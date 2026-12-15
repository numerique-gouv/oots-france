// 1. Votre clé publique, où OOTS-France vérifie vos jetons.
app.get('/auth/cles_publiques', oots.clesPubliques())

// Tient lieu du retour de FranceConnect+ : la connexion reste celle de votre
// portail. `identite` porte les claims de l'ID Token et du UserInfo, dont `acr`.
app.post('/connexion', express.json(), (req, res) => {
  const id = randomUUID()
  sessions.set(id, { identite: req.body.identite, reference: req.body.reference })
  res.setHeader('Set-Cookie', `session=${id}; HttpOnly; SameSite=Lax; Path=/`)
  res.sendStatus(204)
})

// 2. Le jeton d'une session, que la page de votre portail demande avec le cookie de l'usager.
app.post('/oots/jeton', oots.jeton(session))

// 3. Le justificatif, poussé par OOTS-France et vérifié avant que la fonction
// soit appelée.
app.post('/oots/document', limiteDeRemises, oots.reception(async ({ reference, echange, conversation, format, contenu }) => {
  joindre(reference, { echange, conversation, format, empreinte: empreinteDe(contenu) })
}))

// 4. La soumission du dossier, qui porte dans `oots_exchange` l'échange de chaque
// justificatif demandé. OOTS-France garde chaque justificatif vingt-quatre
// heures, envoyé ou non : le serveur relit l'état, vérifie que l'échange est
// celui du dossier de la session, et récupère le justificatif quand l'état porte
// `documentARetirerAvant` et que la route d'envoi ne l'a pas reçu — sans
// adresse de réception inscrite, ou quand l'envoi a échoué.
app.post('/dossier', express.json(), async (req, res) => {
  const courante = session(req)
  if (!courante) return res.sendStatus(401)

  for (const echange of [req.body?.oots_exchange].flat().filter((valeur) => typeof valeur === 'string' && valeur !== '')) {
    try {
      const etat = await oots.etat(echange)
      if (etat.reference !== courante.reference) return res.sendStatus(403)
      if (!etat.documentARetirerAvant || recu(courante.reference, echange)) continue

      const { format, contenu } = await oots.retirer(echange)
      joindre(courante.reference, { echange, conversation: etat.conversation, format, empreinte: empreinteDe(contenu) })
    } catch (erreur) {
      if (erreur instanceof ErreurOots && erreur.code === 'unknown_exchange') return res.sendStatus(403)
      console.error('récupération du justificatif impossible :', erreur)
      return res.sendStatus(502)
    }
  }
  res.json(dossiers.get(courante.reference) ?? [])
})
