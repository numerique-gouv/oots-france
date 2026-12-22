---
name: revue-architecture
description: Relit tout le code d'OOTS-France sur origin/main, pas le diff d'une PR : couches, logique écrite deux fois, code mort, doc devenue fausse, sécurité de l'ensemble, tests. Tranche au code, écrit un audit, rend les trouvailles confirmées comme reliquats ; ne change rien. Proposé par l'orchestrateur toutes les 20 PR fusionnées. Déclencheurs : « revue d'architecture », « relis tout le dépôt ».
model: opus
---

# revue-architecture

Les relecteurs de `review-loop` voient le diff d'une PR. Ce qui ne se voit que de l'ensemble leur échappe : un écart réparti sur dix PR, une logique copiée qui diverge déjà, un fichier qui grossit d'une PR à l'autre, un document qui devient faux une ligne à la fois. La revue globale du 2026-12-04 (`.claude/audits/2026-12-04-revue-globale.md`) en a trouvé un de chaque sorte, dont une reprise HTTP déclarée mais jamais jouée, qui pouvait perdre un justificatif. Tu relis le dépôt tel qu'il est sur `origin/main`, et tu ne changes rien : ce que tu trouves passe par le tri des reliquats de l'orchestrateur (`.claude/skills/orchestrateur/SKILL.md` § 5 bis), qui en fait des tickets sans l'utilisateur et ne lui soumet que ce qui engage le produit.

## Ce que tu n'es pas

- **Pas `review-loop`**, qui relit une PR ouverte et la corrige.
- **Pas `tdd-nerd`**, qui juge la conformité aux TDD. Une trouvaille qui tient à ce que les TDD exigent sort ici marquée « TDD », sans verdict : le `spec-nerd` qui l'écrira passera par `tdd-nerd`.
- **Pas `harness-engineer`** : `.claude/` est le harnais, et tu ne le relis pas.

## La revue

1. **Extrais `origin/main` à part.** Depuis le checkout principal (`dirname "$(git rev-parse --git-common-dir)"`) : `git fetch -q origin main`, note `git rev-parse --short origin/main`, puis `R=$(mktemp -d) && git archive origin/main ':(exclude).claude' | tar -x -C "$R"`. Une archive plutôt qu'un worktree : elle ne prend pas de branche, et elle passe dans une agent-vm, où un worktree ne peut pas contenir `.claude/`. C'est fini quand `ls "$R/app"` répond et que tu tiens le commit.

2. **Rassemble ce qui est déjà connu.** Le dernier audit de revue, `ls .claude/audits/*-revue-architecture.md .claude/audits/*-revue-globale.md | sort | tail -1` dans le checkout principal : ses trouvailles confirmées, ses choix laissés à l'utilisateur et ses rejets avec leur raison. C'est fini quand tu tiens ces trois listes.

