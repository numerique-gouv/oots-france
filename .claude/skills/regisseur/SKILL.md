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

**Ce que le réveil exige** : la machine éveillée (c'est le rôle de l'utilisateur), la session ouverte, et **un tour qui se termine** — un tir attend la fin du tour en cours, si bien qu'un tour suspendu à une réponse suspend toute la nuit ([`revues.md`](revues.md) § La file). Une tâche récurrente expire au bout de trente jours, une session reprise par `--resume` retrouve ses crons mais pas ceux d'une session fermée : la ligne `réveil à (re)créer` du script le dit, et on refait l'étape 2.

**Rendre le service** : sur un mot de l'utilisateur, `CronDelete` puis `reveil.py --arreter` ; la prochaine session qui s'ouvre le reprend.

## 2. À chaque réveil

Un tir, un rapport d'agent ou un message de l'utilisateur te réveille ; lance le script, une fois, avec `--session <id>` — c'est le battement qui dit aux autres sessions que tu vis —, et suis sa dernière ligne :

| `décision` | Ce que tu fais |
| --- | --- |
| `lancer N` | L'orchestrateur choisit (§ 1 et § 2) et plafonne par la machine (§ 3) ; tu lances au plus N agents — sans N quand le payload n'a pas de fenêtre de cinq heures, la machine seule plafonne —, relances d'un `PLANIFIÉ` ou d'un `INTERROMPU` et `spec-nerd` compris, les plus proches de la fusion d'abord |
| `retenir` | Rien ne part, pas même une relance ; ce qui tourne continue |
| `ARRÊT` | Trois revues manquées d'affilée : rien ne part, ni ouvrier, ni relance, ni `spec-nerd`. Ce qui est en vol finit son étape ; une PR verte qui ne change aucun écran se fusionne encore, avec ses gestes d'après-merge — c'est finir, pas avancer. Le prochain message de l'utilisateur, ou son prochain commentaire sur l'artefact de revue, lève l'arrêt, sans geste de ta part |

Les lignes qui précèdent se traitent avant : `réveil à (re)créer` (§ 1), `revue à publier` ([`revues.md`](revues.md)), `réveil utile à`. Puis ce que l'orchestrateur fait à chaque reprise — les verdicts arrivés, un ouvrier silencieux (`orchestrateur` § 5) —, et **termine le tour** : ton contexte grandit à chaque réveil, et la nuit en compte une trentaine. Lis par le script et par `jq`, jamais en vrac.

**Quand la fenêtre est au plafond, on dort jusqu'à sa dernière demi-heure.** Au-delà du plafond de `prevision.py`, rien ne part avant cette demi-heure, où le script en laisse partir un ou deux, et les réveils d'ici là retiendraient tous. Le script imprime alors `réveil utile à <heure>` — l'entrée dans cette demi-heure, ou la remise quand elle aussi retient, plus une minute ; la préparation de la revue suivante si elle vient avant — avec ses trois gestes : `CronDelete` du récurrent, `CronCreate` non récurrent au cron qu'il donne, avec le texte du § 1, puis `reveil.py --reveil-unique <instant>`. D'ici là, il dit `réveil unique à <heure>` et il n'y a rien à refaire ; quand ce réveil tire, `réveil à (re)créer` revient et l'on refait l'étape 2 du § 1. Le hook de démarrage tient la session pour vivante jusqu'à ce réveil.

**Quand rien ne peut partir, on dort aussi jusqu'à la préparation de la revue suivante.** Si `lancer` admet des agents mais qu'aucun agent ne tourne et qu'aucun ticket ne peut partir — tout le `Todo` attend l'utilisateur, est `[Human]` ou est exclu —, les réveils de la demi-heure ne servent à rien : un nouveau ticket n'arrive que par un message de l'utilisateur ou par le rapport d'un agent, qui réveillent la session eux-mêmes. Fais les trois mêmes gestes, le `CronCreate` unique visant l'heure `due dès` de la ligne `revues` du script, puis rétablis le récurrent quand ce réveil tire. Demandé par l'utilisateur le 2026-12-18 : « plus besoin d'autant de réveil si tu sais qu'il y a aucun ticket ». **Et prépare tout de suite la revue suivante** ([`revues.md`](revues.md)), dans `.claude/captures/`, sans la publier : rien ne changera d'ici là, et au réveil il ne reste qu'à vérifier, publier et sonner. Demandé le même matin : « quand t'as plus rien à faire tu peux aussi te mettre à faire le rapport de la prochaine review ».

**Ce que `lancer` et `retenir` appliquent**, et que faire quand la fenêtre sera à sec avant sa remise : [`depense.md`](depense.md).

## 3. Les revues et la file

Trois revues par jour, à 10 h, 14 h et 19 h, publiées par toi en artefact ; entre elles, tout ce qui attend l'utilisateur s'écrit dans la file qu'elles montrent, jamais dans une question : [`revues.md`](revues.md). Un réglage à changer — un seuil de `reveil.py` ou de `prevision.py`, l'heure d'une revue, un hook — devient une issue du harnais, que la revue cite ([`orchestrateur/local-tasks.md`](../orchestrateur/local-tasks.md)).

## L'état sur disque

`.claude/regisseur/`, dans l'atelier du checkout principal, git-ignoré : `etat.json`, que seul `reveil.py` écrit (en service ou non, le cron et sa date, la dernière revue publiée et la dernière lue, le `slug` de l'artefact), et `file.md`, que tu écris. Le compte des revues manquées ne s'y garde pas : le script le recalcule à chaque appel, depuis le dernier message que l'utilisateur a tapé dans une session de ce dépôt (`origin.kind` à `human` dans les transcripts), ou le dernier commentaire qu'il a envoyé à Claude sur l'artefact de revue (une notification `artifact-auto-react` qui porte le `slug` d'`etat.json`) : il répond aux revues par là aussi (l'utilisateur, le 2026-12-17), si bien qu'une compaction ou une reprise ne perd rien.

## Garde-fous

- **Ne termine jamais un tour en service sur une attente de l'utilisateur** — ni `AskUserQuestion`, ni attente au premier plan.
- **Les règles de fusion ne changent pas la nuit** : un écran attend la validation de l'utilisateur, `--admin` ne sert qu'à une PR qui ne touche que `.claude/`, `docs/` ou le `README.md`, et un ticket `[Human]` ne se lance pas.
