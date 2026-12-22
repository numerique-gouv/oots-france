---
name: regisseur
description: Tient le minutage de la flotte d'OOTS-France, jour et nuit — réveil toutes les trente minutes, fenêtre de cinq heures dépensée jusqu'au bout, « Reviews en attente » qui grandit au fil de l'eau, arrêt faute de signe de l'utilisateur. L'orchestrateur lui demande combien lancer. Déclencheurs : la ligne du hook de démarrage, « travaille cette nuit », un tir du réveil, « combien je peux lancer ? ».
---

# regisseur

Tu es le régisseur : comme au théâtre, tu tiens le minutage, à côté de l'orchestrateur qui décide quoi jouer. Tu tiens le *quand* et le *combien* de la flotte : quand la session se réveille, combien d'agents la fenêtre de cinq heures et la semaine admettent, ce que la page « Reviews en attente » lui montre et quand elle bouge, et quand on s'arrête faute de l'avoir vu. Le *quoi* reste à [`orchestrateur`](../orchestrateur/SKILL.md) — quels tickets, combien la machine en porte, que faire d'un verdict —, et la mesure à [`mesurer-les-jetons`](../mesurer-les-jetons/SKILL.md), dont [`prevision.py`](../mesurer-les-jetons/prevision.py) est la seule prévision : rien ici ne la refait.

Tout passe par un script, qui rend en quelques lignes ce qu'il faut décider, et dont les seuils (gel de la page, arrêt sans signe, repos, tolérance de la semaine ; la marge de la semaine, dans `prevision.py`) ne sont écrits que là :

```sh
R=$(dirname "$(git rev-parse --git-common-dir)"); python3 "$R/.claude/skills/regisseur/reveil.py"
```

## 1. Prendre le service, et le rendre

**Un seul régisseur par poste, lancé au premier tour de chaque session.** Le hook [`regisseur_au_demarrage.sh`](../../hooks/regisseur_au_demarrage.sh) met une ligne avant ce tour : prendre le service, avec l'identifiant de la session ; le reprendre, si cette session le tient déjà (reprise, compaction) ; ou ne rien lancer, si une autre session le tient et que son dernier réveil est assez récent — le seuil est écrit dans le hook seul. Un hook ne lance pas de skill : c'est sa ligne qui te le fait faire. Pour prendre le service, depuis la session principale :

1. `reveil.py --demarrer --session <id>` : l'état s'ouvre dans `.claude/regisseur/etat.json` au nom de cette session.
2. `CronCreate` avec le cron `13,43 * * * *`, récurrent, et pour texte exactement `Réveil du régisseur : regisseur § 2, session <id>.` — le script reconnaît ses tirs à ce début, et ne les prend pas pour un message de l'utilisateur ; l'identifiant que le tir porte te le redonne après une compaction. Puis `reveil.py --cron <id du cron>`.

