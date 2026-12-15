// Seule `unknown_exchange` dit l'échange étranger ; tout autre refus, ou un état
// illisible, est une panne à journaliser.
async function echangeDuDossier(echange, reference) {
  let lu
  try {
    lu = await etat(echange)
  } catch (erreur) {
    console.error("lecture de l'état impossible :", erreur)
    return { refus: 502 }
  }
  if (lu.statut === 404 && lu.corps?.code === 'unknown_exchange') return { refus: 403 }
  if (lu.statut !== 200 || !lu.corps) {
    console.error(`lecture de l'état refusée : ${lu.statut} ${lu.corps?.code ?? ''}`)
    return { refus: 502 }
  }
  if (lu.corps.reference !== reference) return { refus: 403 }
  return { etat: lu.corps }
}
