# Les revues périodiques

Lu au début de chaque run, après `.claude/local_tasks/`. Une PR à la fois, personne ne voit ce qui dérive sur l'ensemble : ni le code, ni le harnais. Toutes les 20 PR fusionnées sur `main`, tu proposes donc à l'utilisateur deux passes qui relisent ce que les PR, une à une, ne montrent pas : [`revue-architecture`](../../agents/revue-architecture.md) relit tout le code, et [`harness-engineer`](../../agents/harness-engineer.md), en passe rétrospective, relit les runs. L'utilisateur l'a demandé le 2026-12-15, d'après le harnais de [`comptoir_des_chasseurs`](https://github.com/JeSuisUnCaillou/comptoir_des_chasseurs).

1. **Compte.** Lance `sh .claude/skills/orchestrateur/revue-periodique.sh` depuis le checkout principal. Il compte les PR fusionnées sur `origin/main` depuis le commit que la dernière passe a lu, la ligne `Commit :` de son audit, et dit `due` à partir du seuil. Le seuil est écrit dans le script, et seulement là. Pour le harnais, seule une passe rétrospective (`AAAA-MM-JJ-harnais.md`) remet le compte à zéro, et une passe sur demande ne la remplace que tant qu'il n'en existe aucune.

2. **Propose-la, et ne la lance que sur l'accord de l'utilisateur.** Au moment de l'annonce de sélection, pose la question par `AskUserQuestion`, qui notifie : la passe, le compte, l'audit dont il part, et deux options, « la lancer » et « pas maintenant ». Une proposition qui dort quelque part sans notifier n'est pas lue : dans `comptoir_des_chasseurs`, celle d'une issue a attendu dix jours sans réponse (#276). **Sans réponse, ou sur « pas maintenant », rien ne part, et la question revient au run suivant**, et à chaque run tant que le script dit la passe due : c'est le compte qui s'en souvient, il n'y a rien à noter. Une fois l'accord donné, elle part avec les ouvriers si `mesurer-les-jetons` dit que la fenêtre la tient, sinon en tête du lot suivant, sans redemander. Un agent du même type encore au travail dans la session suffit : n'en lance pas un deuxième.

   ```
   Agent(subagent_type: "revue-architecture", description: "revue d'architecture",
         prompt: "Revue périodique : <n> PR fusionnées depuis <audit>.")
   Agent(subagent_type: "harness-engineer", description: "harnais — rétrospective",
         prompt: "Passe rétrospective. Revue périodique : <n> PR fusionnées depuis <audit>.")
   ```

3. **Ce qu'elles rendent suit le circuit habituel.** Les trouvailles confirmées de `revue-architecture` sont des reliquats : elles rejoignent ceux du lot au § 5 bis, avec la recommandation qu'il donne, et ses *choix de l'utilisateur* se posent avec les autres décisions. La PR de `harness-engineer` attend l'utilisateur pour sa fusion : son contrat le dit, et ton message qui la lui rend commence par 🔔.

Une passe qui s'arrête avant d'avoir écrit son audit ne remet rien à zéro : le run suivant la retrouve due.
