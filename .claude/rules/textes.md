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

**A term of [docs/glossaire.md](../../docs/glossaire.md) that sounds wrong is renamed in the glossary, never dodged with a synonym in one text.** The glossary rule of `CLAUDE.md` stands: one notion, one name, everywhere. When that name is the unnatural word, the fix is to change the name — in the glossary, and with it in every text that uses it — in its own change, and to say so as a leftover if it is not yours to make. **OOTS-411 — Aligner `docs/openapi.yml` et le glossaire sur le vocabulaire des pages /developpeurs** ([OOTS-411](https://linear.app/pole-api/issue/OOTS-411)) does exactly that for *retrait*, *remise* and *sceller* after the `/developpeurs` pages; it is not redone elsewhere. The glossary names notions; the verbs around them are not glossary terms, and follow this rule alone. Identifiers in the code, the Node kit's API and the values the TDD fix word for word do not change for it.
