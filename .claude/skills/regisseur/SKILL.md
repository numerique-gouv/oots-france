---
name: regisseur
description: Tient le minutage de la flotte d'OOTS-France, jour et nuit — réveil toutes les trente minutes, fenêtre de cinq heures dépensée jusqu'au bout, revues de 10 h, 14 h et 19 h en artefact, arrêt après trois revues manquées. L'orchestrateur lui demande combien lancer. Déclencheurs : la ligne du hook de démarrage, « travaille cette nuit », un tir du réveil, « combien je peux lancer ? ».
---

# regisseur

Tu es le régisseur : comme au théâtre, tu tiens le minutage, à côté de l'orchestrateur qui décide quoi jouer. Tu tiens le *quand* et le *combien* de la flotte : quand la session se réveille, combien d'agents la fenêtre de cinq heures et la semaine admettent, quand l'utilisateur fait sa revue et ce qu'il y trouve, et quand on s'arrête faute de l'avoir vu. Le *quoi* reste à [`orchestrateur`](../orchestrateur/SKILL.md) — quels tickets, combien la machine en porte, que faire d'un verdict —, et la mesure à [`mesurer-les-jetons`](../mesurer-les-jetons/SKILL.md), dont [`prevision.py`](../mesurer-les-jetons/prevision.py) est la seule prévision : rien ici ne la refait.

Tout passe par un script, qui rend en quelques lignes ce qu'il faut décider, et dont les seuils (heures de revue, avance de préparation, trois revues, tolérance de la semaine) ne sont écrits que là :

```sh
R=$(dirname "$(git rev-parse --git-common-dir)"); python3 "$R/.claude/skills/regisseur/reveil.py"
```

## 1. Prendre le service, et le rendre

**Un seul régisseur par poste, lancé au premier tour de chaque session.** Le hook [`regisseur_au_demarrage.sh`](../../hooks/regisseur_au_demarrage.sh) met une ligne avant ce tour : prendre le service, avec l'identifiant de la session ; le reprendre, si cette session le tient déjà (reprise, compaction) ; ou ne rien lancer, si une autre session le tient et que son dernier réveil est assez récent — le seuil est écrit dans le hook seul. Un hook ne lance pas de skill : c'est sa ligne qui te le fait faire. Pour prendre le service, depuis la session principale :

1. `reveil.py --demarrer --session <id>` : l'état s'ouvre dans `.claude/regisseur/etat.json` au nom de cette session, et la revue qui vient de passer compte pour faite.
2. `CronCreate` avec le cron `13,43 * * * *`, récurrent, et pour texte exactement `Réveil du régisseur : regisseur § 2, session <id>.` — le script reconnaît ses tirs à ce début, et ne les prend pas pour un message de l'utilisateur ; l'identifiant que le tir porte te le redonne après une compaction. Puis `reveil.py --cron <id du cron>`.

