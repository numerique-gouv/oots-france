# Les revues de 10 h, 14 h et 19 h, et la file qu'elles montrent

Lu au § 2 de [`SKILL.md`](SKILL.md), quand le script dit `revue à publier`, et chaque fois que quelque chose attend l'utilisateur.

## La revue de 10 h, 14 h et 19 h

Quand le script dit `revue à publier pour <heure>, ce qui s'est passé depuis <instant>`, **tu publies la revue toi-même**, en artefact claude.ai : c'est le seul artefact de la session principale, les maquettes restant à `designer-ux`. **Une revue préparée en avance se publie aussitôt, avec sa cloche**, sans attendre son heure ([`SKILL.md`](SKILL.md) § 2) ; si quelque chose change d'ici là, republie-la, sans nouvelle cloche sauf si une chose nouvelle attend l'utilisateur (l'utilisateur, le 2026-12-21).

- **Un seul artefact pour toutes les revues**, republié et renommé à chaque revue, « Revue du 17-12-2026 14h » (`title` de `publish_version` ou d'`edit_version` ; l'utilisateur, le 2026-12-17) : son lien ne change pas, les revues passées restent dans l'historique des versions. La première fois de la session, `mcp__claude-artifacts__guide` (topic `pages`) ; la toute première revue, `publish_version` sans `slug` ; les suivantes, `get_artifact` puis `publish_version` avec le `slug` d'`etat.json`, `base_version` et le `label` « Revue du <jour> <heure> ». Puis, à chaque publication, `reveil.py --revue-publiee <slug>` : publiée quand aucune revue n'est due, il la compte pour la suivante.
- **Elle couvre tout ce qui s'est passé depuis l'instant que donne le script** : la dernière revue que l'utilisateur a lue, c'est-à-dire commentée ou répondue (§ La file), deux jours au plus. Un message sur autre chose ne prouve pas la lecture : le 2026-12-21, la revue de 15 h partait de celle de 14 h, que l'utilisateur n'avait pas ouverte (« mais y'a pas ce que tu as fait ce matin ? »). Une revue non lue ne se perd donc pas, la suivante la contient.
- **Ce qui l'attend se présente en cartes empilées, une par ligne et sur toute la largeur** : côte à côte, elles sont trop étroites pour se lire (l'utilisateur, le 2026-12-17).
- **Dans l'ordre** : ce qui l'attend (la file, plus bas, entière) ; ce qui a été fait — les PR fusionnées (`gh pr list --state merged --search "merged:>=<instant>" --json number,title,url`), les ouvriers lancés et leurs verdicts, chaque travail nommé par son issue (`CLAUDE.md` § Git conventions), les adresses d'écran recopiées entières ; la dépense — les lignes `semaine` et `verdict` du script, ce qui a été retenu et pourquoi ; l'état — revues manquées, et `ARRÊT` s'il tient.
- **Une cloche par revue, et une seule** : le message qui la rend commence par 🔔 et une phrase complète — « La revue de 14 h est prête : trois choses t'attendent. » —, le lien sur la ligne suivante.

## Ce qui attend l'utilisateur : la file

**En service, rien de ce qui attend l'utilisateur ne passe par `AskUserQuestion` ni par une cloche hors de la revue.** `AskUserQuestion` tient le tour ouvert jusqu'à la réponse, et aucun réveil ne part pendant ce temps : une question posée à 23 h arrête la flotte jusqu'au matin. Chaque chose qui l'attend — un `ÉCRAN` et ses adresses, un `PLAN` ou un `ARBITRAGE` à trancher, les `QUESTIONS` de `spec-nerd` ou de `designer-ux`, une PR dont la fusion lui revient, les reliquats d'un lot, une revue périodique due, un `BLOQUÉ` — s'écrit au moment où elle paraît dans `.claude/regisseur/file.md`, une ligne chacune : la date, l'issue en gras avec son lien, ce qui est attendu, ta recommandation.

L'utilisateur répond par un message, ou par un commentaire sur l'artefact de revue, dans l'ordre qu'il veut : tu rapproches sa réponse de la ligne, tu agis, tu retires la ligne, et `reveil.py --revue-lue` marque la revue comme lue — un commentaire sur l'artefact, le script le voit seul.
