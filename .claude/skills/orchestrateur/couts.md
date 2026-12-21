# Les coûts, mesurés

Lu pour dimensionner un lot, ou quand un skill a besoin d'un ordre de grandeur. **Chaque chiffre a sa date, et se remesure par `mesurer-les-jetons` avant de servir** : un chiffre recopié devient une consigne fausse. Tous ceux-ci sont dédoublonnés par `message.id`.

## Contenu

- Un ticket livré
- Une passe de revue, la queue de livraison
- Un ticket écrit
- Une attente, une reprise
- L'heure de cache du frontmatter
- La machine
- La fenêtre de cinq heures et la semaine

## Un ticket livré

**Relevé du 2026-09-09**, à la commande `neufs` de `mesurer-les-jetons`, sur les neuf tickets livrés les 7 et 8 septembre — arbres de relecteurs compris, toutes invocations d'un même ticket additionnées.

| Ticket | Ce qu'il a demandé | Jetons neufs, arbre compris |
| --- | --- | --- |
| OOTS-187 | plan puis livraison, une passe | 0,63 M |
| OOTS-177 | quatre invocations, reprises courtes | 1,13 M |
| OOTS-185 | plan puis livraison | 1,24 M |
| OOTS-190 | plan puis livraison | 1,48 M |
| OOTS-178 | trois invocations | 1,60 M |
| OOTS-191 | plan puis livraison | 1,63 M |
| OOTS-189 | plan puis livraison | 1,81 M |
| OOTS-180 | cinq invocations, quatre passes de revue | **5,60 M** |

**Retiens ~1,6 M pour un ticket qui converge en une ou deux passes, et jusqu'à 5,6 M quand la revue demande plusieurs passes** : quatre passes, un bloquant réel, un rebase. La planification en est la part la plus légère (0,1 à 0,2 M) ; la dépense est dans les passes de revue et dans la queue de `ship-plan`.

**Écrire un ticket coûte à peu près ce que coûte le livrer** : mesuré le 2026-09-09, 1,66 à 1,86 M pour une passe de `spec-nerd`, sous-agents compris — et une passe écrit un ticket, parfois quatre. C'est pourquoi le `spec-nerd` du § 5 bis se compte comme un ouvrier de plus dans le budget d'un lot.

## Une passe de revue, la queue de livraison

**La revue est la phase chère** : planifier et implémenter réunis pèsent ~0,3 M, une seule passe de revue 0,7 à 1,0 M — relevé du 2026-09-09 sur les cinq éventails de sept relecteurs des 8 et 9 septembre. `review-loop` est en éventail — plusieurs relecteurs par passe, chacun lisant le diff entier, et leurs jetons sont les tiens. Quand le budget est compté, regarde le nombre d'ouvriers **en phase de revue**, pas le nombre d'ouvriers.

La queue de `ship-plan` — attendre la CI, refondre l'historique, récrire la description de la PR, monter les écrans — a été mesurée à 0,8 à 1,8 M par ticket le 2026-09-09, le deuxième poste après la revue.

## Un ticket écrit

**Un ticket écrit coûte autant qu'un ticket livré, et le lot ne s'arrête pas au `LIVRÉ`.** Le `spec-nerd` du § 1 bis et celui des reliquats du § 5 bis se paient sur le même compte que les ouvriers, et ils ne sont pas petits — chacun lance des `tdd-nerd` qui lisent un corpus entier, et la boucle avec le contradicteur en rajoute une par passe. **Relevé du 2026-09-09**, onze invocations du 1er au 9 septembre, arbre compris (jetons neufs) :

| Ce qu'il faisait | Jetons neufs | Enfants |
| --- | --- | --- |
| une issue hors domaine (outillage, tests) | 0,15 à 0,25 M | 0 à 1 `tdd-nerd` |
| une issue du domaine, un `tdd-nerd` | 0,3 à 0,6 M | 1 `tdd-nerd` |
| une issue relue par le contradicteur jusqu'à convergence | **1,9 M** | 3 `contradicteur` |
| compléter ou mettre à jour un projet après une livraison | 0,9 à 1,9 M | 1 à 3 `tdd-nerd` |
| écrire les reliquats d'un lot, quatre tickets d'un coup | 1,7 M | 3 `contradicteur` |

