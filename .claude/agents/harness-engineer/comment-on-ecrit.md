# Comment on écrit dans le harnais

Lu à l'étape 2 pour ses seuils, et à l'étape 6 avant d'écrire une ligne dans un skill, un agent ou `CLAUDE.md` ; `CLAUDE.md` § « What lives in `.claude/` » y renvoie. Ces fichiers sont lus par des humains et par des agents qui n'ont pas le contexte de leur rédaction.

## Contenu

- La forme d'un skill ou d'un agent
- Les seuils, et ce qu'ils protègent
- Ce que les relectures de l'utilisateur ont fixé
- `CLAUDE.md`

## La forme d'un skill ou d'un agent

Ce que [`writing-for-agents`](https://github.com/mattpocock/skills/blob/main/skills/productivity/writing-for-agents/SKILL.md) et le [guide d'Anthropic](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices) nomment, appliqué ici depuis le 2026-09-14 :

- **Une responsabilité par skill ou par agent, un seul propriétaire par règle** — on découpe le harnais comme on sépare les responsabilités des classes dans du code (l'utilisateur, le 2026-12-17). Une règle ou un fait vit chez le rôle qui le porte ; les autres renvoient par un lien d'une ligne, sans le redire, et le tableau de `CLAUDE.md` liste les skills et les agents sans paraphraser leur description, mis à jour dans le même commit que le fichier qu'il décrit. Un skill qui prend une responsabilité la retire à celui qui l'avait, dans le même commit : `regisseur` a repris à `orchestrateur` § 3 tout ce qui décide d'après les jetons, l'orchestrateur gardant la machine.
- **Le `SKILL.md` ou le fichier d'agent contient ce que toute exécution lit, et rien d'autre** : le rôle en trois lignes, les étapes dans l'ordre, chacune finie par ce qui dit qu'elle est faite, au plus cinq garde-fous.
- **La référence est un fichier frère, lu à l'étape qui en a besoin**, nommé à cette étape par son chemin relatif — frères d'un skill dans `.claude/skills/<nom>/`, frères d'un agent dans `.claude/agents/<nom>/`, que le chargeur d'agents ignore. **À un seul niveau** : un frère ne lie pas un autre frère, le modèle lit un lien de second niveau en `head -100`. Un frère de plus de 100 lignes ouvre sur `## Contenu`.
- **Un geste que deux rôles font est un skill que les deux appellent**, `Skill(skill: "…")` écrit à l'étape — nommer l'outil obtient l'appel, un `/nom` dans la prose ne l'obtient pas ([invocation.md](https://github.com/mattpocock/skills/blob/main/.agents/invocation.md)). Un fait que deux rôles lisent reste un frère chez le rôle qui le possède. Un skill neuf se paie en description toujours chargée : il ne se crée qu'avec deux appelants relevés.
- **La description est un pointeur, pas un résumé** : ce que le skill fait en une phrase, puis les déclencheurs, un par branche, à la troisième personne. Le contrat est dans le corps, chargé à l'invocation seulement. Un skill qu'aucun rôle n'appelle déclare `disable-model-invocation: true` : vérifié le 2026-09-14 sur Claude Code 2.1.270, il disparaît alors de la liste des skills de la session — sa description ne coûte plus rien à chaque tour, l'outil `Skill` le refuse, et seul `/<nom>` tapé par l'utilisateur l'invoque.
- **Une anecdote par règle, la plus probante, datée, avec ce qu'elle a coûté** — « constaté le 2026-08-27 sur OOTS-60 et OOTS-86 » vaut mieux qu'un adverbe. La deuxième n'apprend rien ; les audits les gardent toutes. Une anecdote dont le défaut est corrigé depuis se retire.
- **Un chiffre ne vit qu'à deux endroits** : l'audit qui l'a mesuré, et `orchestrateur/couts.md`, daté. Un skill qui a besoin d'un ordre de grandeur y renvoie ; un coût recopié devient une consigne fausse. Pas de seuil en pourcentage : un seuil se lit sur la valeur que l'outil rend.
- **Pas de no-op** — une consigne que le modèle suit déjà par défaut paie sa ligne pour rien ; **pas de négation d'un positif déjà écrit** — « ne fais pas X » rend X plus présent. Un garde-fou pare un geste que le modèle fait volontiers et qu'aucun positif ne couvre.
- **L'heure de cache du frontmatter d'un agent** (`experimental: cacheTtl: 1h`) a été essayée le 2026-09-09 et retirée : 5 % de gain dans son meilleur cas mesuré, et une attente sauvée de moins la fait basculer en surcoût (`orchestrateur/couts.md`). Elle ne redevient défendable que sur un rôle dont plus de 40 % du cache écrit est recréé après une attente, mesuré sur plusieurs passes — les deux termes, jamais le seul nombre de reprises à froid.
- **Une consigne sur la rédaction du harnais lui-même** (« ne repose pas `cacheTtl` », « pas de seuil en pourcentage ») va ici, pas dans le skill qu'elle concerne : `harness-engineer` est le seul rôle qui édite ces fichiers.
- **Une suppression qu'un skill ou un agent fait jouer par l'outil Bash écrit son chemin en entier** — `rm -rf /tmp/tmp.Xa3f`, jamais `rm -rf "$R"` ni `rm -rf "$(…)"` —, ou passe par une commande qui n'est pas `rm` : `git worktree remove "$WT"`, `find <chemin écrit> -delete`. Claude Code lit la commande avant de la jouer et demande une confirmation, même en mode bypass, pour un `rm` dont la cible vient d'une variable ou d'une substitution ([permission-modes § Critical paths](https://code.claude.com/docs/en/permission-modes#critical-paths)) : un agent de fond attend alors une réponse qui ne vient pas (décidé en session le 2026-12-22, OOTS-512). La vérification lit la ligne de commande, les sous-shells et les scripts passés par `sh -c`, pas un script lancé par son nom : les `rm` d'un script versionné, comme les `trap 'rm -rf "$BANC"' EXIT` de ses essais, passent sans question.

## Les seuils, et ce qu'ils protègent

`.claude/agents/harness-engineer/scripts/forme.py` les applique ; un `!` est un constat.

| Seuil | Valeur | Ce qu'il protège |
| --- | --- | --- |
| lignes d'un `SKILL.md` ou d'un agent | 150 (jamais plus de 200) | qu'une consigne au § 4 bis pèse autant qu'au § 1 |
| caractères d'une description | 400 (la limite documentée est 1 024) | chaque tour de chaque session, où toutes sont chargées |
| garde-fous | 5 | qu'ils restent lus |
| sommaire d'un frère | dès 100 lignes | qu'une lecture partielle voie tout ce qu'il contient |
| paragraphes en double (`--doublons`) | 0 | qu'un fait ait un endroit |
| mots de `CLAUDE.md` | `PLAFOND_CLAUDE_MD` de `forme.py`, abaissé par la passe qui coupe, jamais relevé | chaque tour de chaque agent, qui le lit en entier |

## Ce que les relectures de l'utilisateur ont fixé

- **Le langage courant.** Dire la chose plutôt que son image : « un ticket sans sous-issue », pas « une feuille » ; « on te donne », pas « l'intrant ». Un terme d'API Linear n'est pas un statut de l'équipe. La règle vaut pour tout texte qu'un humain lit ; ses exemples sont dans [`.claude/rules/textes.md`](../../rules/textes.md).
- **Un titre dit ce qui doit être vrai**, pas ce qu'on interdit — la liste des interdits, elle, a sa section « Garde-fous », et c'est la seule.
- **Une règle abstraite liste ses cas.** « Dès qu'un lecteur pourrait en faire plus » ne se lit pas ; « le cas symétrique d'une règle, le reste d'un chapitre, les champs optionnels d'un format » se lit.

## `CLAUDE.md`

**`CLAUDE.md` est lu en entier à chaque tour.** [HumanLayer](https://www.humanlayer.dev/blog/writing-a-good-claude-md) conseille moins de 300 lignes, et [Claude Code](https://code.claude.com/docs/en/features-overview#understand-context-costs) moins de 200 ; mais un paragraphe y tient sur une ligne, et le compte des lignes ne voit plus ce qui grossit — 276 lignes le 2026-09-15, 289 le 2026-11-30, quand les mots passaient de 6 497 à 7 719. Il se mesure donc en mots, contre le plafond de `forme.py` : y ajouter, c'est y retirer autant, ou renvoyer vers un skill qui ne se charge qu'à l'invocation.