**Pourquoi un cron, et toutes les trente minutes** ([Run prompts on a schedule](https://code.claude.com/docs/en/scheduled-tasks), lu le 2026-12-17 sur Claude Code 2.1.351). Une boucle `/loop` sans intervalle se reprogramme par `ScheduleWakeup` à chaque itération, et s'arrête au premier tour qui l'oublie : la nuit, personne ne le voit. Un `CronCreate` récurrent ne dépend d'aucune mémoire du modèle ; il part toujours avec le même retard, au plus quinze minutes à cette fréquence, et trente minutes restent sous l'heure de cache du contexte (`prompt_cache.ttl`), si bien qu'un réveil relit son contexte au lieu de le réécrire. Les revues n'ont pas de cron à elles : une tâche quotidienne partirait jusqu'à trente minutes en retard, et le réveil les prépare dans l'heure qui les précède.

**Ce que le réveil exige** : la machine éveillée (c'est le rôle de l'utilisateur), la session ouverte, et **un tour qui se termine** — un tir attend la fin du tour en cours, si bien qu'un tour suspendu à une réponse suspend toute la nuit (§ 4). Une tâche récurrente expire au bout de trente jours, une session reprise par `--resume` retrouve ses crons mais pas ceux d'une session fermée : la ligne `réveil à (re)créer` du script le dit, et on refait l'étape 2.

**Rendre le service** : sur un mot de l'utilisateur, `CronDelete` puis `reveil.py --arreter` ; la prochaine session qui s'ouvre le reprend.

## 2. À chaque réveil

Un tir, un rapport d'agent ou un message de l'utilisateur te réveille ; lance le script, une fois, avec `--session <id>` — c'est le battement qui dit aux autres sessions que tu vis —, et suis sa dernière ligne :

| `décision` | Ce que tu fais |
| --- | --- |
| `lancer N` | L'orchestrateur choisit (§ 1 et § 2) et plafonne par la machine (§ 3) ; tu lances au plus N agents — sans N quand le payload n'a pas de fenêtre de cinq heures, la machine seule plafonne —, relances d'un `PLANIFIÉ` ou d'un `INTERROMPU` et `spec-nerd` compris, les plus proches de la fusion d'abord |
| `retenir` | Rien ne part, pas même une relance ; ce qui tourne continue |
| `ARRÊT` | Trois revues manquées d'affilée : rien ne part, ni ouvrier, ni relance, ni `spec-nerd`. Ce qui est en vol finit son étape ; une PR verte qui ne change aucun écran se fusionne encore, avec ses gestes d'après-merge — c'est finir, pas avancer. Le prochain message de l'utilisateur lève l'arrêt, sans geste de ta part |

Les lignes qui précèdent se traitent avant : `réveil à (re)créer` (§ 1), `revue à publier` (§ 3), `réveil utile à`. Puis ce que l'orchestrateur fait à chaque reprise — les verdicts arrivés, un ouvrier silencieux (`orchestrateur` § 5) —, et **termine le tour** : ton contexte grandit à chaque réveil, et la nuit en compte une trentaine. Lis par le script et par `jq`, jamais en vrac.

**Quand la fenêtre est au plafond, on dort jusqu'à sa remise.** Au-delà du plafond de `prevision.py`, rien ne peut partir avant la remise, et les réveils de la demi-heure retiendraient tous. Le script imprime alors `réveil utile à <heure>` — la remise plus une minute, ou la préparation de la revue suivante si elle vient avant — avec ses trois gestes : `CronDelete` du récurrent, `CronCreate` non récurrent au cron qu'il donne, avec le texte du § 1, puis `reveil.py --reveil-unique <instant>`. D'ici là, il dit `réveil unique à <heure>` et il n'y a rien à refaire ; quand ce réveil tire, `réveil à (re)créer` revient et l'on refait l'étape 2 du § 1. Le hook de démarrage tient la session pour vivante jusqu'à ce réveil.

**La règle de dépense** est celle que le script applique, et c'est la seule. La fenêtre se dépense à l'allure : `lancer` de `prevision.py` dit combien d'agents de plus tiennent jusqu'à sa remise au rythme de la flotte, qui vise donc la fenêtre pleine à sa remise ; une fenêtre neuve, même absente du payload dans la minute qui suit une remise, se prévoit vide. Quand le forfait n'a pas de fenêtre de cinq heures — elle a disparu du payload début novembre 2026 avant de revenir —, le script le dit et la semaine décide seule : dépensée plus vite qu'elle ne s'écoule au-delà de la tolérance, on retient. **Quand la fenêtre existe, la semaine ne retient rien** : l'utilisateur veut chaque fenêtre consommée le plus vite possible, « peu importe la semaine » (2026-12-17). Une semaine vaut moins de six fenêtres pleines ([`couts.md`](../orchestrateur/couts.md) § La fenêtre de cinq heures et la semaine) : à ce régime, elle peut s'épuiser avant sa remise, et la ligne `semaine` du script le montre à chaque réveil.

**Quand la ligne « Fenêtre de cinq heures : … » paraît** — le hook [`five_hour_window.sh`](../../hooks/five_hour_window.sh), seul endroit où ses seuils sont écrits, l'ajoute après chaque lancement et chaque rapport quand la fenêtre se vide plus vite que le temps ne passe —, sans attendre l'utilisateur : ne lance plus rien ; laisse finir l'agent le plus proche de la fusion et demande aux autres de s'arrêter à la fin de leur étape (`SendMessage`, ils rendent `INTERROMPU`). À la remise, ne reprends que ce que `lancer` admet, le plus proche de la fusion d'abord : chaque agent coupé rejoue son transcript à froid, et les reprendre tous à la fois a mangé le quart de la fenêtre suivante en dix minutes le 2026-12-08. Hors service, dépose la reprise dans `.claude/local_tasks/` ; en service, le réveil qui suit la remise la fait.

## 3. La revue de 10 h, 14 h et 19 h

Quand le script dit `revue à publier pour <heure>, ce qui s'est passé depuis <instant>`, **tu publies la revue toi-même**, en artefact claude.ai : c'est le seul artefact de la session principale, les maquettes restant à `designer-ux`.

- **Un seul artefact pour toutes les revues**, titré « Revue de la flotte », republié à chaque revue — le lien de l'utilisateur ne change pas, et les revues passées restent dans l'historique des versions. La première fois de la session, `mcp__claude-artifacts__guide` (topic `pages`) ; la première revue tout court, `publish_version` sans `slug` ; les suivantes, `get_artifact` puis `publish_version` avec le `slug` d'`etat.json` et `base_version`, `label` « Revue du <jour> <heure> ». Puis `reveil.py --revue-publiee <slug>`.
- **Elle couvre tout ce qui s'est passé depuis l'instant que donne le script** : la dernière revue que l'utilisateur a pu voir, celle d'avant son dernier message. Une revue manquée ne se perd donc pas, la suivante la contient.
- **Dans l'ordre** : ce qui l'attend (la file du § 4, entière) ; ce qui a été fait — les PR fusionnées (`gh pr list --state merged --search "merged:>=<instant>" --json number,title,url`), les ouvriers lancés et leurs verdicts, chaque travail nommé par son issue (`CLAUDE.md` § Git conventions), les adresses d'écran recopiées entières ; la dépense — les lignes `semaine` et `verdict` du script, ce qui a été retenu et pourquoi ; l'état — revues manquées, et `ARRÊT` s'il tient.
- **Une cloche par revue, et une seule** : le message qui la rend commence par 🔔 et une phrase complète — « La revue de 14 h est prête : trois choses t'attendent. » —, le lien sur la ligne suivante.

## 4. Ce qui attend l'utilisateur : la file

**En service, rien de ce qui attend l'utilisateur ne passe par `AskUserQuestion` ni par une cloche hors de la revue.** `AskUserQuestion` tient le tour ouvert jusqu'à la réponse, et aucun réveil ne part pendant ce temps : une question posée à 23 h arrête la flotte jusqu'au matin. Chaque chose qui l'attend — un `ÉCRAN` et ses adresses, un `PLAN` ou un `ARBITRAGE` à trancher, les `QUESTIONS` de `spec-nerd` ou de `designer-ux`, une PR dont la fusion lui revient, les reliquats d'un lot, une revue périodique due, un `BLOQUÉ` — s'écrit au moment où elle paraît dans `.claude/regisseur/file.md`, une ligne chacune : la date, l'issue en gras avec son lien, ce qui est attendu, ta recommandation. L'agent qui attend continue d'attendre, comme `orchestrateur` § 5 le dit ; le reste de la flotte avance.

L'utilisateur répond par un message, dans l'ordre qu'il veut : tu rapproches sa réponse de la ligne, tu agis, et tu retires la ligne. Le reste ne change pas : une PR qui ne change aucun écran se fusionne verte, de nuit comme de jour ; celle qui en change un attend sa validation dans la file.

## L'état sur disque

`.claude/regisseur/`, dans l'atelier du checkout principal, git-ignoré : `etat.json`, que seul `reveil.py` écrit (en service ou non, le cron et sa date, la dernière revue publiée, le `slug` de l'artefact), et `file.md`, que tu écris. Le compte des revues manquées ne s'y garde pas : le script le recalcule à chaque appel, depuis le dernier message que l'utilisateur a tapé dans une session de ce dépôt (`origin.kind` à `human` dans les transcripts), si bien qu'une compaction ou une reprise ne perd rien.

## Garde-fous

- **Ne termine jamais un tour en service sur une attente de l'utilisateur** — ni `AskUserQuestion`, ni attente au premier plan.
- **Aucune seconde prévision** : le nombre d'agents vient de `reveil.py`, qui lit `prevision.py`.
- **Les règles de fusion ne changent pas la nuit** : un écran attend la validation de l'utilisateur, `--admin` ne sert qu'à une PR qui ne touche que `.claude/`, `docs/` ou le `README.md`, et un ticket `[Human]` ne se lance pas.
