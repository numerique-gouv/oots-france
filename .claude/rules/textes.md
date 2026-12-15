---
paths:
  - "**/config/locales/**"
  - "**/docs/**"
  - "**/README.md"
  - "**/app/views/**"
  - "**/app/components/**"
  - "**/.claude/captures/**/*.html"
---

# A text a human reads sounds like a human wrote it

Every sentence a person reads — a locale, a page of `docs/`, a README, a mockup, a PR, a Linear issue, an agent's report — is written as a colleague would say it out loud: the common word, the plain turn of phrase. The user refuses the literary or calqued word even when it is correct, because it reads as machine-written: on 2026-12-14, on the `/developpeurs` pages of **OOTS-353 — Ouvre sur le site public les pages /developpeurs et son guide d'intégration** ([#513](https://github.com/numerique-gouv/oots-france/pull/513)), « *certaines phrases ne sont pas naturelles et font trop IA. "Engendrez votre clé", c'est pas bon* ». The test: **would a French developer write this word in an email to a colleague?** If not, take the one they would.

The corrections the user validated that day, to copy in kind:

| Not this | This |
| --- | --- |
| Engendrez votre clé | Générez votre clé |
| sceller un jeton | générer un jeton |
| retirer le justificatif | récupérer le justificatif |
| la remise | l'envoi |
| un cadre | une iframe |
| Comment les pièces s'assemblent | Vue d'ensemble |
| Ce qui reste à vous | Ce qui reste à votre charge |
| Ce qu'une réponse en erreur porte, et quoi faire | Codes d'erreur et conduite à tenir |
| C'est tout ce que votre page porte | Votre page n'a besoin de rien d'autre |
| Placez cette route derrière la session de votre portail : c'est elle qui empêche qui que ce soit de faire sceller l'identité d'un autre | Protégez cette route par la session de votre portail : c'est ce qui empêche quiconque d'obtenir un jeton au nom d'un autre usager |

The cases that recur:

- **A rare verb where a common one exists**: *engendrer*, *sceller*, *remettre*, *retirer*, and *porter* for what a message, a page or a field contains or says.
- **A heading written as a sentence or a riddle.** A heading of a page or of a public document is the name of a section one would find in any technical documentation: *Vue d'ensemble*, *Prérequis*, *Codes d'erreur*.
- **A sentence turned around for effect** — « c'est elle qui… », « c'est tout ce que… », « qui que ce soit » — where the plain order says it: subject, verb, what it does.
- **An image instead of the thing**: « un cadre » for an iframe, « les pièces » for the components. The technical word a developer already knows is the plain word for them.

## The turns that read as Claude

A word can be plain and the sentence still sound machine-made. The user named the shape himself on 2026-12-15, « *la formulation "x ne fait pas y : il fait z", c'est typiquement Claude* », and gave [claudisms.ai](https://claudisms.ai/) as the list to work from ([Markdown version](https://claudisms.ai/claudisms.md)). That list is in English; read it there. What follows are its French counterparts, each with a sentence found in this repository and what a colleague would write instead.

**The five sentences the user corrected on 2026-12-15:**

| Before | Kept by the user | What was wrong |
| --- | --- | --- |
| Version du chargeur de la carte : la lire à un seul endroit, plus dans les vues | Ne plus recopier la version du chargeur dans les vues | Note-taking with an implied « et non » (« plus dans les vues »), and a verb that describes the code (« lire ») instead of the goal |
| [Human] N'exposer de Domibus que le MSH | [Human] Ne publier de Domibus que son point de réception des messages | An insider's acronym, and a developer's verb |
| … redonne au contrat les réponses que la mémoire garde, comme aujourd'hui | … redonne au contrat les réponses en mémoire … | A relative clause with a useless verb that makes the memory act; « en X » or « de X » says it without a verb |
| Ce que le relancer ne fait **pas**, c'est compléter un `.env*` déjà là : ces fichiers ne sont pas versionnés, et une valeur locale ne se devine pas. | Si un `.env*` existe déjà, relancer la commande ne le complète pas : ajoutez vous-même les variables qui manquent. | A cleft sentence for emphasis, doubled with bold; a noun made of an infinitive (« le relancer »); a maxim where the action to take should be |
| La clé qui les déchiffre ne se versionne pas : elle se pose dans `config/credentials/development.key`, que `.gitignore` exclut, ou dans `RAILS_MASTER_KEY` de qui lance la pile, que `docker-compose.yml` relaie aux conteneurs, et se demande à qui la détient. | La clé qui déchiffre ces identifiants n'est pas versionnée. Demandez-la à quelqu'un qui l'a, puis mettez-la au choix dans `config/credentials/development.key` (ignoré par git) ou dans la variable `RAILS_MASTER_KEY` avant de lancer la pile. | A string of passive reflexives (« se versionne », « se pose », « se demande ») that hide who acts; « de qui… », « à qui la détient »; stacked relative clauses that explain the mechanism before the action; the first thing to do (ask for the key) said last |

**The turns, with one sentence of this repository each:**

- **The corrective antithesis**: « X ne fait pas Y : il fait Z », « ce n'est pas X, c'est Y », « non pas X mais Y », « Ce que X ne fait pas, c'est Y ». It corrects an idea the reader did not have. Say what X does; name Y only when the reader is likely to believe it. *Il ne résume pas leur contenu : il dit quel chapitre répond à quelle question* (`docs/carte_des_tdd.md`) → *Il dit quel chapitre répond à quelle question.*
- **Metaphors of place and motion** — *porte*, *tient*, *vit*, *pèse*, *mord*, *tombe*, *remonte*, *rend la main*, *que X garde*. Say what happens. *Le texte des chapitres vit sur le wiki ; tout ce qui est exécutable vit dans Git* (`docs/carte_des_tdd.md`) → *Le texte des chapitres est sur le wiki ; tout ce qui s'exécute est dans Git.*
- **Announcing that something matters or is right** — « ce qui compte », « le seul X qui », « tout le X », « la bonne question », « ça vaut le coup de ». Say the thing. *C'est le changement de fond. En 1.2, …* (`docs/versions_tdd.md`) → *En 1.2, …*
- **The maxim at the end of a sentence**, which repeats the point instead of giving the action. *Le journal n'y est jamais relu : il est une trace, pas un état.* (`docs/journal_des_echanges.md`) → *Le journal n'y est jamais relu.*
- **Lists of « bold term: explanation »** where prose would do, and a summary in bullets at the end. A list is for items of the same kind a reader looks up; an argument is a paragraph. a bullet *« **Une infobulle ⓘ ne se capture pas** : elle se ferme quand… »* (`docs/configurer_les_annuaires_via_l_interface.md`) → *Une infobulle ⓘ se ferme dès que l'outil de capture prend la main : …*
- **Em dashes as rhythm**, and several in one sentence. One pair for an aside is French typography; a second pair, or a dash where a comma or a full stop goes, is a tic. *dérivés de leurs templates — qui portent, variable par variable, la valeur d'un poste de développement — et quatre clés* (`README.md`) → *dérivés de leurs templates, qui donnent pour chaque variable la valeur d'un poste de développement, et quatre clés*
- **Announcing the structure or the transition** — « trois choses », « deux issues », « voici où… », « passons à… ». Give the items. *Deux issues. Garder ses données : …* (`README.md`) → *Pour garder vos données : …*
- **Absolutes nobody can check** — « personne ne… », « jamais », « tout le monde… ». *une question à laquelle personne ne répond* (`plan-issue/soumettre.md`) → *une question qui reste souvent sans réponse*. A « jamais » that states a rule (« ne lance jamais… ») is an order, not this tic.
- **« honnêtement »**, « pour être franc », applied to what one asserts oneself. None in the repository on 2026-12-15; keep it that way.

The fifth correction adds four more that come together in explanatory prose: **passive reflexives** in a row (« se pose », « se demande ») where a person acts, **« de qui… », « à qui la détient »** for « de la personne qui… », **a noun made of an infinitive** (« le relancer »), and **the action last** after the explanation of the mechanism. A sentence that tells the reader what to do starts with the action, in the imperative, and explains after if it must.

`python3 .claude/agents/spec-nerd/scripts/relire-le-jet.py --langue <file>` flags what a regular expression can find: the rare verbs and the turned-around phrases listed in the first part of this file, the antithesis, a sentence with more than one pair of em dashes, « honnêtement », « de qui / à qui » before a verb. The other turns are found by reading.

**A term of [docs/glossaire.md](../../docs/glossaire.md) that sounds wrong is renamed in the glossary, never dodged with a synonym in one text.** The glossary rule of `CLAUDE.md` stands: one notion, one name, everywhere. When that name is the unnatural word, the fix is to change the name — in the glossary, and with it in every text that uses it — in its own change, and to say so as a leftover if it is not yours to make. **OOTS-411 — Aligner `docs/openapi.yml` et le glossaire sur le vocabulaire des pages /developpeurs** ([OOTS-411](https://linear.app/pole-api/issue/OOTS-411)) does exactly that for *retrait*, *remise* and *sceller* after the `/developpeurs` pages; it is not redone elsewhere. The glossary names notions; the verbs around them are not glossary terms, and follow this rule alone. Identifiers in the code, the Node kit's API and the values the TDD fix word for word do not change for it.
