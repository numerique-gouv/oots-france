// Le justificatif qu'OOTS-France garde vingt-quatre heures, envoyé ou non, et
// rend à chaque appel jusque-là : sous un jeton d'appel sans `echange`, celui du
// serveur.
async function retirer(echange) {
  const reponse = await fetch(`${OOTS}/api/v1/demandes/${encodeURIComponent(echange)}/document`, {
    headers: { Authorization: `Bearer ${await jetonDAppel()}` },
    signal: AbortSignal.timeout(DELAI),
  })
  if (reponse.status !== 200) {
    const corps = await reponse.json().catch(() => null)
    throw new Error(`récupération refusée : ${reponse.status} ${corps?.code ?? ''}`)
  }
  return { format: reponse.headers.get('content-type'), contenu: Buffer.from(await reponse.arrayBuffer()) }
}