D'où deux règles de dimensionnement. **Un besoin dit en une phrase se budgète comme un ticket** : 0,5 M s'il touche au domaine, 2 M s'il touche au code existant et donc au contradicteur — avant de proposer l'ouvrier qui suivra. **Et un lot livré n'est fini qu'après son `spec-nerd` de reliquats** : garde-lui 1 à 2 M selon ce que l'utilisateur retient, ou dis à l'avance qu'il attendra la recharge — la liste retenue est dans ton compte rendu, elle ne se perd pas. Ce qui ne se fait pas : lancer un lot sans avoir lu le reste et le rythme de la semaine, et découvrir que les reliquats n'ont plus de budget.

## Une attente, une reprise

Le cache (`ttl` d'une heure au 2026-09-09, cinq minutes quand la session est en dépassement) et ce qu'une attente coûte, relevé les 8 et 9 septembre : sur **42 attentes de cinq minutes ou plus, 30 ont gardé leur cache**, dont des attentes de 22, 31, 33 et 54 minutes. Les douze reprises à froid, de 130 à 300 k chacune, se concentrent sur cinq agents — et sur les onze `spec-nerd` du 1<sup>er</sup> au 9 septembre, avant qu'une heure de cache leur soit donnée, elles valaient 4,23 M sur 7,67 M.

**Deux conséquences tiennent quel que soit le TTL, et ce sont des règles de lancement.** Le prix d'une attente est **la taille du contexte du parent**, pas celle du sous-agent : un parent qui a lu en vrac paie quatre fois plus cher chacune de ses attentes qu'un parent sobre. Et **le prix est par attente, pas par sous-agent** : sept relecteurs lancés dans le même message coûtent une reprise, trois passes séquentielles en coûtent trois. C'est pourquoi `review-loop` est en éventail, et pourquoi les ouvriers du même relevé n'ont, à une exception près, que leur reprise initiale à 0,06 M.

**Un contexte long se repaie à chaque tour, et c'est là que part l'essentiel** : vingt à vingt-cinq fois les jetons neufs, en cache relu — un rapport que les optimisations n'ont pas bougé, elles n'ont réduit que l'absolu. Un agent repris rejoue tout son transcript, donc sa dépense par action ne cesse de croître. Reprendre n'étale pas la dépense, ça l'augmente — et un ouvrier arrêté tard vaut mieux être **relancé de zéro sur une branche déjà poussée** quand ce qui reste tient dans un contexte neuf. Les quatre invocations du relevé ci-dessus sont exactement cela, et la moins chère a coûté 0,21 M là où reprendre l'ouvrier d'origine en aurait coûté plusieurs.

**Une erreur d'API (`429`, `529 Overloaded`) ne change rien à ce calcul, et c'est le piège.** La requête refusée ne coûte rien — `usage` à zéro —, mais le « reprends là où tu t'étais arrêté » qui suit rejoue tout le transcript, et le premier tour d'une reprise a coûté un demi-million de jetons le 2026-09-03, six fois de suite, pour un agent qui n'a rien produit ce jour-là. Un `529` sur un agent ne dit rien de toi — ta session tourne, puisqu'elle a reçu l'échec — mais il dit que la plateforme sature : laisse passer une demi-heure au moins avant de reprendre, et double l'attente à chaque nouvel échec, plutôt que de relancer toutes les dix minutes. Et quand ce qui reste tient dans un brief court, c'est un agent **neuf** qu'on lance, pas l'ancien qu'on réanime — le brief coûte quelques milliers de jetons, la réanimation en coûte des centaines de milliers.

**« Quand ce qui reste tient dans un contexte neuf » est la condition, pas une formalité.** Une revue d'écran ne la remplit jamais : ce qui revient est une correction à des gabarits et des clés que l'ouvrier a posés, et qu'un neuf devra redécouvrir avant de pouvoir l'appliquer — le briefing qui remplace ce contexte coûte plus cher que le contexte lui-même. Le calcul de jetons ci-dessus ne dit rien du verdict à traiter ; ne l'invoque pas pour contourner le § 5.

## L'heure de cache du frontmatter

**L'heure de cache du frontmatter a été essayée et retirée : ne la repose pas.** Le frontmatter d'un agent accepte `experimental: cacheTtl: 1h`, et `spec-nerd` l'a eue le 2026-09-09, de 15:01 à 19:20. Le calcul de sa seule passe sous ce réglage, aux [tarifs publiés](https://platform.claude.com/docs/en/build-with-claude/prompt-caching) — écriture à une heure 2× l'entrée de base, à cinq minutes 1,25×, lecture 0,1× :

| | Base d'entrée équivalente |
| --- | --- |
| pénalité, 610 861 jetons écrits × (2 − 1,25) | −458 146 |
| gain, 473 773 jetons lus au lieu d'être réécrits sur deux attentes de 9,5 et 7,5 min | +544 839 |
| **net** | **+86 693, soit 5 % de 1,73 M** |

**La pénalité mange 84 % du gain, et une attente sauvée de moins fait basculer à 11 % de surcoût.** Un réglage qui gagne 5 % dans son meilleur cas mesuré ne vaut pas le paragraphe qu'il coûte à lire. Il ne redeviendrait défendable que sur un rôle dont **plus de 40 % du cache écrit** est recréé après une attente, mesuré sur plusieurs passes — l'ouvrier est à 13 % (5,11 M écrits, 0,69 M recréés sur ses seize invocations des 8 et 9 septembre, concentrés sur une seule), et `spec-nerd` n'y était que par accident de découpage. Mesure les deux termes avant de reposer la clé, jamais le seul nombre de reprises à froid.

## La machine

**La machine se lit à deux étages, et les deux se remesurent.** L'hôte a 12 CPU et 30 Gio (`/proc/meminfo`, 2026-11-23) ; `agent-vm` plafonne une VM à la moitié de l'hôte — 6 CPU et 15 Gio —, et ce plafond est **par VM, pas par flotte** : `agent-vm doctor` rend les deux chiffres et prévient quand la somme des VM debout dépasse l'hôte, mais il ne se lance que depuis l'hôte — `agent-vm` n'existe pas dans la VM, où l'on en reste à `free -h`. Une VM n'a pas de ballon mémoire, donc ce qu'elle a touché une fois, l'hôte le paie jusqu'à son arrêt : on la dimensionne au plafond qu'on accepte de payer, pas à sa consommation vive. La VM de ce poste a **6 vCPU / 11 Gio vus pour 12 déclarés / 59 Gio** (relevé du 2026-11-23, après redimensionnement ; elle était à 4 vCPU / 5,8 Gio / 40 Gio depuis le 2026-11-04, quand l'hôte n'avait encore que 14 Gio — c'est ce chiffre-là qui l'avait dimensionnée). Son swap est du zram, la moitié de sa RAM, recréé à la bonne taille à chaque démarrage : **une pression mémoire nulle n'y est donc pas la preuve d'une marge**, les pages étant compressées sur place avant que la pression n'apparaisse.

**Ce qu'une pile d'ouvrier y pèse**, conteneur par conteneur (`docker stats --no-stream`, 2026-11-23) : domibus 1,023 Gio, mysql 472 Mio, web 234, worker 191, postgres 83, faux FranceConnect+ 32 — **2,0 Gio la pile complète**. Un ouvrier qui ne joue que `make test` ne tient qu'un postgres, ~0,1 Gio. **Et ce qui précède les ouvriers se paie en deux parts, qu'il faut séparer** : le système et le démon Docker, VM à vide — aucune pile, aucun agent —, prennent **0,6 Gio** (`free`, 2026-11-23) ; les sessions Claude elles-mêmes prenaient en plus ~1,1 Gio au même relevé, mais pour les sessions alors vivantes et sans être ventilées par agent, donc ce chiffre-là reste à mesurer sous un vrai lot. **D'où le plafond : N piles complètes demandent 0,6 Gio, plus ce que pèsent les N agents, plus 2,6 N Gio** — 2,0 au repos, 2,6 en fin de bout-en-bout —, à confronter à ce que `free -h` vient de rendre. **Deux piles Domibus tournent ensemble** (2026-12-21, deux worktrees, `make setup` dans les deux à la fois puis `make e2e` dans les deux à la fois) : les mêmes 97 scénarios passent dans chacune — les 7 du kit Node échouent dans les trois passes, son profil `kit-node` n'étant pas monté —, en 18 min 26 et 18 min 47 contre 18 min 13 pour une seule, avec deux autres piles `web` et la flotte debout ; une pile pèse alors 2,6 Gio en fin de bout-en-bout, dont Domibus 1,4, la VM a eu au plus 8,0 Gio pris sur 11,7, 3,9 encore disponibles, et `io some avg10` n'a pas passé 12,5. Le « se battent jusqu'au timeout » d'avant datait d'avant le décalage des ports par worktree. Sur 5,8 Gio cela faisait deux piles sans marge ; c'est sur ce relevé que le « quatre jamais » d'avant avait été calibré, et il confondait les deux premières parts. Le disque est l'autre mur, et il s'approche sans prévenir : 9,9 Gio libres sur 40 avant l'agrandissement du 2026-11-23, 30 sur 60 après, et `io full` est la seule ligne non nulle de `/proc/pressure/`.

**Relevé sur la VM de l'ancien poste**, pour comparaison, avec trois ouvriers au travail et six conteneurs debout, sur 2 vCPU / 8 Gio / 40 Gio : 3,6 Gio de RAM sur 7,8 (dont 0,5 pour les conteneurs), 16 Gio de disque sur 40, `/proc/pressure/memory` à zéro. Rien n'y était saturé — **le facteur limitant y était les deux cœurs**, que trois suites de tests simultanées se disputaient.

## La fenêtre de cinq heures et la semaine

**Le budget arbitre de nouveau, et c'est la fenêtre de cinq heures qui coupe.** Relevé du 2026-12-08 (`mesurer-les-jetons` § 2) : la fenêtre vaut **~16 M** de jetons neufs — 16,3 M dépensés de son ouverture à 09:40 jusqu'à la coupure de 11:27, et 16,0 à 16,9 M l'après-midi par deux méthodes —, soit **~3,3 M/h** tenables jusqu'à sa réinitialisation. Une racine active, ouvrier et ses relecteurs ou `spec-nerd`, en coûtait 0,8 à 1,4 M/h en moyenne, et un ouvrier **en revue 2,2 à 3,4 M/h** (OOTS-351, quatre passes sur une PR ; OOTS-398) : une fenêtre ne tient qu'**un ouvrier en revue et deux qui planifient ou implémentent**, ou trois hors revue. Ce matin-là, deux orchestrateurs tenaient ensemble sept à huit ouvriers et trois `spec-nerd`, 9 M/h : la fenêtre a duré 1 h 47. La semaine, ~93 M par différence entre deux lectures du même jour (c'était ~114 M le 2026-11-03), vaut moins de six fenêtres pleines — elle ne coupe qu'une flotte qui vide chaque fenêtre l'une après l'autre. **Une reprise après coupure se paie à froid** : à la réinitialisation de 14:40, les agents coupés ont réécrit 3,68 M de cache en dix minutes, le quart de la fenêtre suivante avant tout travail. [`regisseur`](../regisseur/SKILL.md) joue `prevision.py` avant chaque lot et chaque relance : un forfait se change dans les deux sens, et ces chiffres avec lui.
