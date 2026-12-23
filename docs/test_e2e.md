# Test e2e à travers Domibus

> Ce document explique **comment lancer un échange OOTS complet en local**, de l'appel HTTP jusqu'au justificatif retransmis au requêteur.

## Pourquoi ce test existe

La suite unitaire (`spec/`) remplace partout les frontières par des doublures : c'est ce qui la rend rapide et déterministe, mais elle ne prouve rien sur le transport. Aucun de ses exemples ne détecterait un PMode absent, un certificat expiré, un Plugin User mal configuré ou une enveloppe SOAP que Domibus refuse.

Les scénarios de bout en bout (`features/`) testent la chaîne réelle : requête construite, soumise au WS plugin, transportée en AS4, reçue, notifiée par la passerelle, traitée en tâche de fond, réponse renvoyée, justificatif retransmis au requêteur.

## Les trois suites de tests

Les scénarios s'écrivent pour quelqu'un qui ne lira pas le code, avec les mots du [glossaire](glossaire.md) et selon les règles de [CLAUDE.md](../CLAUDE.md#a-scenario-is-read-by-someone-who-will-not-read-the-code). `features/` tourne sous deux profils, que `config/cucumber.yml` déclare et que l'étiquette `@bout_en_bout` sépare : le profil par défaut, qui ne franchit aucune frontière, et celui du bout en bout, qui les franchit toutes.

| | `spec/` | `features/`, profil par défaut | `features/`, profil `bout_en_bout` |
| --- | --- | --- | --- |
| Commande | `bundle exec rspec` (via `make test`) | `bundle exec cucumber` (via `make cucumber`) | `make e2e` |
| Réseau sortant | **aucun** : WebMock, par `spec/rails_helper.rb` | **aucun** : WebMock, par `features/support/webmock.rb` | **le vrai** : WebMock y est désactivé |
| Prérequis | une base | une base, et un navigateur pour les scénarios étiquetés `@javascript` | pile démarrée et Domibus configuré |
| Workflow GitHub | `tests.yml` | `tests.yml` | `e2e.yml` |

> [!IMPORTANT]
> **Hors du bout en bout, un appel qui sort fait échouer le scénario en nommant l'adresse** ; il n'est pas rattrapé en silence. Une page qu'un scénario ouvre et qui interroge un serveur de la Commission — la liste de codes du [chapitre 3.5.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932952), par exemple — doit donc être doublée dans la définition d'étape, comme le fait celle de la démarche de démonstration. Ainsi la suite ne dépend ni du réseau ni de la disponibilité d'un hôte extérieur, et un appel ajouté par erreur se voit au premier passage.

> [!IMPORTANT]
> Les scénarios de bout en bout ont l'étiquette `@bout_en_bout`, que le profil Cucumber par défaut écarte. Gardez-la : le workflow `tests.yml` tourne sur un runner nu, sans passerelle. Les y inclure ferait échouer toutes les CI.

**L'étiquette `@javascript` ne change pas de profil** : les scénarios qui l'ont restent dans le profil par défaut, et un navigateur sans tête tourne sur un runner nu. Elle indique seulement avec quoi le scénario est exécuté : Cuprite au lieu de `rack_test`, donc un navigateur qui exécute vraiment les contrôleurs Stimulus de la console ([espace_administration.md](espace_administration.md)) au lieu d'un client qui les ignore. `features/pages_des_annuaires.feature`, `features/zone_de_demande_de_la_demarche.feature`, `features/combinaison_de_la_demarche.feature`, `features/demarche_d_exemple.feature`, `features/suivi_du_test_de_connectivite.feature` et `features/accessibilite.feature` (le [contrôle automatique d'accessibilité](espace_administration.md#le-contrôle-automatique-daccessibilité)) l'utilisent. Le [README](../README.md#tests) explique comment installer le navigateur qu'elle demande ; en intégration continue il vient de l'image du runner, et [`tests.yml`](../.github/workflows/tests.yml) échoue en le nommant si l'image n'en fournit plus.

> [!NOTE]
> Un scénario `@javascript` privé de son étiquette **échoue** : `rack_test` n'exécute aucun script, donc un scénario qui passerait sans navigateur ne testerait rien du JavaScript.

## En intégration continue

Le workflow [`.github/workflows/e2e.yml`](../.github/workflows/e2e.yml) lance ces scénarios en montant la pile de zéro, à chaque poussée sur `main` et sur chaque *pull request*. Il automatise ce que l'installation locale demande de faire :

| Étape | Script |
| --- | --- |
| Écrire des `.env*` jetables (clé de déchiffrement générée à la volée) | `scripts/ci/prepare_environment.sh` |
| Attendre le déploiement de la webapp | `scripts/ci/wait_for_domibus.sh` |
| Générer les certificats, charger le keystore, le truststore et le PMode, créer le Plugin User, vérifier par un message AS4 de test | `scripts/configure_domibus.sh`, qui appelle `scripts/generate_certificates.sh` |
| Le relancer sans variable, et vérifier qu'il garde le PMode et le keystore qu'il vient de charger et n'écrit qu'un bloc de notification | `scripts/configure_domibus.sh` |
| Vérifier, après le scénario, que la passerelle a transmis chaque notification à l'application : aucune ligne d'échec dans `logs/domibus.log`, aucune ligne de `WS_PLUGIN_TB_BACKEND_MSG_LOG` dont une tentative a échoué, au moins une `SENT` — voir [domibus_context.md](domibus_context.md#comment-oots-france-utilise-domibus) | `e2e.yml` |
| Démarrer les serveurs d'exemple du kit serveur Node, puis, après le scénario, lancer `oots-france check` dans l'un d'eux | `e2e.yml` |
| Documenter un échec (journaux des messages et des erreurs) | `scripts/ci/diagnose_domibus.sh` |

> [!WARNING]
> `scripts/ci/prepare_environment.sh` écrit des `.env*` jetables et refuse de s'exécuter si ces fichiers existent déjà : ils ne sont pas versionnés, et sa sortie remplacerait une configuration locale irrécupérable. Sur un runner ils sont absents, et le script écrit sans rien demander ; `FORCE=1` force l'écriture.

### Les certificats

Les certificats livrés avec l'image sont publics et partagés par toutes les installations : `scripts/configure_domibus.sh` en génère d'autres et les téléverse. Tout passe par l'API REST, rien n'est à déposer sur le disque de la passerelle.

Les **alias** doivent être exactement le nom de la partie. Un alias qui s'en écarte fait échouer la signature ou le chiffrement — la convention est donnée dans [domibus_context.md](domibus_context.md).

> [!IMPORTANT]
> Le truststore contient les certificats du *destinataire*, le keystore les clés de l'*émetteur* : corriger l'un sans l'autre ne fait que déplacer l'erreur de `receiver certificate is not valid` à `sender certificate is not valid`.

`scripts/configure_domibus.sh` passe par l'API REST d'administration plutôt que par la console web, et sert aussi en local : son emploi et ses identifiants sont décrits dans le [README](../README.md#configurer-domibus-en-une-commande). Il se termine par un **message AS4 de test** — l'« avion en papier » de la console — dont il attend l'acquittement : la signature, le chiffrement et les alias sont donc validés avant que l'application intervienne. S'il passe et que le test de bout en bout échoue, la passerelle est hors de cause.

> [!NOTE]
> Domibus applique aux Plugin Users une politique de mot de passe stricte : 16 à 32 caractères, avec majuscule, minuscule, chiffre et caractère spécial. Un mot de passe plus court est refusé avec `[DOM_001]`, et l'application reçoit ensuite des `403` sur toutes ses requêtes.

## Lancer le test

Démarrez la pile par `make up`, sur une installation faite par `make setup` (le [README](../README.md#installer-et-lancer) liste ce qu'elle démarre), puis :

```sh
$ make e2e
```

Une exécution réussie affiche :

```
  Scénario: le justificatif revient du fournisseur jusqu'au portail
  Scénario: le portail reçoit le justificatif dans le format qu'il a nommé
  Scénario: un format que le Data Service Directory ne publie pas pour le type est refusé
  Scénario: le statut étudiant demandé en JSON revient au portail en JSON
  Scénario: deux demandes d'un même usager forment une seule conversation
  Scénario: le fournisseur annonce le justificatif pour une date ultérieure
  … puis les neuf scénarios de réception et ceux des autres fichiers

95 scenarios (95 passed)
830 steps (830 passed)
```

> [!NOTE]
> Les quelques secondes que dure un scénario de requête viennent du cron du répartiteur de notifications, que `scripts/configure_domibus.sh` règle à cinq secondes. Il est d'une minute par défaut, et cette attente ferait alors l'essentiel de la durée de l'échange.

> [!IMPORTANT]
> Les scénarios s'exécutent **dans le conteneur `web`** (c'est ce que fait `make e2e`). Le faux requêteur s'inscrit dans la base du serveur à `http://web:4000` (`ServerRequesterRegistration`) : un nom de service plutôt que `localhost`, car le justificatif est retransmis par le worker, qui tourne dans un autre conteneur que le scénario. Avec `localhost`, il ne joindrait pas le serveur. Il s'y inscrit sous `00`, `R1` et `T1`, chacune avec une dispense de prévisualisation dont la base légale indique qu'il s'agit d'un essai du système : les scénarios sans prévisualisation mettent `preview` à faux.
>
> Le port d'écoute, lui, est déduit de cette même URL : changer l'URL suffit à déplacer le faux requêteur, sans toucher au test.

## Ce que les scénarios jouent

Cette section décrit dix fichiers.

[`identification_france_connect.feature`](../features/identification_france_connect.feature) teste le **faux FranceConnect+** décrit plus bas, endpoint par endpoint et refus par refus, sans faire intervenir la démarche.

[`demarche_de_demonstration.feature`](../features/demarche_de_demonstration.feature) fait l'inverse : il traverse le faux **par la démarche**, du bouton de l'accueil à la page des justificatifs identifiée, et teste ce que l'application en fait :

- l'identité affichée et non saisie ;
- le niveau de garantie tel qu'il a été atteint ;
- le pseudonyme que la page n'affiche pas ;
- la rotation des clés de signature ;
- la déconnexion, qui ferme la session du portail avec celle du membre de l'équipe OOTS-France, et celles de la carte de l'identité et du fil d'Ariane, qui ne ferment que la session du portail et laissent la console ouverte.

Il entre dans la console [sans ProConnect](#lespace-dadministration-sans-proconnect), en *administrateur de démonstration*. Ce que le faux ne peut pas tester (un identifiant mal formé, une signature hors de son JWKS, un niveau inférieur à celui demandé) est testé par `make test`.

[`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature) prend la suite sous `00`. L'usager identifié lit sur la carte « *(TEST) Test Requirement 2* » qui fournira son justificatif et de quel type, puis confirme la demande de cette carte. La carte appelle alors le contrat (`POST /api/v1/evidence_requests`) dans le processus, sans passer par HTTP, avec un jeton du bénéficiaire qu'elle signe et que la France ouvre en lisant les clés qu'elle publie ; la zone de la carte annonce que la demande est en cours.

Chaque scénario choisit d'abord sa version, puis sa démarche, sur les deux écrans du choix, et le fichier teste les deux versions. « *l'usager qui a choisi la version <version> demande son justificatif, et la requête part dans cette version* » est joué en « OOTS 2.0 » puis en « OOTS 1.2 » : chaque ligne lit au journal la requête partie avec l'identité que FranceConnect+ a donnée et `ExplicitRequestGiven`, et sur la fiche de l'échange sa version, `oots-edm:v2.0` ou `oots-edm:v1.2`, et la démarche `00`. L'acceptation se répond à elle-même sur `AP_FR_01`, qui annonce les deux versions.

Comme la démarche demande la prévisualisation, les deux lignes continuent : l'usager suit le lien que la zone lui présente vers l'espace de la France, s'y identifie de nouveau sous `dk-substantial`, choisit « *Utiliser ce document dans ma démarche* » et valide. L'espace le ramène tout de suite sur la page des justificatifs avec `exchange` et `conversation`, et la zone affiche « *Document récupéré avec succès* ». En 2.0, le lien suivi est l'adresse émise telle quelle, sans adresse de retour ; en 1.2, il contient `returnurl` et `returnmethod`.

Les autres scénarios du fichier :

- « *l'usager refuse le document sur l'espace de prévisualisation, et la démarche le dit* » choisit en 2.0 « *Ne pas l'utiliser* », que la zone affiche au retour.
- « *l'usager qui a choisi la version <version> lit qu'aucun document ne lui correspond, et la démarche le dit* », joué en « OOTS 2.0 » puis en « OOTS 1.2 », choisit sur la carte « *(TEST) Test Requirement* » le type « *FR - Test without evidence match (TC18)* ». L'usager, identifié de nouveau sur l'espace, y lit qu'aucun document ne lui correspond et revient par le bouton (l'espace ne le renvoie pas de lui-même). La zone affiche la même alerte qu'après un refus, car la liste vide ne permet pas de distinguer les deux cas ; le journal contient la seconde requête et une réponse sans justificatif. Le refus et le TC18 lisent tous deux « Aucun justificatif après prévisualisation » sur la fiche de l'échange, qui est celle du requêteur. Le côté fournisseur journalise une ligne « Prévisualisation terminée » dont le détail est `refused` pour le refus et `unmatched` pour le TC18. En 2.0, elle est sous le même échange. En 1.2, l'entête ne nomme aucun échange : elle est sous celui que le côté fournisseur a généré, que l'on retrouve par l'identifiant de la requête.
- « *une carte ajoutée sous une démarche qui ne la déclare pas ramène le justificatif* » utilise une autre démarche : sous `T3`, il ajoute la carte « *(TEST) Test Requirement* », que l'Evidence Broker ne lie pas à `T3`, la demande à la France, passe par l'espace de prévisualisation et lit dans sa zone « *Document récupéré avec succès* », puisque la France sert sur le type demandé, quelle que soit la démarche. Seul ce scénario teste cette chaîne en entier, jusqu'au corps RegRep relu au journal du serveur et jusqu'au retour de l'usager.
- « *l'usager demande l'un après l'autre les deux documents de la combinaison que la France publie, chacun prévisualisé* » choisit sous `00`, sur la carte « *(TEST) Test Requirement* », « *FR - Compound test evidence* ». L'usager demande le premier document ; la page ne présente qu'un lien vers l'espace, et le journal ne contient qu'un échange de la démarche. Il passe par l'espace sous `dk-substantial`, revient, lit que le premier est récupéré, demande le second et refait les mêmes étapes. La zone affiche alors « *Les documents demandés ont tous été récupérés* », et le journal contient deux échanges sous une même conversation, pour `…/FR/869a6748-…` et `…/FR/9bc466ca-…`.
- « *l'usager demande un type que la France déclare sans le servir, et la démarche dit le refus* » choisit sous `00`, sur la carte « *(TEST) Test Requirement* », le type « *FR - Test Evidence Type not held* », que la France déclare sans le servir. Il le demande et lit dans la zone de la carte « *The document cannot be provided* » et `EDM:ERR:0004`. La France refuse avant toute prévisualisation, la zone ne présente aucun lien vers l'espace, et le journal de l'échange ne contient que la réception de cette erreur.
- « *l'usager demande son statut étudiant et reçoit l'attestation d'API Particulier* » choisit l'anglais dans l'en-tête, la version 2.0 et la démarche `T1`, et s'identifie sous `etudiant-inscrit`. Sur la carte « *Proof of enrolment in academic tertiary education* », il lit le seul type que l'acceptation y publie pour la France, « FR - Student status (MESRI) », que son Data Service Directory publie en `application/json` et en `application/pdf`, et le demande. La requête partie ne demande que le PDF et contient `PlaceOfBirth` `75102` ; l'usager accepte sur l'espace l'attestation que la France a lue au bac à sable d'API Particulier, et la zone affiche « *Document retrieved successfully* ». Ce scénario a donc besoin à la fois du faux FranceConnect+, de la passerelle, des annuaires réels et du bac à sable d'API Particulier.

[`demarche_d_exemple_par_la_passerelle.feature`](../features/demarche_d_exemple_par_la_passerelle.feature) joue la [démarche d'exemple](espace_administration.md#la-démarche-dexemple) dans Chromium : le visiteur l'ouvre depuis `/demonstration`, s'identifie sous `dk-substantial`, remplit le formulaire et demande son diplôme sur la carte de demande. Il lit au journal que la requête est partie sous le SIRET de la démarche d'exemple, `00000000000008`, pour la démarche `AM1`, passe par l'espace de prévisualisation, revient au formulaire, dont la carte affiche « *Document récupéré avec succès* », dépose son dossier et ouvre le diplôme depuis le dossier déposé. [`demarche_belge_simulee_par_la_passerelle.feature`](../features/demarche_belge_simulee_par_la_passerelle.feature) joue de même le portail belge simulé, sous une identité française saisie à la main (« Camille MARTIN », pays `FR`) : la requête part sous `00000000000010` vers la France, laissée sur la carte, qui répond par son document de test.

[`demonstration_publique.feature`](../features/demonstration_publique.feature) relance la démarche par sa [version publique](espace_administration.md#la-version-publique), sous `/demonstration`, en *visiteur* sans aucune session de la console. « *le visiteur demande son justificatif en version <version> et le reçoit* » est joué en « OOTS 2.0 » puis en « OOTS 1.2 ». Il trouve le lien « Démo » dans le menu de la page d'accueil, lit le bandeau de démonstration sur l'écran du choix de la version, s'identifie sous `dk-substantial` et demande la carte « *(TEST) Test Requirement 2* ». Il lit au journal que la requête est partie sous le SIRET de la version publique, `00000000000004`, et qu'elle nomme le requêteur « Démonstration publique d'OOTS-France », puis passe par l'espace de prévisualisation et revient sur la page des justificatifs de la version publique, qui affiche « *Document récupéré avec succès* ». « *le visiteur saisit une identité à la main et la retrouve sur la page des justificatifs* » saisit son identité dans le faux. Ses étapes de parcours sont celles de la console, partagées par les deux acteurs.

[`requete_de_justificatif.feature`](../features/requete_de_justificatif.feature) met la France en **requêteur**. Il couvre deux des trois réponses que le code de production sait produire, le justificatif et la réponse différée, ainsi que la conversation qui peut en regrouper plusieurs, et le format que le portail nomme. Le requêteur reçoit la troisième, l'erreur, dans [`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature) :

| Scénario | Démarche | Ce qui revient |
| --- | --- | --- |
| Nominal | `00` | le justificatif de démonstration généré par le fournisseur, retransmis au requêteur, et une redirection vers `/oots/callback` |
| Une conversation, deux échanges | `R1` deux fois | deux échanges distincts sous le `ConversationId` que la démarche a fourni ; `R1`, différée, ne fait partir aucun justificatif qu'un scénario suivant recevrait |
| Réponse différée | `R1` | une réponse de statut `Unavailable` : l'échange passe en `deferred` et l'appelant lit la date dans `responseAvailableAt`, sans qu'aucun justificatif circule |
| Format nommé | `00`, `format=application/pdf` | le justificatif de démonstration, envoyé sous `application/pdf` |
| Format non publié | `00`, `format=application/json` | un `422` : le Data Service Directory ne publie pas de JSON pour ce type, et rien ne part |
| Statut étudiant en JSON | `T1`, « FR - Student status (MESRI) », `format=application/json`, pour Martin Jacques, né le `2004-01-01` à `75102`, de sexe masculin | le statut étudiant lu au bac à sable d'API Particulier, envoyé sous `application/json` |

Le justificatif d'une réponse différée n'arrive pas sur le même échange : le [chapitre 4.5.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932951) veut une nouvelle requête à la date annoncée, que le scénario nominal teste.

[`reception_de_requete.feature`](../features/reception_de_requete.feature) la met en **fournisseur** et couvre ce qu'elle refuse, et la version dans laquelle elle répond :

| Scénario | Ce qui est forgé | Ce que la France répond |
| --- | --- | --- |
| Slot obligatoire manquant | une requête sans `PossibilityForPreview` | `EDM:ERR:0003`, `detail="R-EDM-REQ-S009"` |
| Deux sujets déclarés | une personne morale ajoutée à la personne physique | `EDM:ERR:0003`, `detail="R-EDM-REQ-S016"` |
| Identifiant rejoué | la même requête soumise deux fois | la première servie, la seconde refusée par `EDM:ERR:0003` |
| Requête de la ligne 1.2 | un entête à deux propriétés et un corps en `oots-edm:v1.2` | le justificatif, dans une réponse `oots-edm:v1.2` |
| Entête et corps en désaccord | un entête disant `oots-edm:v2.0` et un corps `oots-edm:v1.2` | `EDM:ERR:0003`, `detail="R-EDM-REQ-C001"`, dans la version de l'entête |
| Type non détenu | sous `T1`, un type d'un autre État membre | `EDM:ERR:0004` (`ObjectNotFoundException`) : la France décide sur le type, non sur la démarche |
| Statut étudiant | « FR - Student status (MESRI) » en `application/json`, pour Martin Jacques, né le `2004-01-01` à `75102`, de sexe masculin | le statut étudiant lu au bac à sable d'API Particulier, en `MainEvidence` `application/json` |
| Statut étudiant en PDF | le même type, pour la même personne, en `application/pdf` seul | l'attestation qu'API Particulier génère, en `MainEvidence` `application/pdf` |
| Statut étudiant d'un inconnu | le même type, pour une personne que le bac à sable ne connaît pas | une réponse de succès à liste vide, sans prévisualisation ; l'échange est « Aucun justificatif » |
| Aucun document, sans prévisualisation | « FR - Test without evidence match (TC18) », `PossibilityForPreview` à faux | une réponse de succès à liste vide ; l'échange est « Aucun justificatif », et son journal n'a aucune ligne « Prévisualisation terminée » |

[`previsualisation.feature`](../features/previsualisation.feature) garde la France en fournisseur et teste son espace de prévisualisation ([chapitre 4.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935)). Le faux correspondant forge les deux requêtes au nom de l'identité de test `dk-substantial` du faux FranceConnect+. L'usager suit l'adresse émise avec le navigateur sans JavaScript de `features/support/demo_browser.rb`, s'identifie de nouveau sur l'espace sous cette identité, puis choisit.

- « *l'usager qui s'identifie sous une autre identité ne voit rien, et la seconde requête reçoit "EDM:ERR:0001"* » s'identifie sous `dk-high` : la page dit que le document ne peut pas être fourni, et l'`error_sent` de la seconde requête contient `EDM:ERR:0001` sans adresse.
- « *aucun document ne correspond à l'usager, qui le lit sur l'espace, et la seconde requête en <version> reçoit une liste vide* », joué en `oots-edm:v2.0` puis en `oots-edm:v1.2`, forge les deux requêtes pour « FR - Test without evidence match (TC18) ». L'usager reconnu lit qu'aucun document ne lui correspond, sans rien à choisir ; le `response_sent` de la seconde requête ne contient aucune empreinte, puis l'usager rouvre la page, qui propose de revenir à l'adresse de retour, et le journal n'a toujours qu'une ligne « Prévisualisation terminée ».
- « *pour le type "FR - Test with preview, without reauthentication", l'usager voit le document sans s'identifier de nouveau, et la seconde requête en <version> le reçoit* », joué en `oots-edm:v2.0` puis en `oots-edm:v1.2`, forge les deux requêtes pour ce type : l'usager ouvre l'espace sans passer par le faux FranceConnect+ et accepte, et le journal de l'échange n'a aucune ligne « Identité contrôlée » ([eidas_context.md](eidas_context.md#ce-que-ce-dépôt-en-fait-aujourdhui)).

Le statut de l'échange est lu dans la base du serveur et affiché par le libellé de la console : « Refusé par l'usager » pour le refus, « Aucun justificatif » pour TC18, sur l'échange de la seconde requête. La ligne « Prévisualisation terminée », une seule, de détail `refused` ou `unmatched`, est sous l'échange de la première. L'adresse est lue dans l'`error_sent` du journal, et le document servi est comparé, par son empreinte, à celui que la page a proposé.

| Scénario | Ce qui est forgé | Ce que la France répond |
| --- | --- | --- |
| L'usager accepte, en 2.0 puis en 1.2 | une requête `PossibilityForPreview` à vrai, puis la seconde ; en 2.0 sous le même `ExchangeId`, avec `PreviewLocation` et `ReturnLocation` ; en 1.2 sans `ReturnLocation`, l'adresse de retour venant par `returnurl` à l'ouverture de l'espace | `EDM:ERR:0002` et son adresse, avec `PreviewMethod` à `GET` en 1.2, puis le document vu ; l'espace ramène l'usager à l'adresse de retour, en 2.0 après la seconde requête, en 1.2 dès le choix |
| L'usager refuse | la même paire | `EDM:ERR:0002`, puis une réponse de succès à liste vide |
| Espace rouvert | la première requête seule | la page dit le choix enregistré et ne propose plus rien |
| Sans ré-authentification, en 2.0 puis en 1.2 | la paire pour « FR - Test with preview, without reauthentication », l'adresse de retour venant comme pour l'usager qui accepte | `EDM:ERR:0002`, avec `PreviewMethod` à `GET` en 1.2, la page propose le document sans que l'usager s'identifie, puis le document vu ; aucune ligne « Identité contrôlée » ; le retour, en 2.0 après la seconde requête, en 1.2 dès le choix |
| Statut étudiant | la paire pour « FR - Student status (MESRI) » au nom de Martin Jacques, l'usager s'identifiant sous `etudiant-inscrit` | `EDM:ERR:0002`, la page affiche le statut lui-même et aucun lien vers un document, puis le statut en `application/json` |
| Statut étudiant en PDF | la même paire en `application/pdf` seul | `EDM:ERR:0002`, la page n'affiche que le lien vers l'attestation, sans le statut, que l'usager ouvre, puis cette attestation en `application/pdf`, de la même empreinte |
| Statut étudiant sans le sexe ni le lieu | la même paire, sans `Gender` ni `PlaceOfBirth` dans la requête et sans `PossibilityForPreview` à vrai | `EDM:ERR:0002` quand même : la France lit le statut une fois l'usager identifié, avec le `gender` et le `birthplace` que rend le faux FranceConnect+, puis le sert |

[`previsualisation_demandee.feature`](../features/previsualisation_demandee.feature) teste le même chapitre du côté qui demande, sur la boucle où la France se répond à elle-même. Le faux requêteur demande sous `00`, en nommant l'exigence « *(TEST) Test Requirement 2* », sans écarter la prévisualisation. Il lit `preview_required` et la description, puis confirme par `POST /api/v1/evidence_requests/:exchange/preview` sous un jeton neuf, avec `/oots/callback` pour `returnUrl`. L'usager, dans le navigateur de `features/support/demo_browser.rb`, ouvre l'espace de la France par le lien reçu et s'y identifie de nouveau sous `dk-substantial`, l'identité au nom de laquelle le faux requêteur a demandé. Il choisit, et l'espace le ramène par le relais `/retour/` de la France, qui le redirige vers `/oots/callback?exchange=…&conversation=…`, où le faux requêteur relève les deux identifiants.

| Scénario | Ce que l'usager choisit | Ce que le portail reçoit |
| --- | --- | --- |
| L'usager accepte le document, et le portail le reçoit | « Utiliser ce document dans ma démarche » | le justificatif sur `/oots/document`, l'état `delivered` ; le journal contient deux `request_sent` et le `return_to_procedure` |
| L'usager refuse le document, et le portail ne reçoit rien | « Ne pas l'utiliser » | aucun justificatif, l'état `declined` |

[`test_de_connectivite.feature`](../features/test_de_connectivite.feature) teste la page des points d'accès de l'espace d'administration : « *le point d'accès de la France acquitte le test de connectivité* » y teste `AP_FR_01`, que la passerelle de la pile déclare seule, et rouvre la page jusqu'à lire « connecté ». Comme la passerelle ne notifie rien d'un message de test, le verdict n'arrive que quand un job le lit : `FollowConnectivityTestJob` quelques secondes après le départ, ou `ReadConnectivityVerdictsJob` à la minute. Le scénario entre dans la console sans ProConnect, comme la démarche.

L'émission en 1.2 (sans `ReturnLocation`, l'adresse de retour ajoutée au lien) est testée par la démarche, de la première requête au retour de l'usager, dans [`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature) ; [`previsualisation.feature`](../features/previsualisation.feature) joue en 1.2 la réception, dans ses trois plans qui ont une ligne par version ; `make schematron` vérifie la seconde requête dans les deux lignes.

Le scénario nominal de [`requete_de_justificatif.feature`](../features/requete_de_justificatif.feature) reste en 2.0 : la France déclare les deux versions dans le DSD d'acceptation, et la version suit ce qu'annonce le service retenu : il annonce les deux, et ce dépôt préfère la 2.0 (voir [versions_tdd.md](versions_tdd.md)). L'émission en 1.2 est testée de bout en bout par la démarche, de la première requête au retour de l'usager, dans [`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature) ; `make schematron` la vérifie aussi sur les règles de l'étiquette 1.2.5.

[`kit_node.feature`](../features/kit_node.feature) lance les deux serveurs d'exemple du [kit serveur Node](glossaire.md), `kits/node/examples/with-the-kit` et `kits/node/examples/without-the-kit`, comme portails de démarche inscrits : sous les SIRET `00000000000005` et `00000000000006`, à `http://web:4100` et `http://web:4200`, pour `00` et `R1`, avec la dispense de prévisualisation du faux requêteur. Chaque scénario connecte un usager au serveur par sa route `/login`, qui remplace le retour de FranceConnect+, puis se comporte comme le navigateur : il demande le jeton à la route `/oots/token` du serveur et le présente à `POST /api/v1/evidence_requests`.

- « *le portail bâti avec le kit reçoit le justificatif du dossier de l'usager* », et son jumeau sans le kit, sous `00` : la demande est acceptée, le même jeton est refusé en `401 invalid_token`, et le journal contient l'usager traduit des claims de FranceConnect+. Le serveur range le justificatif sous la référence que l'envoi signé lui donne et lit l'état de l'échange sous son propre jeton d'appel. Quand l'usager soumet son dossier, le serveur ne récupère pas le justificatif que la France garde encore : le dossier ne le contient qu'une fois.
- « *le portail bâti avec le kit ne génère un jeton d'appel que pour un échange du dossier de la session* », et son jumeau, sous `R1`, que la France diffère sans rien envoyer : le jeton d'appel généré pour l'échange contient le claim `exchange` et lit son état, et le serveur refuse en `403` la session d'un autre dossier, en `401` une requête sans session.
- « *le portail bâti avec le kit récupère le justificatif que la France garde pour lui sans adresse de réception* », son jumeau sans le kit, et « *… avec une adresse de réception qui refuse le justificatif* », sous `00` : l'inscription ne déclare pas d'adresse de réception, ou en déclare une que le serveur ne sert pas. L'état contient `heldUntil`, et le jeton que le serveur génère pour l'échange obtient le justificatif, comme la carte de demande le permet à l'usager. La soumission du dossier à la route `/case` du serveur lui fait ensuite relire l'état et récupérer le justificatif ; l'état contient encore `heldUntil` après, car la récupération n'efface rien avant l'expiration.
- « *le portail lancé avec l'identifiant et la clé de test, que personne n'a inscrit, récupère le justificatif que l'usager a accepté* », sous `00` : l'exemple avec le kit, lancé une seconde fois à `http://web:4300` avec [`kits/node/examples/test-requester.env`](../kits/node/examples/test-requester.env), demande sans que personne l'inscrive, au nom de l'identité de test `dk-substantial` et en acceptant la prévisualisation. Il confirme la prévisualisation sous un nouveau jeton du bénéficiaire, l'usager accepte le document sur l'espace de prévisualisation. Quand il envoie son dossier, le serveur récupère le justificatif, que la France conserve faute d'adresse de réception.

Après `make e2e`, `e2e.yml` lance encore `oots-france check` dans le conteneur `kit-node-with-the-kit` : la commande doit réussir pour son SIRET, et échouer, sur la ligne de l'inscription, pour un SIRET non inscrit.

> [!IMPORTANT]
> Ces scénarios ont besoin des trois serveurs d'exemple, que `make up` ne démarre pas, car ils sont sous le profil `kit-node` de `docker-compose.yml`. Démarrez-les avant `make e2e`, après `web`, dont ils partagent l'espace réseau : `docker compose up -d kit-node-with-the-kit kit-node-without-the-kit kit-node-test-requester`. Le troisième prend la clé du fournisseur de service de test. Chacun génère sa clé de signature à son premier démarrage, et recréer le conteneur en génère une autre. La France relit les clés dès qu'un jeton nomme le `kid` de la nouvelle, mais au plus une fois par minute et par adresse : si une relecture forcée a déjà eu lieu dans la minute (une recréation juste après un passage de la suite), le jeton est refusé en `401 invalid_token`.

L'échange boucle sur la seule passerelle `AP_FR_01` du PMode d'exemple : l'application se répond donc à elle-même, sans dépendre d'un autre État membre (voir [domibus_context.md](domibus_context.md)). Le test simule les quatre rôles que l'application n'assure pas :

1. **Faux requêteur** — `features/support/fake_requester.rb`, monté par une étape du `Contexte`, arrêté après le scénario ; il expose `/auth/public_keys` (le JWKS qui valide la signature du jeton bénéficiaire), reçoit le justificatif sur `/oots/document` et sert d'URL de retour sur `/oots/callback`.
2. **Jeton bénéficiaire** — un JWT signé en `ES256` par le faux requêteur, sous son SIRET en `iss`, l'adresse d'OOTS-France en `aud`, un `exp` à quatre minutes et un `jti` neuf, puis chiffré en `RSA-OAEP-256` / `A256GCM` pour la clé publique d'OOTS-France, et envoyé dans l'en-tête `Authorization: Bearer`. C'est la forme qu'attend `BeneficiaryToken` ; un jeton neuf part avec chaque appel, le contrat refusant le second usage d'un même `jti`.
3. **Faux correspondant** — `features/support/fake_correspondent.rb`, qui n'intervient que dans les scénarios de réception. La boucle sur une passerelle unique a un effet de bord : la France ne reçoit jamais que des requêtes qu'elle a construites, conformes par construction et sous un identifiant neuf, si bien qu'aucun refus ne serait testé là où le transport est réel. Le faux correspondant forge donc une requête avec les constructeurs du dépôt, dans la version qu'on lui demande, altère le corps RegRep rendu, comme le fait `envelope_with_body` dans la suite unitaire, et la soumet au plugin WS. Sur la ligne 1.2 son entête ne nomme aucun échange, la France en génère un pour elle-même, et le journal se lit alors par l'identifiant de la requête. Le **journal** montre ce que la France en fait ; aucune route ne l'expose, volontairement.
4. **Faux FranceConnect+** — `features/support/fake_france_connect/`, décrit à la section suivante. C'est un **service de la pile**, que `make up` lance à côté de l'application et qui tourne tant qu'elle tourne, alors que le run monte les trois autres. Les scénarios pilotent ce service (rotation des clés, péremption d'un `code`) par les commandes qu'il expose hors de son *issuer*, et n'en démarrent pas un second ; ils ne démarrent le leur que si rien ne répond déjà à l'adresse annoncée.

> [!IMPORTANT]
> Chiffrez le jeton pour la clé **lue sur `/auth/public_keys`**, jamais pour une clé dérivée à côté : ce raccourci a laissé passer pendant des mois une route qui échouait, parce que la suite ne l'appelait pas.

Le reste du trajet est du code de production : `EvidenceRequest::Fetch` résout le type de justificatif, le fournisseur et le point d'accès, soumet la requête à Domibus et ouvre un `Exchange`. La passerelle notifie ensuite l'application de la requête revenue dans sa propre file ; `EvidenceProvision::Answer` y répond avec le justificatif qu'`EvidenceDocumentBuilder` génère pour cette réponse, et la notification de cette réponse clôt l'échange. Le scénario compare enfin l'empreinte SHA-256 du PDF reçu à celle que le journal a consignée : la France ne garde pas les octets qu'elle a servis, donc il n'y a aucun fichier d'origine à comparer.

La réponse différée de `R1` suit exactement le même trajet ; seule la réponse construite change. Un refus du fournisseur n'est pas testé ici : le faux requêteur demande un type que la France sert, et l'encadré « *La France sert sur le type demandé* » dit où ce refus est testé.

## Le point d'autorisation que les scénarios navigateur joignent

Le faux ci-dessous est un processus lancé à côté de la suite, et le profil par défaut ne le lance pas. Or la page des justificatifs de la démarche n'a d'identité que par le retour de FranceConnect+, et les scénarios de `features/zone_de_demande_de_la_demarche.feature` et de `features/combinaison_de_la_demarche.feature` en ont besoin sans lui.

Ils ne doublent qu'**un seul aller** : de toute la cinématique, une seule requête part du navigateur, la redirection vers le point d'autorisation. Le document de découverte, le JWKS, `/token` et `/userinfo` sont demandés par l'application, dans le processus du scénario, donc doublés par WebMock comme les specs de requête les doublent. Cet aller ne peut pas être détourné : `FranceConnectClient` reconstruit chaque adresse sur l'origine de l'*issuer* du FranceConnect+ qu'on lui a donné et refuse toute autre adresse, donc le point d'autorisation est forcément sur cet émetteur.

L'émetteur devient donc, le temps d'un scénario, une adresse du **serveur de Capybara lui-même**, et `features/support/browser_france_connect.rb` enrobe l'application pour servir le seul chemin que le navigateur touche : il lit `state` et `nonce` sur l'adresse reçue, retient le `nonce`, et redirige sur le chemin de `redirect_uri`. Tout le reste de cette origine est traité par l'application, et le montage est donc invisible des autres scénarios.

Cette forme a été retenue parce que le `state` et le `nonce` sont lus sur l'adresse où le navigateur a été envoyé, et **jamais écrits en session à la main**. Sinon, le scénario ne prouverait rien de ce qui lie le retour au départ. Le double de `/token` est donc construit à l'appel, pour y inclure le `nonce` que l'enrobage vient de retenir.

ProConnect, que la page de connexion de l'espace d'administration fait joindre au navigateur, lui fait faire **deux allers** : la redirection vers le point d'autorisation, et celle vers la fin de session à la déconnexion. `features/support/browser_pro_connect.rb` les sert de la même façon, sur le serveur de Capybara, et renvoie aussitôt sur le chemin de l'adresse de retour — avec le code et le `state` à la connexion, ou l'`error` d'un refus quand le scénario le demande, et le `state` seul à la déconnexion. Le reste est doublé : la découverte, le JWKS et `/userinfo` par `spec/support/pro_connect_stubs.rb`, `/token` par `features/support/browser_pro_connect_stubs.rb`, qui le signe pour le `nonce` du départ, et aucun scénario de `features/connexion_espace_administration.feature` ne sort vers le réseau.

## L'espace d'administration, sans ProConnect

Les scénarios qui lisent l'espace d'administration y entrent par le bouton « *Se connecter sans ProConnect (Dev)* », que la page de connexion n'affiche qu'en développement et en test, et dont la route n'existe pas ailleurs ([espace_administration.md](espace_administration.md#y-accéder-en-local)) : un poste sans la clé des credentials de développement, comme l'intégration continue, n'a pas d'identifiants ProConnect, et `make e2e` comme le profil par défaut s'en passent. Ce bouton connecte l'*administrateur de démonstration*, que le journal, les jobs et les points d'accès n'admettent que nommé administrateur : sous `make e2e`, le seed que lancent `make setup` et `e2e.yml` l'a nommé ; sous le profil par défaut, dont la base n'est jamais semée, l'étape « *un administrateur connecté à l'espace d'administration* » le nomme elle-même, et « *un utilisateur ProConnect connecté à l'espace d'administration* » entre sans l'être, pour les pages ouvertes à tout utilisateur ProConnect. Aucune suite ne teste donc la vraie cinématique contre ProConnect lui-même : `make test` la teste contre ses doubles, et `features/connexion_espace_administration.feature` dans un navigateur, le point d'autorisation et la fin de session servis par la suite comme décrit ci-dessus.

## Le faux FranceConnect+

La démarche de démonstration n'a pas d'autre moyen d'obtenir l'identité d'un usager européen : l'accès au bac à sable FranceConnect+ attend un déploiement joignable, que l'intégration continue ne lui donne pas, et le nœud eIDAS n'est jamais visible d'un fournisseur de service — [« l'accès au noeud d'interopérabilité se fait au travers de FranceConnect+ »](https://docs.partenaires.franceconnect.gouv.fr/fs/passerelle-eidas/projet-fonctionnement-noeud-eidas/). Il faut donc simuler **FranceConnect+ lui-même**, plutôt qu'injecter une identité dans le code. [eidas_context.md](eidas_context.md) dit ce que le vrai rend et ce que les TDD en attendent ; cette section-ci ne décrit que le faux.

Ce que le faux rend, refuse, vérifie et enchaîne vient du [code source de FranceConnect+](https://github.com/france-connect/sources) lu au commit [`93cd5d7`](https://github.com/france-connect/sources/tree/93cd5d7c16c1d0937586a09f4c4a06dcacdb6645), et de la [documentation fournisseur de service](https://docs.partenaires.franceconnect.gouv.fr/fs/) là où elle suffit. **Aucune ligne de ces sources n'est copiée ni construite** : elles sont sous [AGPL-3.0](https://github.com/france-connect/sources/blob/main/LICENSE.md) et servent de référence de lecture. Les fichiers du dépôt qui les citent nomment le fichier d'origine en commentaire, pour qu'une relecture puisse y retourner.

### Comment il se lance, et ce qu'il coûte

Un **processus fils**, lancé par le `BeforeAll` de `features/support/env.rb` et arrêté par l'`AfterAll` : il tourne à côté des scénarios, aucune étape ne le monte, et ce que le scénario lui commande — la rotation de ses clés de signature, le vieillissement d'un code d'autorisation — passe par une surface HTTP, hors de son processus. C'est ce qui permet à la pile locale de le lancer elle-même sans que le scénario en démarre un second.

Le faux est lancé si `FAKE_FRANCE_CONNECT_ISSUER` est renseignée (le profil par défaut tourne sur un runner nu, sans `.env` : il n'en démarre donc aucun) et si **rien ne répond déjà à cette adresse**. Si quelque chose répond, le scénario pilote celui qui tourne. Le coût est de l'ordre de la seconde : un WEBrick et un bundle à charger, aucune image, aucun réseau sortant.

Le faux garde sa clé de signature dans `tmp/fake_france_connect_signing_key.pem` d'un lancement à l'autre, qu'il soit lancé par la suite ou comme service de la pile : l'application ne relit le jeu de clés d'une adresse qu'une fois par minute au plus pour un `kid` inconnu, et si le faux était relancé avec une clé neuve, l'application refuserait ses jetons pendant cette minute. Une rotation commandée par un scénario reste en mémoire : le fichier garde la clé du lancement. Si vous effacez le fichier, le faux crée une nouvelle clé au lancement suivant, et l'application ne la prend en compte qu'une minute après sa dernière relecture du jeu de clés.

### Les identités de test

Ce sont les identités du faux, pas des personnes : les noms sont des noms d'usage inventés, et « il est interdit d'utiliser de vraies données personnelles » vaut ici comme au bac à sable. Les trois étudiants sont les cas de test du staging d'API Particulier, pris entiers — `birthplace` compris, sans lequel le staging ne retrouve personne de né en France — dans [`mocks/payloads/api_particulier_v3_mesri_statut_etudiant_with_civility/`](https://github.com/datagouv/apistration/tree/develop/mocks/payloads/api_particulier_v3_mesri_statut_etudiant_with_civility) (`civility_etudiant_inscrit`, `civility_etudiant_admis`, `civility_etudiant_formation_continue`), un par situation que le staging distingue ; toute personne au nom de laquelle un scénario demande le statut étudiant est l'un d'eux, et une personne « inconnue » est une personne qu'aucun ne nomme. Leur `birthplace` est le code INSEE que FranceConnect donne à une identité française, et le faux le publie sous tous les pays ; le `birthplace` d'un vrai usager européen est un texte libre ([eidas_context.md](eidas_context.md)), et la France l'interroge alors sans lieu.

La première page du faux affiche **un bouton par État membre**, France comprise, et les six identités ci-dessous derrière chacun d'eux : le pays choisi ne change que l'écran, pas l'identité. Comme avec le vrai, la passerelle ne rend aucun pays à la démarche.

| Clé | Niveau (`acr`) | Claims |
| --- | --- | --- |
| `dk-substantial` | substantiel (`eidas2`) | `given_name` « Freja Marie », `family_name` « Sørensen », `birthdate` `2001-04-17`, `gender` `female`, `birthplace` « Aarhus » |
| `dk-high` | élevé (`eidas3`) | `given_name` « Mikkel Anker », `family_name` « Bruun », `birthdate` `1998-09-03` — ni `gender`, ni `birthplace`, qui sont facultatifs |
| `etudiant-inscrit` | substantiel (`eidas2`) | `given_name` « Jacques », `family_name` « Martin », `birthdate` `2004-01-01`, `gender` `male`, `birthplace` `75102` — inscrit |
| `etudiant-admis` | substantiel (`eidas2`) | `given_name` « Patrick », `family_name` « Melinard », `birthdate` `1990-01-01`, `gender` `male`, `birthplace` `78000` — admis sans être inscrit |
| `etudiant-formation-continue` | substantiel (`eidas2`) | `given_name` « Walid », `family_name` « Souli », `birthdate` `1998-01-01`, `gender` `male`, `birthplace` `78000` — inscrit en formation continue |
| `pl-substantial` | substantiel (`eidas2`) | `given_name` « Alicja », `family_name` « Roszponka », `birthdate` `1991-04-06`, `person_identifier` `PL/FR/91040665144` — ni `gender`, ni `birthplace` |

Un choix de plus, « *Input an identity* », déplie sur la même page un formulaire où le membre de l'équipe OOTS-France saisit lui-même le prénom, le nom et la date de naissance de l'usager, pour une démonstration qui en veut d'autres que les six ci-dessus. L'identité saisie est de niveau élevé (`eidas3`), pour qu'aucun `acr_values` ne la refuse. Elle n'a ni `gender` ni `birthplace`, et son identifiant interne est tiré de ce qui a été saisi : la même saisie, sous le même pays, rend le même `sub`. Un champ vide ou une date qui n'en est pas une est refusé par une page 400 `invalid_identity`.

Le même formulaire propose un quatrième champ, **facultatif** : la partie nationale de l'identifiant eIDAS de l'usager (`91040665144` pour une persona polonaise). Le faux le complète en `<pays choisi>/FR/<partie saisie>` comme le veut le [chapitre 2.1 §2.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932924) : la nationalité, la France comme destination, puis la partie saisie, sans ses blancs aux extrémités. La Grèce s'y écrit `EL` et non `GR`, comme l'exige le même paragraphe. Une partie de moins de 6 ou de plus de 256 caractères, ou qui contient un blanc, est refusée par la même page 400 `invalid_identity` : c'est la forme que `R-EDM-REQ-C040` (FATAL) impose à la requête.

L'identifiant ainsi composé est listé à la confirmation et publié par `/userinfo` sous `person_identifier`, quels que soient les scopes demandés, aucun ne le couvrant ; le `sub` est alors dérivé de lui. Le formulaire arrive prérempli, quel que soit le pays choisi, avec la persona polonaise qu'un correspondant fournit : Alicja Roszponka, née le 1991-04-06, partie nationale `91040665144`. Ces valeurs sont envoyées telles quelles si le membre de l'équipe OOTS-France ne les modifie ni ne les efface, et un identifiant effacé revient à n'en saisir aucun.

Un `preferred_username` égal au `family_name` s'ajoute sous le scope `profile` ou sous le sien, et sous aucun autre. Chacune des six identités fixes publie en plus son identifiant eIDAS sous `person_identifier`, quels que soient les scopes (`DK/FR/…` pour les cinq danoises, `PL/FR/91040665144` pour la persona polonaise), et le `sub` en est dérivé. Aucune n'a **ni pays, ni `birthcountry`, ni `email`** : le faux reproduit cette lacune de FranceConnect+ plutôt que de la combler. Une identité saisie sans identifiant n'a pas non plus d'identifiant eIDAS, et laisse donc `sdg:Identifier` absent de la requête, ce que le [XSD du profil de métadonnées](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/xsd/sdg/SDG-GenericMetadataProfile-v2.0.1.xsd) permet (`minOccurs="0"`). Toutes ont en revanche `FamilyName`, `GivenName` et `DateOfBirth`, obligatoires dans le XSD, et le niveau de garantie, que le XSD laisse facultatif mais que la règle Schematron `R-EDM-REQ-C036` (FATAL) impose.

L'identifiant interne d'une identité saisie sans identifiant ne sert qu'à dériver le `sub`, pseudonyme de 64 caractères hexadécimaux suivis de `v1`, propre à chaque fournisseur de service. Le faux le dérive de son `client_id`, alors que le vrai le dérive de l'`entityId` que son annuaire associe au fournisseur.

### Ce dont il s'écarte sciemment

| Ce que fait le vrai | Ce que fait le faux | Pourquoi |
| --- | --- | --- |
| Chiffre l'ID Token en `ECDH-ES`, `RSA-OAEP` ou `RSA-OAEP-256` | honore `RSA-OAEP` et `RSA-OAEP-256`, refuse `ECDH-ES` par une erreur qui nomme le gem | le gem [`jwe`](https://rubygems.org/gems/jwe) 1.1.1 ne sait pas faire `ECDH-ES` ; `scripts/ci/prepare_environment.sh` rencontre la même limite et génère une clé RSA. Le cas ne se présente donc pas |
| Accepte `client_secret_post` **et** `private_key_jwt` sur `/token` | n'accepte que `client_secret_post`, et le déclare ainsi dans sa découverte | aucun client de ce déploiement ne publie de jeu de clés de **signature** : la démarche n'en publie qu'un de chiffrement. La seconde méthode n'aurait aucun appelant. **`private_key_jwt` n'a donc jamais été testée contre le faux.** La première personne qui branchera la démarche sur le bac à sable avec cette méthode en découvrira les défauts éventuels |
| Refuse une identité d'un niveau inférieur à celui demandé par un **HTTP 500** dont le message ne dit rien de la cause (`CoreLowAcrException`, `error_description` « `authentication aborted due to a technical error on the authorization server` ») | répond une page 400 nommant `invalid_acr` | un 500 du faux est déjà ce que produit son filet à exceptions : les confondre rendrait une panne du faux indiscernable d'un refus attendu, et le scénario ne saurait plus ce qu'il teste |
| Présente une mire de fournisseurs d'identité français | n'est atteint qu'avec `idp_hint=eidas-bridge`, et refuse un appel sans `idp_hint` | seule la cinématique européenne est simulée ; le reste appartient au projet « L'identité de l'usager » |
| Gère une session unique (`allowedSsoAcrs`), exige un TLD dans les `redirect_uri`, vérifie les adresses IP sortantes | réauthentifie à chaque appel et ne reproduit rien de cela | hors du périmètre de la démonstration |
| Ne rend aucun identifiant eIDAS d'un usager européen : aucun claim de FranceConnect+ ne le contient | publie `person_identifier` pour chaque identité fixe et pour une identité saisie avec un identifiant, quels que soient les scopes | une démonstration doit pouvoir demander un justificatif à un État membre qui exige l'identifiant dans la requête, comme la Pologne, ce que le vrai FranceConnect+ ne permet pas aujourd'hui. Le nom du claim est celui que la démarche lit, un choix de ce dépôt ([eidas_context.md](eidas_context.md)) |
| Montre une page par étape du cœur, de la passerelle et du nœud | condense la cinématique en trois pages : le choix du pays, le choix d'une identité de test, la confirmation en anglais | le faux ne reproduit que ce que l'usager voit, sans le protocole entre les trois |

### Déclarer le faux, le vrai, ou les deux

La démarche ne connaît FranceConnect+ **que par son document de découverte** : déclarer l'un ou l'autre est un changement de variables d'environnement, et rien dans le code. Le faux du dépôt se déclare par sa seule adresse, `FAKE_FRANCE_CONNECT_ISSUER`, ses identifiants étant les constantes `FranceConnectInstance::FAKE_CLIENT_ID` et `FAKE_CLIENT_SECRET` ; le vrai par trois, `REAL_FRANCE_CONNECT_ISSUER`, `REAL_FRANCE_CONNECT_CLIENT_ID` et `REAL_FRANCE_CONNECT_CLIENT_SECRET` ; l'adresse est chaque fois l'*issuer* dont la découverte est déduite. **L'accueil de la démarche affiche un bouton d'identification par FranceConnect+ déclaré**, et un déploiement peut donc déclarer les deux : montrer le parcours sur des identités de test et le tester contre le bac à sable ne demande pas de le reconfigurer entre les deux.

Un jeu renseigné à moitié refuse le démarrage en nommant les variables manquantes, et une configuration qui n'en renseigne aucun aussi : une carte qui mène à un refus certain serait trompeuse, et l'absence de carte sans explication laisserait la démonstration sans point d'entrée.

Sur la pile locale comme en intégration continue, seul le faux est déclaré : son adresse et les deux constantes qu'il déclare (`features/support/fake_france_connect/clients.rb`), que `scripts/ci/prepare_environment.sh` et `.env.oots.template` écrivent sans rien à éditer à la main. Le bac à sable exige un domaine déclaré, qu'aucune des deux n'a. L'espace de prévisualisation y ré-authentifie donc toujours par le faux : le choix entre les deux, qui n'existe que là où le vrai est aussi déclaré ([eidas_context.md](eidas_context.md#ce-que-ce-dépôt-en-fait-aujourdhui)), n'y est pas testé ; les specs de requête de l'espace le couvrent. Seul « FR - Test with preview, without reauthentication » y passe l'espace sans identification, ce type n'en demandant aucune.

## Les annuaires centraux sont les vrais

La France est inscrite à l'Evidence Broker et au Data Service Directory de l'acceptation, et ces scénarios les interrogent pour de bon. Rien n'est doublé du côté des annuaires : la découverte DNS du [chapitre 3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) résout `fr.{eb,dsd}.v1.cs.acc.oots.tech.ec.europa.eu` vers l'instance de la Commission, les deux requêtes de l'Evidence Broker rendent l'exigence puis le type de justificatif, et le Data Service Directory nomme le point d'accès `AP_FR_01`, celui que déclare le PMode d'exemple : l'échange boucle donc sur la passerelle locale.

Les deux variables d'adresse, quand elles sont renseignées, court-circuitent cette découverte ; le [README](../README.md) dit pourquoi les laisser vides.

La signature détachée `oots-response-sig` du [chapitre 3.6.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932954) est vérifiée sur chaque réponse, contre `config/certificats/services_communs_acc.pem` : la chaîne `EC-OOTS-CS-ACC` → `CommisSign - 2 test` → `European Commission Root CA - 2 test`. Le contrôle se fait donc contre la racine qui fait foi.

> [!IMPORTANT]
> **Vérifier à la main demande l'en-tête `Accept-Version`.** L'annuaire rend les identifiants sous une forme qui dépend de la version demandée, à la même adresse : en `oots-cs:v2.0`, celle que `CommonServicesQuery` envoie d'abord sur chaque appel ([repli en 1.2](versions_tdd.md#la-version-de-linterface-des-annuaires)), ils contiennent le segment d'environnement (`https://sr.acc.oots.tech.ec.europa.eu/…`) ; en `oots-cs:v1.0`, et **sans en-tête**, ils ne le contiennent pas. Un `curl` nu lit donc la v1 et fait conclure à tort que le dépôt écrit la mauvaise forme.

```sh
curl -sG 'https://query.cs.acc.oots.tech.ec.europa.eu/eb/rest/search' \
  -H 'Accept: application/x-ebrs+xml' -H 'Accept-Version: oots-cs:v2.0' \
  --data-urlencode 'queryId=urn:fdc:oots:eb:ebxml-regrep:queries:requirements-by-procedure-and-jurisdiction' \
  --data-urlencode 'procedure-id=00' --data-urlencode 'country-code=FR'
```

### Ce que cela coûte

`e2e.yml` a une **dépendance sortante** en plus de ses images : chaque exécution dépend de la disponibilité de l'acceptation, de la validité de la chaîne ci-dessus, et de l'absence de modification de l'entrée française entre-temps. Ce coût est accepté, car sans lui la découverte DNS et la conformité des vraies réponses ne seraient testées nulle part. Diagnostiquez un échec d'origine extérieure au lieu de l'ignorer : le tableau « En cas d'échec » ci-dessous aide à le reconnaître.

> [!NOTE]
> L'Evidence Broker rend **deux** exigences pour `00` / FR, conjonctives ([3.2.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932958)) et dans un ordre que rien ne fixe. Relevé le 2026-10-15 : `ffffffff-ffff-ffff-ffff-ffffffffffff` (« (TEST) Test Requirement 2 ») publie une seule liste, `829a5d21-e6cf-4ed0-8c0f-9deedd031d00`, au seul type `https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/869a6748-bfc5-4de6-a0b4-ec0420f6b6a4` (« FR - Test Evidence Type »).
>
> `00000000-0000-0000-0000-000000000000` (« (TEST) Test Requirement ») en publie cinq (`Accept-Version: oots-cs:v2.0`, relevé du 2026-11-12, la dernière publiée le 2026-11-23 par [OOTS-310](https://linear.app/pole-api/issue/OOTS-310)) :
>
> - `86e903e8-afa6-4aef-89eb-a196d03f92e5` au type `…/FR/9bc466ca-d785-4b20-a5e2-0da1c0b9e931` (« FR - Test Evidence Type for abroad ») ;
> - `73ba2347-78d1-480b-8ae2-7b57f107e6f8` au type `…/FR/0a4cf159-133d-4ca7-91a7-749f9a1cc3e3` (« FR - Test Evidence Type not held ») ;
> - `e4c38d83-4cb8-4038-9053-ac44eb9478d9` au type `…/FR/11cb64a4-6134-4b0e-aa6b-4a90250924ab` (« FR - Test without evidence match (TC18) ») ;
> - `5b957850-7e75-476f-b633-d36c94e8cfcc` (« FR - Compound test evidence »), la combinaison de `…/FR/869a6748-…` et `…/FR/9bc466ca-…` ;
> - `f7e6a4a8-1836-4712-9e70-a9bab7c68326` au type `…/FR/dc8598fb-b315-41a5-8002-77c4a34e61a9` (« FR - Test with preview, without reauthentication »).
>
> Le Data Service Directory sert ces types sur `AP_FR_01`, qui annonce `oots-edm:v1.2` et `oots-edm:v2.0`, en `application/pdf`. « FR - Test Evidence Type not held » est sous le service `f18ea00e-6b1e-40bc-aa33-65ebdbcfd513`, « FR - Test without evidence match (TC18) » sous le service `452609b2-efef-484d-bbaf-a1ea11ab6257`, « FR - Test with preview, without reauthentication » sous le service `f482a2d9-7372-4944-8893-d10168bf23d8`, tous trois rattachés à « FR - Test Evidence Provider ».
>
> La France sert un justificatif pour « FR - Test Evidence Type », « FR - Test Evidence Type for abroad » et « FR - Test with preview, without reauthentication », sans ré-authentifier l'usager pour ce dernier. Elle répond à « FR - Test without evidence match (TC18) » sans justificatif : une liste vide, après que l'usager a lu sur l'espace de prévisualisation qu'aucun document ne lui correspond, ou tout de suite si la requête ne permet pas la prévisualisation. Elle refuse « FR - Test Evidence Type not held » par `EDM:ERR:0004`, puisqu'elle n'en détient aucun.
>
> Le faux requêteur nomme donc `ffffffff-…` en `requirementId`, et la démarche de démonstration en demande la carte : le type demandé ne dépend pas de l'ordre des exigences. Si cette exigence cesse de publier un type français, la requête est refusée en `422`.

## Configuration attendue

Le test vérifie ces points avant de commencer et échoue sur un message explicite si l'un manque :

| Variable | Valeur attendue |
| --- | --- |
| `EVIDENCE_REQUEST_ENABLED` | `true`, sinon l'API répond `501` |
| `FAKE_FRANCE_CONNECT_ISSUER` | l'adresse à laquelle le faux FranceConnect+ répond, de la forme `<schéma>://<hôte>[:<port>]/api/v2` ; c'est son *issuer*, celle dont il compose chaque endpoint de sa découverte, et celle que la démarche appelle. Le port qu'il **écoute** est `PORT_FAKE_FRANCE_CONNECT` quand la composition le lui passe, et celui de cette adresse sinon — les deux ne diffèrent que derrière un frontal qui termine TLS. Laissée vide, le service refuse de démarrer et les scénarios d'identification échouent |
| `REAL_FRANCE_CONNECT_ISSUER`, `REAL_FRANCE_CONNECT_CLIENT_ID`, `REAL_FRANCE_CONNECT_CLIENT_SECRET` | **vides** : le bac à sable exige un domaine déclaré, que ni la pile locale ni l'intégration continue n'ont |
| `PROCONNECT_ISSUER`, `PROCONNECT_CLIENT_ID`, `PROCONNECT_CLIENT_SECRET` | **vides**, comme `.env.oots.template` les écrit : la console s'ouvre sans ProConnect ; `PROCONNECT_AGENT_DOMAINS` à `numerique.gouv.fr` |
| `EVIDENCE_BROKER_BASE_URL`, `DATA_SERVICE_DIRECTORY_BASE_URL` | **vides**, faute de quoi elles remplacent la découverte DNS |
| `COMMON_SERVICES_ENVIRONMENT` | `acc` : le segment d'environnement du nom NAPTR à résoudre, le pays d'une requête qui n'en nomme pas étant la France ; une requête qui en nomme un résout celui de ce pays. Il nomme aussi le truststore de l'instance de la Commission, `config/certificats/services_communs_acc.pem` ; les réponses d'une instance qu'un État membre héberge sont vérifiées avec les certificats que `CommonServicesInstance` déclare pour elle |
| `API_PARTICULIER_URL`, `API_PARTICULIER_TOKEN` | les valeurs de `.env.oots.template` : le bac à sable d'API Particulier et son jeton public, que les scénarios du statut étudiant appellent réellement : la pile doit avoir accès à Internet ([README](../README.md)) |

> [!NOTE]
> **La France sert sur le type demandé, et non sur la démarche** (`EvidenceProvision::ChooseAnswer`, `ServedEvidenceType`). Elle déclare six types et en sert cinq :
>
> - une requête pour « FR - Test Evidence Type », « FR - Test Evidence Type for abroad » ou « FR - Test with preview, without reauthentication » reçoit le justificatif de démonstration sous n'importe quelle démarche, sauf `R1`, toujours différée ;
> - une requête pour « FR - Student status (MESRI) » reçoit le statut étudiant que le bac à sable d'API Particulier rend pour l'identité de la requête (en `application/json` si elle demande le JSON, en attestation `application/pdf` si elle ne demande que le PDF), ou une liste vide s'il ne la connaît pas ;
> - une requête pour « FR - Test without evidence match (TC18) » reçoit une réponse de succès à liste vide, aucun document ne correspondant à personne : au second échange, une fois que l'usager reconnu a lu sur l'espace de prévisualisation qu'aucun ne lui correspond, ou au premier si la requête ne permet pas la prévisualisation ;
> - tout autre type, « FR - Test Evidence Type not held » ou celui d'un autre État membre, reçoit `EDM:ERR:0004` (`ObjectNotFoundException`), ce qui est le comportement attendu tant qu'aucun fournisseur n'est branché pour ce type.
>
> Ce refus est testé des deux côtés. En requêteur, la démarche de démonstration demande « FR - Test Evidence Type not held », que les annuaires de l'acceptation publient pour la France sous « (TEST) Test Requirement » sans qu'elle le serve, et reçoit l'erreur dans [`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature) ; en fournisseur, un faux correspondant demande un type allemand.

## En cas d'échec

| Symptôme | Piste |
| --- | --- |
| `501 service_closed` | `EVIDENCE_REQUEST_ENABLED` ne vaut pas `true` |
| « `EVIDENCE_BROKER_BASE_URL` est renseignée » ou « `DATA_SERVICE_DIRECTORY_BASE_URL` est renseignée » au démarrage du scénario | un `.env.oots` antérieur au retrait du double nomme encore le faux annuaire : vider les deux variables |
| `502` avec « Annuaire injoignable » | l'acceptation ne répond pas, ou le HTTPS sortant et la résolution NAPTR sont filtrés sur le réseau où tourne le test |
| `500` avec « Truststore des annuaires illisible » | `config/certificats/services_communs_acc.pem` manque ou ne se lit pas |
| `500`, signature refusée | la chaîne `EC-OOTS-CS-ACC` → `CommisSign - 2 test` → racine a été renouvelée : reprendre `config/certificats/services_communs_acc.pem` |
| `422` avec `EB:ERR:0001` à l'étape des types | l'exigence `ffffffff-…` (« (TEST) Test Requirement 2 »), que le faux requêteur nomme sous `00`, ne publie plus de type français. Vérifier l'entrée française de l'Evidence Broker |
| `422` avec `DSD:ERR:0001` | l'entrée française du Data Service Directory a été modifiée ou supprimée |
| L'application sert une réponse d'annuaire périmée | le cache dure une heure (`CommonServicesQuery::CACHE_DURATION`) dans le processus du serveur : `docker compose restart web` |
| `401 invalid_token` | le jeton n'est pas passé en `Authorization: Bearer`, ou il est refusé : la phrase de `error` dit lequel de ses contrôles a échoué |
| `502 requester_keys_unreachable` | le faux requêteur n'est pas joignable depuis le conteneur `web` : le test tourne-t-il bien dans le conteneur ? |
| `403 unknown_requester` | l'inscription du faux requêteur n'est pas dans la base du serveur : la migration de `requester_registrations` a-t-elle été lancée en `development` ? |
| `Toujours pas vrai après 90 s`, les deux scénarios | Le service `worker` ne tourne pas — `docker compose ps`. L'exécution des travaux est `:external` : sans lui, ni la notification ni le ramassage périodique n'aboutissent, et les deux scénarios expirent après un 202 immédiat |
| `Toujours pas vrai après 90 s`, un seul scénario | La réponse n'est pas revenue. Chercher `No rules found for properties` dans `logs/domibus-error.log` : la règle de notification ne s'applique pas. Sinon, PMode chargé ? certificats valides ? |
| La passerelle reçoit `403` de notre route | Le contrôle d'hôte de Rails refuse le nom de service `web` ; l'authentification n'est pas en cause. Voir `config.hosts` |
| `504` alors que le journal des messages montre un `ACKNOWLEDGED` **et** un `RECEIVED` | l'échange AS4 a abouti, mais le message entrant est parti à un autre plugin : vérifier que son `pluginType` vaut bien `backendWSPlugin` |
| `Unknown column 'PROCESSING_DETAIL' in 'field list'` | la base ne vient pas de l'image MySQL du même tag que Domibus — voir [versions_domibus.md](versions_domibus.md) |
| Un message jamais acquitté, sans erreur explicite | les alias du keystore et du truststore ne sont pas le nom de la partie — `scripts/ci/diagnose_domibus.sh` les affiche |
| `SEND_FAILURE` et un statut `BROKEN` **après un redémarrage** de la passerelle, alors que tout fonctionnait avant | le `KEYSTORE_TRUSTSTORE_PASSWORD` du `.env` et celui passé aux scripts divergent. Tant que la passerelle tourne, elle se sert du keystore et du truststore téléversés ; au redémarrage elle les relit depuis le disque avec le mot de passe du `.env`, et ne les ouvre plus |
| `500` avec `Point d'accès inexistant : AP_FR_01` | le PMode n'est pas chargé, ou les identifiants du Plugin User ne correspondent pas |
| « Le faux FranceConnect+ n'a pas répondu sur … » au démarrage du run | le service `fake-france-connect` n'est pas monté — `docker compose logs fake-france-connect` dit pourquoi —, ou le run a tenté d'en démarrer un à lui et le port était déjà pris |
| Les scénarios d'identification échouent tous sur le premier `Étant donné` | `FAKE_FRANCE_CONNECT_ISSUER` n'est pas renseignée dans le `.env.oots` du conteneur `web` |
| La zone de la démarche attend puis abandonne, sans rien dans les journaux de l'application | la passerelle a été configurée sur un autre port que celui que `web` écoute : elle pousse ses notifications sur `web:<PORT_OOTS_FRANCE>`, et rien n'écoute en face. `scripts/ci/diagnose_domibus.sh` signale l'écart ; le remède est dans [domibus_context.md](domibus_context.md#comment-oots-france-utilise-domibus) |
| Un `500` du faux contenant « n'est pas géré par le gem jwe » | la clé publiée par `/demo/franceconnect/cles_publiques` déclare `ECDH-ES` : générer une clé `RSA-OAEP-256`, comme le fait `scripts/ci/prepare_environment.sh` |

Les refus de Domibus se lisent dans `logs/domibus-error.log`, dont le seuil est `WARN` : ils y figurent sans le bruit de `catalina.out`. Comment suivre ces journaux et y faire apparaître les enveloppes SOAP échangées est décrit dans [domibus_context.md](domibus_context.md#lire-les-journaux).
