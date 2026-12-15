# Le gabarit d'une issue

Lu à la rédaction du jet (CRÉER, étape 3).

**Une seule nature : la `US`**, un sujet qu'on relit comme un tout, pour un acteur nommé — et **pas de hiérarchie** : ni parent, ni sous-issue. Un sujet trop gros se découpe en plusieurs `US` de plain-pied, reliées par `blockedBy` quand l'ordre compte. Il n'y a pas de ticket technique : les questions techniques que soulève une `US` sont levées par l'ouvrier en planifiant, et réglées en implémentant. L'outillage, la dette et l'exploitation s'écrivent aussi en `US`, avec l'exploitant ou le développeur pour acteur — ce qu'ils veulent voir vrai, pas ce qu'il faut coder.

Titre en français : `US - `, puis une phrase qui dit ce qui sera vrai, verbe à l'infinitif, **le sujet dans ses premiers mots** : `US - Ne plus recopier la version du chargeur dans les vues`. Le panneau des sous-agents et l'aperçu de Linear ne montrent que le début du titre, où « Faire échouer dans GoodJob un job de… » ne dit encore rien (demandé par l'utilisateur le 2026-12-15). Pas de deux-points imposé : entre « Version du chargeur de la carte : la lire à un seul endroit, plus dans les vues » et la phrase ci-dessus, l'utilisateur a choisi la phrase (2026-12-15). Les mots sont ceux de [`.claude/rules/textes.md`](../../rules/textes.md) : `[Human] N'exposer de Domibus que le MSH` est devenu `[Human] Ne publier de Domibus que son point de réception des messages`. Un ticket dont seul l'utilisateur peut faire le livrable — un geste sur le serveur, une saisie dans une console de la Commission — se préfixe `[Human] US - …` **et** a le label `Human` : les deux ensemble, c'est ce qui le sort de la file des ouvriers (nommé ainsi par l'utilisateur le 2026-10-15).

### L'en-tête

```md
|  |  |
| -- | -- |
| **Chapitre** | [4.6 — Règles métier](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932928) |
| **Acteur** | Data Service |
| **Priorité** | MUST |
| **Description** | En tant que **Data Service**, je dois **rejeter une requête dont l'identifiant a déjà été traité**, afin que **le correspondant ne puisse pas rejouer un échange**. |
```

- **Chapitre** : celui qui fonde le ticket, lié. Sans chapitre — exploitation, outillage, dette — écris `**Aucun** — <à qui il sert, et ce qu'il lui épargne>` : un ticket que les TDD ne fondent pas se justifie par ce qu'il apporte (`CLAUDE.md` § This repository implements the TDD).
- **Acteur** : un coin du modèle à quatre coins — *Evidence Requester*, *Evidence Provider*, *Data Service*, *Preview Space* — ou l'exploitant, pour la console. Cette application parle à des machines : nommer le coin qui agit rend l'énoncé vrai, là où un usager humain inventé le rendrait faux.
- **Priorité** : la force normative de ce qu'on implémente — `MUST`, `SHOULD`, `COULD` —, pas la priorité Linear, qui se calcule par `priorite.md`.
- **Description** : *En tant que / je dois / afin que*, trois segments en gras, une phrase.

### Le corps

```md
## Contexte

<Deux à cinq lignes : d'où vient le besoin, ce qui existe déjà, ce qui a été décidé et où. Pas d'exposé du chapitre — il est lié.>

Spécifié contre `main` à `<commit>`, le <date>.

## Règles de gestion

| RG | Description | Source |
| -- | -- | -- |
| RG1 | Une requête dont l'identifiant a déjà été reçu est rejetée par une exception `EDM:ERR:0006`. | [`R-EDM-REQ-S009`](lien) |

## Critères d'acceptance

| CA | Description | RG |
| -- | -- | -- |
| CA1 | **Étant donné** une requête déjà traitée, **lorsque** la même arrive de nouveau, **alors** la réponse est une `ExceptionResponse` avec `EDM:ERR:0006` et aucun justificatif n'est produit. | RG1 |

## Hors périmètre

- Ne traite pas la réponse en erreur côté requêteur, qui est OOTS-nn.

## Vérification

`make test`, `make schematron`. Un scénario de bout en bout : …
```

Ce que chaque section doit à son lecteur :

- **Le contexte ne contient aucun fait qu'une RG ou un CA n'utilise.** Chaque affirmation vérifiable — un compte de règles, ce qu'un fichier fait, ce qu'un voisin contient — est une affirmation qu'un relecteur ira vérifier, et celle qu'aucune règle n'exploite lui coûte cette vérification pour rien : le 2026-09-17, deux jets de 766 et 1 096 mots de contexte ont reçu un quart de leurs incohérences sur ce seul paragraphe. L'enquête qui a mené au ticket va en commentaire si elle doit survivre, pas dans la description. Le contexte finit par la base — le commit de `main` et la date — pour que `relire-le-jet.py` dise ce qui a bougé depuis, et qu'un lecteur sache contre quoi le ticket a été vérifié.
- **Chaque règle de gestion cite sa source, et la source est un lien** : une règle nommée, un chapitre, un `.sch`, un XSD, un article de règlement, une RFC. Deux exceptions — une décision locale déjà rendue, citée avec le ticket ou le commentaire qui la rend ; une contrainte du dépôt, citée avec le fichier. Une RG sans source n'est pas fausse, elle est invérifiable, et cela suffit à laisser le ticket en `À compléter`. Une RG dit ce que le texte dit : pas un *may* durci en « doit », pas un acteur prêté à un passage qui n'en nomme aucun.
- **Chaque critère se lit comme un test qu'on saurait écrire** : un sujet, un déclencheur, un résultat observable, en *Étant donné / Lorsque / Alors* — la forme des scénarios Cucumber du dépôt. « Les erreurs sont gérées » est une intention ; « la réponse contient `EDM:ERR:0006` et aucun justificatif n'est produit » est un critère. Chaque CA renvoie à sa RG ; une RG sans CA est une règle qu'on ne prouvera pas.
- **Le hors-périmètre dit ce que le ticket ne fait pas**, dès qu'un lecteur pourrait raisonnablement en faire plus : un chapitre dont on n'implémente qu'une partie, un format à champs optionnels, une règle qui a un pendant symétrique. C'est ce qui empêche les deux fautes que `CLAUDE.md` nomme — inventer, reconduire — au moment où elles se commettent : chez quelqu'un qui a lu un ticket muet et rempli le silence. Une ligne par exclusion, avec le ticket qui la traite s'il existe.
- **La vérification tient lieu de définition de fini** : des commandes qu'on joue vraiment (`make test`, `make schematron`, `make e2e`), et ce qu'on doit y voir.

Ce qui **n'y est pas** : de maquette (il n'y en a pas), d'estimation (l'équipe n'en fait pas), de section « solution » ou « pistes techniques », de DOR/DOD, et aucune instruction adressée à un agent — un ticket décrit un travail, il ne donne pas d'ordre à qui le lit. Une question encore ouverte, si l'utilisateur l'a différée, se dit **telle quelle** dans une section `## Questions ouvertes`, jamais masquée derrière une formulation affirmative — et le ticket reste en `À compléter`, ce qui est exactement ce qu'il faut.
