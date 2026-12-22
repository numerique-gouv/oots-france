# Le lot de relecteurs

Lu à l'étape 2 de chaque passe, avant de composer le lot.

## Contenu

- Quels agents, et sur quel critère
- Le périmètre : le diff complet
- Le lot
- Le budget
- Le relecteur de couches
- Ce que chaque prompt dit

## Quels agents, et sur quel critère

**Lancer la revue** avec les agents du plugin officiel Anthropic [pr-review-toolkit](https://github.com/anthropics/claude-plugins-public/tree/main/plugins/pr-review-toolkit) (`enabledPlugins` du settings.json utilisateur — si absent, le signaler et s'arrêter plutôt que d'improviser une revue soi-même). Pas `Skill(skill: "code-review", …)` : ce skill a `disable-model-invocation` et ne peut être invoqué que par l'utilisateur en tapant `/code-review` lui-même — jamais via le tool `Skill` par un agent, et ne pas contourner ça en réimplémentant son pipeline (Haiku de tri, scoring de confiance, etc.) à la main : ce serait exactement la réplication que l'erreur interdit. `pr-review-toolkit` est un outil distinct, publié séparément, dont les composants sont des **agents** invocables via le tool `Agent` (pas des skills soumis à cette restriction).

## Le périmètre : le diff complet

**Périmètre : le diff complet de la PR, à chaque passe** — `gh pr diff <url>`, jamais les seuls correctifs de la passe précédente. Une passe ne sert pas à relire les correctifs de la passe d'avant, mais à rechercher à nouveau sur l'état courant du diff : ce qu'une passe manque compte autant que ce qu'elle introduit. Restreindre au dernier commit rétrécit mécaniquement le lot d'agents ci-dessous — les correctifs d'une passe sont toujours plus étroits que les findings qui les ont motivés, donc moins de conditions se déclenchent, et rien ne les fait jamais remonter : un cliquet, pas une oscillation. Constaté sur PR #69 : 6 agents en passe 1, puis 3, puis 2, puis **un seul** en passe 4 — et le seul bloquant de toute la boucle trouvé en passe 5, à jeu complet, par un `silent-failure-hunter` qu'aucune des passes 2 à 4 n'aurait lancé.

`gh pr diff` casse au-delà de 300 fichiers (limite de l'API) — c'est arrivé en passe 1 de PR #69. Se rabattre alors sur `git diff <base>...HEAD` en local, jamais sur un sous-ensemble de commits : la panne d'un outil ne redéfinit pas le périmètre.

**Évaluer les conditions sur pièce, jamais de mémoire** : dérouler `gh pr diff <url> --name-only`, plus un `grep -nE 'rescue|catch|rescue_from|except|\|\| true|2>/dev/null'` sur le diff pour la gestion d'erreur — les trois derniers pour les scripts du harnais —, **avant** de composer le lot. Sorti de l'étape 4, on a en tête ce qu'on vient de corriger, pas ce que la PR contient — c'est ce biais que la commande neutralise. Consigner dans le fichier de revue quels agents ont été lancés et sur quel critère chacun, pour que le rétrécissement soit visible dès qu'il commence.

## Le lot

Lancer en parallèle, chacun avec `model: "sonnet"` explicitement (jamais omis ni laissé à `inherit` : la plupart des agents du plugin héritent sinon le modèle de l'appelant — Opus en général — ce qui viderait de son sens le regard indépendant recherché) et sans isolation (agents neufs, pas des forks) :
- `code-reviewer` — **toujours**, sans condition ni exception : plancher de la passe, y compris à la dernière et sur un diff d'une ligne ;
- `silent-failure-hunter` — si le diff touche de la gestion d'erreur (`catch`, fallback, code qui pourrait avaler une erreur) ;
- `pr-test-analyzer` — si des fichiers de test ont changé ;
- `comment-analyzer` — si des commentaires/docstrings ont été ajoutés ou modifiés ;
- `type-design-analyzer` — si de nouveaux types ont été introduits ;
- `code-simplifier` — **à la première passe seulement**, en parallèle des autres plutôt qu'en passe séquentielle finale (review-loop trie déjà bloquant/non-bloquant à l'étape 4, pas besoin de séquencer).

Et, du dépôt, [`relecteur-langue`](../../agents/relecteur-langue.md) si le diff touche un texte qu'un humain lit : `config/locales/`, `docs/`, `README.md`, `kits/node/README.md`, `app/views/`, `app/components/`, un `.md` de `.claude/` ou `CLAUDE.md`. Il relit les phrases touchées et le corps de la PR contre [`.claude/rules/textes.md`](../../rules/textes.md), et propose une phrase pour chaque tic ; ses constats sont non bloquants. Ajouté le 2026-12-15 à la demande de l'utilisateur, après deux jours de corrections de langue faites à la main.

**À partir de la passe 2, le lot se réduit, sur le même périmètre complet** : `code-reviewer` ; chaque relecteur dont un finding a été corrigé à la passe d'avant ; et chaque relecteur conditionnel dont la condition ci-dessus se déclenche sur ce que les correctifs de la passe d'avant ont touché (`git diff <tête relue à la passe d'avant>..HEAD`). `code-simplifier` ne revient pas. L'utilisateur l'a décidé le 2026-12-22 sur **OOTS-506 — Analyser où partent les jetons de la flotte pour trouver de nouvelles économies** ([OOTS-506](https://linear.app/pole-api/issue/OOTS-506)) : la semaine du 16 décembre, 30 des 90 passes étaient des passes 2 et suivantes, à cinq relecteurs chacune, et la revue coûtait 22 % de la semaine. Sur les 9 bloquants trouvés, 4 venaient de `code-reviewer` et aucun de `code-simplifier`. Le risque est celui de la PR #69 (§ Le périmètre) : un bloquant qu'un relecteur absent aurait vu. **Jusqu'au 2027-01-05, une PR dont le numéro est un multiple de cinq garde le lot complet de la passe 1 à chacune de ses passes**, avec la ligne `Passe de contrôle : lot complet` dans l'en-tête de chaque passe du fichier de revue. Un bloquant trouvé dans une passe de contrôle par un relecteur que le lot réduit n'aurait pas lancé est noté `échappé au lot réduit`.

**Essai de Haiku, jusqu'au 2027-01-05** : chaque fois que `comment-analyzer` ou `type-design-analyzer` est lancé, lance aussi, dans le même message, une seconde instance du même agent avec `model: "haiku"` et le même prompt. Ses findings vont dans une section « Essai Haiku » du fichier de revue, une ligne par finding, chacune notée `aussi chez Sonnet` ou `Haiku seul`, et ne se traitent pas. Ce sont ceux de Sonnet qui comptent. Décidé par l'utilisateur sur [OOTS-506](https://linear.app/pole-api/issue/OOTS-506) (« ok pour l'essai de haiku ») : Haiku 5.5 coûte vingt fois moins que Sonnet 5.5, et ces deux relecteurs coûtaient 2,3 % de la semaine du 16 décembre. Rien n'est remplacé avant la mesure.

**Sur une PR dont le ticket a le label `small-task`** (`RetrieveEntities` sur l'identifiant du titre de la PR), le lot se réduit aux deux permanents, sans aucun conditionnel : l'utilisateur a dit le ticket petit et que la revue ne s'imposait pas (« no review needed », OOTS-320, 2026-11-24), et ses trois conditionnels y ont pesé plus que planification et implémentation réunies, pour deux non-bloquants.


## Le budget

> [!IMPORTANT] **Une passe se budgète, elle ne se rogne pas.** Mesuré le 2026-09-09 sur les cinq éventails de sept relecteurs des 8 et 9 septembre : **une passe coûte 0,7 à 1,0 M de jetons neufs** — chaque relecteur lit le diff entier à ~0,12 M, et ils sont quatre à sept. Planifier et implémenter réunis en pèsent 0,3 : la revue est, à elle seule, le gros du ticket, qui revient à ~1,6 M s'il converge en une ou deux passes et jusqu'à 5,6 M sinon. C'est cher et c'est le prix du seul filet qui attrape les bloquants ; l'économie se fait ailleurs (moins de tours d'outils, contextes plus courts), jamais en retirant un agent du lot, sauf dans deux cas que l'utilisateur a tranchés : le ticket `small-task` et les passes 2 et suivantes, tous deux décrits plus haut. Quand le budget ne permet plus une passe complète, on **arrête la boucle proprement** — PR poussée, findings consignés dans le fichier de revue — plutôt que d'en lancer une diminuée qui donnera l'illusion d'avoir cherché.

## Le relecteur de couches

**Plus, du plugin [layered-rails](https://github.com/palkan/skills)** (Vladimir Dementyev, MIT), dans le même lot parallèle et aux mêmes conditions (`model: "sonnet"`, agent neuf) :
- `layered-rails-reviewer` — si le diff touche du Ruby sous `app/`. C'est ce qu'exécute `/layered-rails:review` : l'agent et la commande lisent le même `workflows/review.md`. Passer par l'agent et non par le tool `Skill`, pour la raison qui vaut déjà plus haut — une revue est un regard indépendant, donc un contexte neuf, jamais le nôtre.

Il cherche ce qu'aucun agent de `pr-review-toolkit` ne cherche : les dépendances inverses (un modèle qui appelle un service, un mailer, `ENV`), la logique métier échouée dans un contrôleur, les callbacks à extraire, les abstractions à cheval sur deux couches. Sur un dépôt qui vient de passer à Rails, c'est le regard qui manque le plus : les conventions de `CLAUDE.md` (« l'orchestration vit dans les interacteurs », « les effets de bord aux frontières ») sont précisément ce qu'il sait vérifier, et le seul moment où une architecture se corrige à coût nul est avant la fusion.

Ses findings sont **non bloquants par défaut** — voir `bloquant.md`. Sans cette règle, la boucle repartirait sur des désaccords de conception.

Si un plugin manque (`enabledPlugins` du settings.json utilisateur), le signaler et continuer avec les agents disponibles — sauf `pr-review-toolkit` absent en entier, qui reste un arrêt : il fait la revue de correctness, dont dépend la notion même de finding bloquant.

## Ce que chaque prompt dit

Chaque agent reçoit en prompt l'URL de la PR et de quoi lire son diff (`gh pr diff <url>`) ; leurs verdicts sont combinés en une seule liste de findings avant l'étape 3, pas traités comme des revues séparées.

**Dire à chaque agent qu'il ne doit rien modifier — explicitement, et y compris `git stash` et `git checkout`.** Ces agents ont les outils d'écriture, la boucle travaille dans un worktree partagé, et l'auteur y corrige *pendant* qu'ils lisent : un agent qui fait `git stash` pour lire l'état poussé emporte des correctifs non commités. Leur indiquer plutôt de lire l'état poussé par `git show HEAD:<fichier>` s'ils veulent s'abstraire du travail en cours.

**Dire à chaque agent ce qu'il ne rapporte pas**, dans le même prompt : ce qu'il qualifie lui-même d'optionnel, de faible confiance ou qu'il ne recommande pas ; ce qui préexiste à la PR — une convention du dépôt, un motif partagé par des fichiers que le diff ne touche pas ; et une garde contre un cas que le seul appelant rend impossible — deux champs écrits du même geste, une valeur déjà validée en amont, une entrée que personne d'extérieur ne fournit (quatre des dix rejets de `type-design-analyzer` entre le 2026-09-17 et le 2026-09-29, OOTS-226, 230 et 232). Un constat qu'il hésite à faire, il le garde. Relevé le 2026-09-09 sur les douze revues de septembre : ces deux motifs à eux seuls font au moins dix-sept des rejets, et `type-design-analyzer`, `layered-rails-reviewer` et `code-simplifier` avaient plus d'un constat sur deux rejeté (audit `2026-09-09-harnais-strategie`) — chaque rejet se paie dans le contexte de l'auteur, le plus cher de la chaîne.

**À partir de la 2ᵉ passe, joindre au prompt les faux positifs déjà consignés** aux passes précédentes de cette boucle (sections « Rejeté » des « # Passe n » précédentes du fichier de revue), avec la raison du rejet, et demander de ne les resoulever qu'avec un élément neuf. Un agent à contexte neuf n'a aucune mémoire des passes antérieures : sans cette liste, relire le diff complet fait remonter à chaque tour ce qui a déjà été tranché, et c'est cette redite qui pousse à rétrécir le périmètre — donc le lot d'agents. On paie la mémoire une fois dans le prompt plutôt qu'en couverture.