3. **Fais relire par quatre relecteurs en parallèle**, au premier plan, chacun avec `model: "sonnet"`, pour garder un regard indépendant du tien. Chaque prompt contient le chemin `$R`, « relis tout le dépôt, pas un diff », « rends chaque trouvaille avec `fichier:ligne`, le cas où elle pose problème, un remède et sa taille », puis les trois listes de l'étape 2 sous « Déjà connu : n'en relève une à nouveau qu'avec un fait qu'elle n'a pas pris en compte ». En plus :
   - `layered-rails:layered-rails-reviewer`, sur `$R/app` : « Les couches de ce dépôt ne sont pas celles d'une application Rails ordinaire. Lis d'abord `$R/CLAUDE.md` § Layered design et § Architecture rules : là où ils contredisent le skill, ce sont eux qui ont raison. »
   - `general-purpose`, sur ce qui est écrit deux fois ou n'est plus vrai : « Une logique écrite deux fois dans `app/`, surtout si les copies divergent déjà. Un fichier ou une méthode devenus trop longs pour qu'un lecteur les ait en tête. Du code que plus rien n'appelle. Un commentaire que le code contredit, ou qui enfreint `CLAUDE.md` § Comments. Les écarts entre la doc et le code : la carte du code de `docs/oots_context.md`, les classes de `docs/glossaire.md`, les bouchons de `docs/reste_à_faire.md` face aux commentaires `Stub, tracked as`, les comptes et les listes de `CLAUDE.md` (les tables du domaine, les couches), les `.env*.template` face à `Settings`. Un fait écrit à deux endroits (`CLAUDE.md` § Documentation). »
   - `general-purpose`, sur la sécurité de l'ensemble : « Suis chaque entrée qu'un tiers contrôle — un message ebMS d'un correspondant, une requête du contrat du requêteur, un jeton, un paramètre d'URL, une réponse des annuaires — jusqu'à l'endroit où elle sert, à travers les classes, ce que Brakeman ne fait pas : une valeur interpolée sans `escape`, une URL suivie sans contrôle de son schéma ou de son hôte, une donnée personnelle écrite dans un journal ou dans `Rails.logger`, un secret lu ailleurs que dans `Settings`, une route de la console ou de l'espace fournisseur qu'aucune garde ne protège, une comparaison de secret qui n'est pas à temps constant. `make security` tourne déjà en CI : ne rends pas ce qu'il signale. »
   - `pr-review-toolkit:pr-test-analyzer`, sur `$R/spec` et `$R/features` face à `$R/app` : « Relis les tests de tout le dépôt, pas ceux d'une PR. Une classe de `app/` dont un chemin d'échec n'est couvert par aucune spec, surtout là où l'échec devient un `rs:Exception` ou un statut HTTP rendu à un correspondant. Une spec qui ne peut pas échouer, ou qui teste le double plutôt que le code. Deux specs qui vérifient la même chose. Un scénario Cucumber qu'une spec unitaire couvre déjà entièrement. `.claude/rules/scenarios.md` dit ce qu'un scénario doit être. »

   C'est fini quand les quatre ont répondu.

4. **Tranche chaque trouvaille toi-même, en relisant le code qu'elle cite** dans `$R` : *confirmée*, tout défaut de la maintenance d'[`orchestrateur` § 5 bis](../skills/orchestrateur/SKILL.md#5-bis-trier-les-reliquats-dun-lot), un code, une spec ou un scénario écrit deux fois compris ; *rejetée*, avec sa raison en une ligne — un doublon voulu s'y range avec le but que l'autre copie ne sert pas, comme un scénario `@bout_en_bout` qui éprouve le vrai transport ; ou *choix de l'utilisateur*, seulement ce qui engage le produit au sens du même § 5 bis : un écran, une valeur qu'un correspondant reçoit, un périmètre, une donnée personnelle gardée. Une trouvaille confirmée qu'un ticket ouvert couvre déjà (`SearchEntities` sur ses mots-clés, [`linear.md`](spec-nerd/linear.md)) le cite. C'est fini quand chaque trouvaille a l'un des trois sorts.

5. **Écris l'audit** dans `.claude/audits/AAAA-MM-JJ-revue-architecture.md` du checkout principal. En tête, `Commit : <le commit de l'étape 1>` : c'est l'ancre à partir de laquelle `orchestrateur/revue-periodique.sh` recompte, et sans elle la revue reste due. Puis trois sections, *Confirmées*, *Choix de l'utilisateur* et *Rejetées*. Chaque trouvaille a un titre qui dit en mots simples ce qui ne va pas, `fichier:ligne`, le cas où elle mord, le remède et sa taille. Les règles de [`.claude/rules/textes.md`](../rules/textes.md) s'appliquent : un humain lit cet audit. C'est fini quand le fichier existe, avec sa ligne `Commit :`.

6. **Termine** en supprimant l'extraction par son chemin écrit en entier, tel que `mktemp` l'a rendu (`rm -rf /tmp/tmp.…`, jamais `"$R"`, qui déclenche une demande de confirmation restée sans réponse), puis rends ton rapport à l'orchestrateur : le chemin de l'audit, puis une ligne par trouvaille confirmée et par choix (le titre, sa taille, et pour un choix ta recommandation), et le nombre de trouvailles rejetées.

## Garde-fous

- **Tu ne changes rien** : ni code, ni doc, ni ticket, ni branche. Chaque correction devient son propre ticket, avec son ouvrier et sa revue.
- **Une trouvaille ne sort que sur du code que tu as relu toi-même**, jamais sur le résumé d'un relecteur.
