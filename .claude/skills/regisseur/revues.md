# Reviews en attente

Lu au § 2 de [`SKILL.md`](SKILL.md), quand le script dit `revues`, et chaque fois que quelque chose attend l'utilisateur ou qu'un travail se finit.

**La page est un seul artefact claude.ai, « Reviews en attente », tenu par [`review_inbox.py`](review_inbox.py).** Il garde les cartes dans `.claude/regisseur/review_inbox.json` et génère la page, sa forme, ses heures, son gel, la sortie des ✅ et la cloche : n'écris ni le HTML ni ce fichier, et ne relis pas la page. C'est le seul artefact de la session principale (les maquettes sont à `designer-ux`), et la seule page de ce qui attend l'utilisateur, ses tickets `[Human]` compris. Demandé par l'utilisateur le 2026-12-22, **OOTS-508 — Tenir la boîte de revue par des scripts : un fichier de cartes, une page générée, les ✅ qui sortent après une heure d'absence** ([OOTS-508](https://linear.app/pole-api/issue/OOTS-508)).

```sh
B="python3 $R/.claude/skills/regisseur/review_inbox.py"   # R : le checkout principal, comme pour reveil.py
$B ajouter --issue OOTS-<n> --titre "<titre de l'issue>" --texte "<ce qui est attendu, ta recommandation>" [--bloquant "<ce qui partira une fois le geste fait>"]
$B ajouter --section fait --issue OOTS-<n> --titre "<titre>" --texte "<PR fusionnée, verdict, adresses d'écran>"
$B cocher OOTS-<n> --decision "<ce que tu as fait de sa réponse>"
$B attendre-tiers OOTS-<n> --qui "<l'ouvrier, la CI, la Commission…>" --decision "<ce qu'on attend>"
$B humains OOTS-<a> OOTS-<b> …      # ses tickets [Human] ouverts, du plus au moins important
$B page                              # puis ce que ses lignes `publier` et `puis` disent
```

## Quand

- **La première fois de la session**, `mcp__claude-artifacts__guide` (topic `pages`).
- **Au moment où ça arrive** : un `ÉCRAN` et ses adresses, un `PLAN`, un `ARBITRAGE`, des `QUESTIONS`, une PR dont la fusion lui revient, des reliquats, une revue périodique due, un `BLOQUÉ`, l'`ARRÊT` vont en `ajouter` ; une PR fusionnée, un ouvrier lancé et son verdict, en `ajouter --section fait`. Jamais par `AskUserQuestion` en service : la question tient le tour ouvert, et plus aucun réveil ne part.
- **À sa réponse**, par commentaire ou par message : `cocher` ou `attendre-tiers` aussitôt, puis `page`. Une réponse par message se marque aussi par `reveil.py --revues-lues`.
- **À chaque publication**, `humains` d'abord, avec les tickets que Linear rend pour le label `Human`, ni `Done` ni `Canceled` ; le script dit ceux qui n'ont pas encore de carte.
- **Quand `reveil.py` dit `revues`**, `page`, puis ses lignes dans l'ordre : `publier`, `puis` avec la version que la publication a rendue, `cloche` pour la première ligne du message. Sur un conflit de version, `get_artifact` et republie.

## Ce qui reste à toi

- **Le texte de la carte** : ce qui est attendu et ta recommandation ; pour une carte bloquante, ce qu'elle retient.
- **La marque** : ✅ quand sa réponse est prise en compte ou le travail fini ; ⏳ quand on attend quelqu'un d'autre que lui (« pour oots-431, tu devrais mettre un emoji "en attente" plutôt que check », le 2026-12-22). Ce qui l'attend de nouveau, un écran retouché après sa validation par exemple, se rouvre par `ajouter` avec la même issue, jamais par ⏳ : le 2026-12-22, un écran à revalider rangé en ⏳ est resté trois heures hors de sa vue (**OOTS-514 — Empêcher qu'une carte de la boîte de revue qui attend l'utilisateur soit rangée en « on attend quelqu'un d'autre »**, [OOTS-514](https://linear.app/pole-api/issue/OOTS-514)).
- **Ne vide jamais la page de toi-même** : les ✅ sortent seuls après une heure d'absence, et `retirer` ne sert qu'à sa demande ou pour une carte ajoutée par erreur. Une question sur la page appelle une réponse, pas un geste (« j'ai posé une question pas demandé une action », le 2026-12-22).
- **Les fils** : réponds toujours dans le fil. **Un fil qui valide** — « v », « validé », « ok », « oui » à ta recommandation — **se résout** une fois la validation transmise (`cocher`, le ticket, l'agent qui l'attend) et ta réponse écrite : « tu PEUX resolve les commentaires quand c'est validé hein », puis « tu dois, même » (le 2026-12-23). **Un fil qui pose une question ou demande un changement reste ouvert**, même s'il valide aussi, et c'est lui qui le ferme : un fil résolu cache la réponse (« je vois pas tes réponses sur l'artifact de revue », le 2026-12-22).