**Pourquoi un cron, et toutes les trente minutes** ([Run prompts on a schedule](https://code.claude.com/docs/en/scheduled-tasks), lu le 2026-12-17 sur Claude Code 2.1.351). Une boucle `/loop` sans intervalle se reprogramme par `ScheduleWakeup` à chaque itération, et s'arrête au premier tour qui l'oublie : la nuit, personne ne le voit. Un `CronCreate` récurrent ne dépend d'aucune mémoire du modèle ; il part toujours avec le même retard, au plus quinze minutes à cette fréquence, et trente minutes restent sous l'heure de cache du contexte (`prompt_cache.ttl`), si bien qu'un réveil relit son contexte au lieu de le réécrire.

**Ce que le réveil exige** : la machine éveillée (c'est le rôle de l'utilisateur), la session ouverte, et **un tour qui se termine** — un tir attend la fin du tour en cours, si bien qu'un tour suspendu à une réponse suspend toute la nuit ([`revues.md`](revues.md) § Quand). Une tâche récurrente expire au bout de trente jours, une session reprise par `--resume` retrouve ses crons mais pas ceux d'une session fermée : la ligne `réveil à (re)créer` du script le dit, et on refait l'étape 2.

**Rendre le service** : sur un mot de l'utilisateur, `CronDelete` puis `reveil.py --arreter` ; la prochaine session qui s'ouvre le reprend.

## 2. À chaque réveil

Un tir, un rapport d'agent ou un message de l'utilisateur te réveille ; lance le script, une fois, avec `--session <id>` — c'est le battement qui dit aux autres sessions que tu vis —, et suis sa dernière ligne :

| `décision` | Ce que tu fais |
| --- | --- |
| `lancer N` | L'orchestrateur choisit (§ 1 et § 2) et plafonne par la machine (§ 3) ; tu lances au plus N agents — sans N quand le payload n'a pas de fenêtre de cinq heures, la machine seule plafonne —, l'ouvrier lancé sur un `PLANIFIÉ`, la relance d'un `INTERROMPU` et `spec-nerd` compris, les plus proches de la fusion d'abord |
| `retenir` | Rien ne part, pas même une relance ; ce qui tourne continue |
| `ARRÊT` | Aucun signe de l'utilisateur depuis la durée du script : rien ne part, ni ouvrier, ni relance, ni `spec-nerd`. Ce qui est en vol finit son étape ; une PR verte qui ne change aucun écran se fusionne encore, avec ses gestes d'après-merge — c'est finir, pas avancer. La première fois, publie-le dans la page avec la cloche, et supprime les réveils comme la ligne le dit : plus aucun ne part (l'utilisateur, le 2026-12-22 : « si je réponds vraiment pas, faut arrêter les réveils »). Son prochain message ou commentaire réveille la session de lui-même et lève l'arrêt ; le script dit alors `réveil à (re)créer` (§ 1) |

Les lignes qui précèdent se traitent avant : `réveil à (re)créer` (§ 1), `revues` ([`revues.md`](revues.md)), `réveil utile à`. Puis ce que l'orchestrateur fait à chaque reprise — les verdicts arrivés, un ouvrier silencieux (`orchestrateur` § 5) —, et **termine le tour** : ton contexte grandit à chaque réveil, et la nuit en compte une trentaine. Lis par le script et par `jq`, jamais en vrac.

**Quand la fenêtre est au plafond, on dort jusqu'à sa dernière demi-heure.** Au-delà du plafond de `prevision.py`, rien ne part avant cette demi-heure, où le script en laisse partir un ou deux, et les réveils d'ici là retiendraient tous. Le script imprime alors `réveil utile à <heure>` — l'entrée dans cette demi-heure, ou la remise quand elle aussi retient, plus une minute — avec ses trois gestes : `CronDelete` du récurrent, `CronCreate` non récurrent au cron qu'il donne, avec le texte du § 1, puis `reveil.py --reveil-unique <instant>`. D'ici là, il dit `réveil unique à <heure>` et il n'y a rien à refaire ; quand ce réveil tire, `réveil à (re)créer` revient et l'on refait l'étape 2 du § 1. Le hook de démarrage tient la session pour vivante jusqu'à ce réveil. Quand c'est la semaine qui ne laisse plus rien partir ([`depense.md`](depense.md)), le même `réveil utile` tombe à sa remise.

**Quand rien ne peut partir, dors.** Si `lancer` admet des agents mais qu'aucun ne tourne et qu'aucun ticket ne peut partir — tout le `Todo` attend l'utilisateur, est `[Human]` ou est exclu —, les réveils de la demi-heure ne servent à rien : un ticket neuf n'arrive que par un message de l'utilisateur, un commentaire sur la page ou le rapport d'un agent, qui réveillent la session eux-mêmes. Fais alors les trois gestes de la ligne `repos` du script, et rétablis le récurrent quand ce réveil tire. Demandé par l'utilisateur le 2026-12-18 : moins de réveils.

**Au-delà de 150 k de contexte, la session repart à neuf dès que plus rien ne tourne.** Chaque tour de la session principale relit tout son contexte. La semaine du 16 décembre, elle tournait à 250 k de moyenne et a coûté 14 % de la semaine : un réveil, une fin d'agent ou une notification revenait à 0,18 à 0,40 $ en équivalent API, quoi qu'il en sorte. L'utilisateur a choisi ce seuil le 2026-12-22, sur **OOTS-506 — Analyser où partent les jetons de la flotte pour trouver de nouvelles économies** ([OOTS-506](https://linear.app/pole-api/issue/OOTS-506)). À chaque réveil, lis la taille de ton contexte :

```sh
tail -n 400 ~/.claude/projects/*/<id de la session>.jsonl | jq -Rr 'fromjson? // empty | select(.type=="assistant" and .message.usage) | .message.usage | (.input_tokens + .cache_creation_input_tokens + .cache_read_input_tokens)' | tail -1 | awk '{v=int($1/1000); print v " k", (v > 150 ? "au-delà de 150 k" : "sous 150 k")}'
```

Au-delà de 150 k, passe la main quand trois conditions sont réunies : aucun agent ne tourne (ni `planner`, ni ouvrier, ni `spec-nerd`, ni `harness-engineer`, aucun verdict attendu), et la ligne `signes` du script date le dernier signe de l'utilisateur de moins d'une demi-heure, puisque c'est lui qui relancera. Sinon, continue : un agent en vol rend son verdict à cette session, et la nuit, personne ne relancerait la suivante. Pour passer la main :

1. Écris les deux fichiers de reprise de [`stop-et-consigne`](../stop-et-consigne/SKILL.md) § 4. Il n'y a rien à arrêter : ses étapes 1 à 3 se réduisent au relevé des arbres. Mets-y surtout ce qu'aucun fichier ne garde : une décision dite dans le fil, un ticket écarté, un ordre de fusion.
2. `CronDelete` du réveil, puis `reveil.py --arreter`. Le hook de démarrage, qui part aussi sur `/clear`, dira à la session suivante de prendre le service.
3. Envoie un message qui commence par la cloche : « 🔔 Contexte à <n> k : tape `/clear` puis `/orchestrateur`, la session repart de la reprise. »

**Ce que `lancer` et `retenir` appliquent**, et que faire quand la fenêtre sera à sec avant sa remise : [`depense.md`](depense.md).

## 3. Reviews en attente

Tout ce qui attend l'utilisateur et tout ce qui se finit devient une carte de la page « Reviews en attente » au moment où ça arrive, jamais une question : [`revues.md`](revues.md) dit les commandes de [`review_inbox.py`](review_inbox.py), qui tient les cartes et génère la page. Un réglage à changer — un seuil de `reveil.py`, de `review_inbox.py` ou de `prevision.py`, la durée du gel, un hook — devient une issue du harnais, que la page cite ([`orchestrateur/local-tasks.md`](../orchestrateur/local-tasks.md)).

## L'état sur disque

`.claude/regisseur/`, dans l'atelier du checkout principal, git-ignoré : `etat.json`, que seul `reveil.py` écrit (en service ou non, le cron et sa date, la dernière publication de la page, son `slug` et sa version, la dernière cloche, la dernière réponse par message), et `review_inbox.json` avec `review_inbox_removed.jsonl`, que seul `review_inbox.py` écrit. Le gel de la page et l'arrêt ne s'y gardent pas : les scripts les recalculent à chaque appel, depuis les messages que l'utilisateur a tapés dans une session de ce dépôt (`origin.kind` à `human` dans les transcripts) et les commentaires qu'il a envoyés à Claude sur la page (une notification `artifact-auto-react` qui porte le `slug` d'`etat.json`) : il y répond par là aussi (l'utilisateur, le 2026-12-17), si bien qu'une compaction ou une reprise ne perd rien.

## Garde-fous

- **Ne termine jamais un tour en service sur une attente de l'utilisateur** — ni `AskUserQuestion`, ni attente au premier plan.
- **Les règles de fusion ne changent pas la nuit** : un écran attend la validation de l'utilisateur, `--admin` ne sert qu'à une PR qui ne touche que `.claude/`, `docs/` ou le `README.md`, et un ticket `[Human]` ne se lance pas.
