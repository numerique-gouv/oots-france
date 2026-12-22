# La boîte de revue, et la file qui la remplit

Lu au § 2 de [`SKILL.md`](SKILL.md), quand le script parle de la `boîte`, et chaque fois que quelque chose attend l'utilisateur ou qu'un travail se finit.

## La file

**En service, rien de ce qui attend l'utilisateur ne passe par `AskUserQuestion` ni par une cloche hors de la boîte.** `AskUserQuestion` tient le tour ouvert jusqu'à la réponse, et aucun réveil ne part pendant ce temps : une question posée à 23 h arrête la flotte jusqu'au matin. Tout s'écrit au moment où ça arrive dans `.claude/regisseur/file.md`, une ligne chacune, sous deux titres :

- **`## Ce qui t'attend`** : un `ÉCRAN` et ses adresses, un `PLAN` ou un `ARBITRAGE` à trancher, les `QUESTIONS` de `spec-nerd` ou de `designer-ux`, une PR dont la fusion lui revient, les reliquats d'un lot, une revue périodique due, un `BLOQUÉ`, l'`ARRÊT` ; la date, l'issue en gras avec son lien, ce qui est attendu, ta recommandation.
- **`## Ce qui s'est fait`** : chaque PR fusionnée, chaque ouvrier lancé et son verdict, chaque travail nommé par son issue (`CLAUDE.md` § Git conventions), les adresses d'écran entières.

L'utilisateur répond par un commentaire sur la boîte ou par un message, dans l'ordre qu'il veut : tu rapproches sa réponse de la ligne, tu agis, et tu marques la ligne d'un ✅ suivi de l'heure et de ta décision en une ligne — ni effacée, ni laissée telle quelle : il doit voir que sa réponse a été prise en compte (l'utilisateur, le 2026-12-22). Une réponse par message, marque-la par `reveil.py --boite-lue` ; un commentaire, le script le voit seul.

## La boîte

**Un seul artefact claude.ai, « Boîte de revue », qui grandit au fil de l'eau** (l'utilisateur, le 2026-12-22 : « c'est un peu comme une inbox de review ») : c'est le seul artefact de la session principale, les maquettes restant à `designer-ux`. Son lien ne change jamais, l'historique des versions garde ce qui en est sorti. La première fois de la session, `mcp__claude-artifacts__guide` (topic `pages`) ; la toute première publication, `publish_version` sans `slug` ; les suivantes, `get_artifact` puis `edit_version` ou `publish_version` avec le `slug` d'`etat.json` et le `label` « Ajout du <jour> <heure> ». Puis, à chaque publication, `reveil.py --boite-publiee <slug>`, avec `--cloche` si le message commence par la cloche.

- **Elle se publie au tour où la file change**, sauf quand elle est figée. Le script dit `à republier` quand la file a changé depuis la dernière publication : c'est ce qui rattrape, au premier réveil après le gel, tout ce qui s'est accumulé pendant.
- **Elle est figée tant que l'utilisateur est là** : le script dit `boîte figée jusqu'à <heure>`, son dernier message tapé dans une session de ce dépôt ou son dernier commentaire sur la boîte, plus un silence que le script fixe (l'utilisateur, le 2026-12-22 : « jusqu'à ce que j'interagisse »). D'ici là tu n'y publies rien, même pour marquer ✅ une ligne à laquelle il vient de répondre : une page qui bouge pendant qu'on la lit fait perdre la carte qu'on regardait.
- **Ce qu'il a lu en sort** : seul un commentaire sur la boîte, ou une réponse marquée par `--boite-lue`, dit qu'il l'a lue — le 2026-12-21, il a écrit tout l'après-midi sans ouvrir la revue. À chaque publication, les lignes de `## Ce qui s'est fait` et les lignes ✅ dont l'heure précède la lecture que donne le script (`lue jusqu'à`) quittent la file et la boîte : une ligne ✅ reste donc au moins jusqu'à ce qu'il l'ait revue. Ce qui l'attend sans ✅ reste jusqu'à ce qu'il y ait répondu.
- **Ce qui l'attend se présente en cartes empilées, une par ligne et sur toute la largeur**, trop étroites côte à côte (l'utilisateur, le 2026-12-17). **Ce qui bloque du travail vient en premier, avant tout classement par durée, nature ou date, dans un cadre orange** (`border-color: light-dark(#c2410c, #fb923c)`, pour les deux thèmes) ; le reste garde le cadre bleu. Chaque carte bloquante nomme l'issue qu'elle retient et ce qui partira une fois le geste fait. Le 2026-12-22, la déclaration qui retenait les deux démonstrations était en dernière section, en bleu : **OOTS-487 — Présenter en premier, dans un cadre orange, ce qui bloque du travail dans les revues et les artefacts destinés à l'utilisateur** ([OOTS-487](https://linear.app/pole-api/issue/OOTS-487)). Toute autre page qui liste pour l'utilisateur ce qui l'attend suit la même règle.
- **Dans l'ordre** : ce qui l'attend ; ce qui s'est fait ; la dépense, les lignes `semaine` et `verdict` du script, ce qui a été retenu et pourquoi ; l'état, et `ARRÊT` s'il tient.

## La cloche

**Une cloche à la première chose qui l'attend depuis sa dernière lecture, puis aucune jusqu'à ce qu'il lise** : le script dit `cloche libre` ou `cloche déjà sonnée`. Le message qui rend la publication commence alors par 🔔 et une phrase complète — « La boîte de revue a une chose pour toi : l'écran d'OOTS-494. » —, le lien sur la ligne suivante. Un travail fini ne sonne jamais. Seule exception, l'`ARRÊT` sonne la première fois que le script le dit, que la cloche ait sonné ou non.
