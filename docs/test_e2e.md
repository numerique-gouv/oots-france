# Test e2e à travers Domibus

> Ce document explique **comment jouer un échange OOTS complet en local**, de l'appel HTTP jusqu'au justificatif retransmis au requêteur.

## Pourquoi ce test existe

La suite unitaire (`spec/`) remplace partout les frontières par des doublures : c'est ce qui la rend rapide et déterministe, mais elle ne prouve rien sur le transport. Aucun de ses exemples ne détecterait un PMode absent, un certificat expiré, un Plugin User mal configuré ou une enveloppe SOAP que Domibus refuse.

Les scénarios de bout en bout (`features/`) comblent ce trou : ils exercent la chaîne réelle — requête construite, soumise au WS plugin, transportée en AS4, reçue, notifiée par la passerelle, traitée en tâche de fond, réponse renvoyée, justificatif retransmis au requêteur.

## Trois configurations, une seule qui sort

Les scénarios s'écrivent pour quelqu'un qui ne lira pas le code, avec les mots du [glossaire](glossaire.md) et selon les règles de [CLAUDE.md](../CLAUDE.md#a-scenario-is-read-by-someone-who-will-not-read-the-code). `features/` se joue sous deux profils, que `config/cucumber.yml` déclare et que l'étiquette `@bout_en_bout` sépare : le profil par défaut, qui ne franchit aucune frontière, et celui du bout en bout, qui les franchit toutes.

| | `spec/` | `features/`, profil par défaut | `features/`, profil `bout_en_bout` |
| --- | --- | --- | --- |
| Commande | `bundle exec rspec` (via `make test`) | `bundle exec cucumber` (via `make cucumber`) | `make e2e` |
| Réseau sortant | **aucun** : WebMock, par `spec/rails_helper.rb` | **aucun** : WebMock, par `features/support/webmock.rb` | **le vrai** : WebMock y est désactivé |
| Prérequis | une base | une base, et un navigateur pour les scénarios étiquetés `@javascript` | pile démarrée et Domibus configuré |
| Workflow GitHub | `tests.yml` | `tests.yml` | `e2e.yml` |

> [!IMPORTANT]
> **Hors du bout en bout, un appel qui sort fait échouer le scénario en nommant l'adresse** ; il n'est pas rattrapé en silence. Une page qu'un scénario ouvre et qui interroge un serveur de la Commission — la liste de codes du [chapitre 3.5.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932952), par exemple — se donne donc son double dans la définition d'étape, comme le fait celle de la démarche de démonstration. C'est voulu : la suite ne dépend ni du réseau ni de la disponibilité d'un hôte extérieur, et un appel ajouté par mégarde se voit au premier passage.

> [!IMPORTANT]
> Les scénarios de bout en bout portent l'étiquette `@bout_en_bout`, que le profil Cucumber par défaut écarte, et cela doit le rester : le workflow `tests.yml` tourne sur un runner nu, sans passerelle. Les y inclure ferait échouer toutes les CI.

**L'étiquette `@javascript` est l'autre, et elle ne change pas de profil** : les scénarios qui la portent restent dans le profil par défaut, et un navigateur sans tête tourne sur un runner nu. Elle dit seulement par quoi le scénario est joué — Cuprite au lieu de `rack_test`, donc un navigateur qui exécute vraiment les contrôleurs Stimulus de la console ([espace_administration.md](espace_administration.md)) au lieu d'un client qui les ignore. `features/pages_des_annuaires.feature`, `features/zone_de_demande_de_la_demarche.feature`, `features/combinaison_de_la_demarche.feature`, `features/refus_de_france_connect.feature`, `features/suivi_du_test_de_connectivite.feature` et `features/declaration_francaise.feature` la portent. Comment installer le navigateur qu'elle demande est au [README](../README.md#tests), qui possède l'installation ; en intégration continue il vient de l'image du runner, et [`tests.yml`](../.github/workflows/tests.yml) échoue en le nommant si elle cesse d'en livrer un.

> [!NOTE]
> Un scénario `@javascript` privé de son étiquette **échoue**, et c'est la preuve qu'il sert à quelque chose : `rack_test` n'exécute aucun script, si bien qu'un scénario qui passerait sans navigateur n'éprouverait rien du JavaScript.

## En intégration continue

Le workflow [`.github/workflows/e2e.yml`](../.github/workflows/e2e.yml) rejoue ce scénario en montant la pile de zéro, à chaque poussée sur `main` et sur chaque *pull request*. Il automatise ce que l'installation locale demande de faire :

| Étape | Script |
| --- | --- |
| Écrire des `.env*` jetables (clé de déchiffrement générée à la volée) | `scripts/ci/prepare_environment.sh` |
| Attendre le déploiement de la webapp | `scripts/ci/wait_for_domibus.sh` |
| Générer les certificats, charger le keystore, le truststore et le PMode, créer le Plugin User, vérifier par un message AS4 de test | `scripts/configure_domibus.sh`, qui appelle `scripts/generate_certificates.sh` |
| Le rejouer sans variable, et vérifier qu'il garde le PMode et le keystore qu'il vient de charger et n'écrit qu'un bloc de notification | `scripts/configure_domibus.sh` |
| Vérifier, après le scénario, que la passerelle a remis chaque notification à l'application : aucune ligne d'échec dans `logs/domibus.log`, aucune ligne de `WS_PLUGIN_TB_BACKEND_MSG_LOG` dont une tentative a échoué, au moins une `SENT` — voir [domibus_context.md](domibus_context.md#comment-oots-france-utilise-domibus) | `e2e.yml` |
| Documenter un échec (journaux des messages et des erreurs) | `scripts/ci/diagnose_domibus.sh` |

> [!WARNING]
> `scripts/ci/prepare_environment.sh` écrit des `.env*` jetables et refuse de s'exécuter si ces fichiers existent déjà : ils ne sont pas versionnés, et sa sortie remplacerait une configuration locale irrécupérable. Sur un runner ils sont absents, et le script écrit sans rien demander ; `FORCER=1` passe outre.

### Les certificats

Les certificats livrés avec l'image sont publics et partagés par toutes les installations : `scripts/configure_domibus.sh` en génère d'autres et les téléverse. Tout passe par l'API REST, rien n'est à déposer sur le disque de la passerelle.

Ce sont les **alias** qui demandent de l'attention : le nom de la partie, et rien d'autre. Un alias qui s'en écarte fait échouer la signature ou le chiffrement — la convention est donnée dans [domibus_context.md](domibus_context.md).

> [!IMPORTANT]
> Le truststore porte les certificats du *destinataire*, le keystore les clés de l'*émetteur* : corriger l'un sans l'autre ne fait que déplacer l'erreur de `receiver certificate is not valid` à `sender certificate is not valid`.

`scripts/configure_domibus.sh` passe par l'API REST d'administration plutôt que par la console web, et sert aussi bien en local : son emploi et ses identifiants sont décrits dans le [README](../README.md#configurer-domibus-en-une-commande). Il se termine par un **message AS4 de test** — l'« avion en papier » de la console — dont il attend l'acquittement : la signature, le chiffrement et les alias sont donc validés avant que l'application n'entre en jeu. S'il passe et que le test de bout en bout échoue, la passerelle est hors de cause.

> [!NOTE]
> Domibus applique aux Plugin Users une politique de mot de passe stricte : 16 à 32 caractères, avec majuscule, minuscule, chiffre et caractère spécial. Un mot de passe plus court est refusé avec `[DOM_001]`, et l'application reçoit ensuite des `403` sur toutes ses requêtes.

## Lancer le test

Une fois la pile démarrée par `make up` — ce qu'elle démarre est énuméré au [README](../README.md#installer-et-lancer), sur une installation posée par `make setup` :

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
> Les quelques secondes que dure un scénario de requête tiennent au cron du répartiteur de notifications, que `scripts/configure_domibus.sh` resserre à cinq secondes — il vaut une minute par défaut, ce qui ferait de cette latence-là celle de l'échange entier.

> [!IMPORTANT]
> Les scénarios s'exécutent **dans le conteneur `web`** (c'est ce que fait `make e2e`). L'annuaire `DONNEES_REQUETEURS` désigne le faux requêteur par `http://web:4000` — un nom de service, et non `localhost` : le justificatif est retransmis par le travailleur de fond, qui tourne dans un autre conteneur que le scénario. Avec `localhost`, il n'y trouverait personne.
>
> Le port d'écoute, lui, est déduit de cette même URL : changer l'annuaire suffit à déplacer le faux requêteur, sans toucher au test.

## Ce que les scénarios jouent

Six fichiers. Deux mettent la France face à un autre État membre, selon le rôle qu'elle y tient ; deux n'ont affaire ni à Domibus ni aux annuaires ; les deux derniers font de la démarche de démonstration, par la console puis par sa version publique, un requêteur comme un autre. [`identification_france_connect.feature`](../features/identification_france_connect.feature) éprouve le **faux FranceConnect+** décrit plus bas, endpoint par endpoint et refus par refus, sans qu'une ligne de la démarche soit en jeu. [`demarche_de_demonstration.feature`](../features/demarche_de_demonstration.feature) fait l'inverse : il traverse le faux **par la démarche**, du bouton de l'accueil à la page des justificatifs identifiée, et éprouve ce que l'application en fait — l'identité affichée et non saisie, le niveau de garantie tel qu'il a été atteint, le pseudonyme que la page n'affiche pas, la rotation des clés de signature, la déconnexion qui ferme la session du portail avec celle de l'exploitant, et celles de la carte de l'identité et du fil d'Ariane, qui la ferment seule, la console restant ouverte. Il entre dans la console [sans ProConnect](#lespace-dadministration-sans-proconnect), en *administrateur de démonstration*. Ce que le faux ne peut pas éprouver — un identifiant mal formé, une signature hors de son JWKS, un niveau inférieur à celui demandé — est éprouvé par `make test`. [`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature) prend la suite sous `00` : l'usager identifié lit, sur la carte « *(TEST) Test Requirement 2* », qui fournira son justificatif et de quel type, confirme la demande de cette carte — et la démarche appelle alors la France par `GET /requete/pieceJustificative`, en HTTP, avec un jeton du bénéficiaire qu'elle signe et que la France ouvre en lisant les clés qu'elle publie, la zone de la carte annonçant alors que la demande est en cours. Chaque scénario choisit d'abord sa version, puis sa démarche, sur les deux écrans du choix, et le fichier joue la version dans les deux : « *l'usager qui a choisi la version 1.2 demande son justificatif en 1.2* » lit sur la fiche de l'échange que la requête est partie en `oots-edm:v1.2`, son jumeau en 2.0 y lit `oots-edm:v2.0` et la démarche `00` — l'acceptation se répondant à elle-même sur `AP_FR_01`, qui annonce les deux. La démarche demandant la prévisualisation, les deux scénarios se prolongent : l'usager suit le lien que la zone lui présente vers l'espace de la France, s'y identifie de nouveau sous `dk-substantial`, choisit « *Utiliser ce document dans ma démarche* », valide, et l'espace le ramène aussitôt sur la page des justificatifs avec `echange` et `conversation`, et la zone y dit « *Document retrieved successfully* » ; en 1.2, le lien suivi porte `returnurl` et `returnmethod`. « *l'usager refuse le document sur l'espace de prévisualisation, et la démarche le dit* » joue en 2.0 le choix « *Ne pas l'utiliser* », que la zone dit au retour. « *aucun document ne correspond à l'usager, qui le lit sur l'espace de prévisualisation, et la démarche le dit* », et son jumeau « *l'usager qui a choisi la version 1.2 lit qu'aucun document ne lui correspond, et la démarche le dit* », choisissent sur la carte « *(TEST) Test Requirement* » « *FR - Test without evidence match (TC18)* » : l'usager, identifié de nouveau sur l'espace, y lit qu'aucun document ne lui correspond, revient par le bouton — l'espace ne le renvoie pas de lui-même —, et la zone dit la même alerte qu'après un refus, la liste vide ne permettant pas de les départager ; le journal porte la seconde requête et une réponse sans justificatif. Le refus en 2.0 et le TC18 en 2.0 lisent tous deux sur la fiche de l'échange « Aucun justificatif après prévisualisation », la fiche étant celle du requêteur, et ce qui les départage est la ligne « Prévisualisation terminée » que le côté fournisseur journalise sous le même échange, de détail `refused` pour l'un, `unmatched` pour l'autre. Un scénario joue une autre démarche : « *une carte ajoutée sous une démarche qui ne la déclare pas ramène le justificatif* » ajoute, sous `T3`, la carte « *(TEST) Test Requirement* » que l'Evidence Broker ne lie pas à `T3`, la demande à la France, passe par l'espace de prévisualisation et lit dans sa zone « *Document retrieved successfully* » — la France servant sur le type demandé, quelle que soit la démarche. C'est le seul endroit où cette chaîne-là se voit entière, jusqu'au corps RegRep relu au journal du serveur et jusqu'au retour de l'usager. « *l'usager demande l'un après l'autre les deux documents de la combinaison que la France publie, chacun prévisualisé* » choisit sous `00`, sur la carte « *(TEST) Test Requirement* », « *FR - Compound test evidence* » : l'usager demande le premier document, et la page ne présente qu'un lien vers l'espace, le journal ne portant qu'un échange de la démarche ; il passe par l'espace sous `dk-substantial`, revient, lit le premier récupéré, demande le second et refait les mêmes pas ; la zone dit alors « *Les documents demandés ont tous été récupérés* », et le journal porte deux échanges sous une même conversation, pour `…/FR/869a6748-…` et `…/FR/9bc466ca-…`. « *l'usager demande un type que la France déclare sans le servir, et la démarche dit le refus* » choisit sous `00`, sur la carte « *(TEST) Test Requirement* », « *FR - Test Evidence Type not held* », le type que la France déclare sans le servir, le demande, et lit dans la zone de la carte « *The document cannot be provided* » et `EDM:ERR:0004` : la France refuse avant toute prévisualisation, la zone ne présente aucun lien vers l'espace, et le journal de l'échange porte la réception de cette seule erreur. « *l'usager demande son statut étudiant et ouvre l'attestation d'API Particulier* » choisit l'anglais dans l'en-tête, la version 2.0 et la démarche `T1`, s'identifie sous `etudiant-inscrit`, lit sur la carte « *Proof of enrolment in academic tertiary education* » le seul type que l'acceptation y publie pour la France, « FR - Student status (MESRI) », que son Data Service Directory publie en `application/json` et en `application/pdf`, et le demande ; la requête partie ne demande que le PDF et porte `PlaceOfBirth` `75102`, l'usager accepte sur l'espace l'attestation que la France a lue au bac à sable d'API Particulier, et la zone dit « *Document retrieved successfully* » ; « *Open the document* » ouvre un PDF. Il demande donc à la fois le faux FranceConnect+, la passerelle, les annuaires réels et le bac à sable d'API Particulier. [`demonstration_publique.feature`](../features/demonstration_publique.feature) rejoue la démarche par sa [version publique](espace_administration.md#la-version-publique), sous `/demonstration`, en *visiteur* sans aucune session de la console : « *le visiteur demande son justificatif en version 2.0 et le reçoit* » trouve le lien « Démo » dans le menu de la page d'accueil, lit le bandeau de démonstration sur l'écran du choix de la version, s'identifie sous `dk-substantial`, demande la carte « *(TEST) Test Requirement 2* », lit au journal que la requête est partie sous `IDENTIFIANT_REQUETEUR_DEMONSTRATION_PUBLIQUE` et qu'elle nomme le requêteur « Démonstration publique d'OOTS-France », puis passe par l'espace de prévisualisation et revient sur la page des justificatifs de la version publique, qui dit « *Document récupéré avec succès* » ; son jumeau le joue en 1.2, et « *le visiteur saisit une identité à la main et la retrouve sur la page des justificatifs* » saisit son identité au faux. Ses pas de parcours sont ceux de la console, qui servent les deux acteurs. [`requete_de_justificatif.feature`](../features/requete_de_justificatif.feature) la met en **requêteur** et couvre deux des trois réponses que le code de production sache produire — le justificatif et la réponse différée —, plus la conversation qui peut en couvrir plusieurs, et le format que le portail nomme ; la troisième, l'erreur, le requêteur la reçoit dans [`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature) :

| Scénario | Démarche | Ce qui revient |
| --- | --- | --- |
| Nominal | `00` | le justificatif de démonstration engendré par le fournisseur, retransmis au requêteur, et une redirection vers `/oots/callback` |
| Une conversation, deux échanges | `R1` deux fois | deux échanges distincts sous le `ConversationId` que la démarche a fourni ; `R1`, différée, ne fait partir aucun justificatif qu'un scénario suivant recevrait |
| Réponse différée | `R1` | une réponse de statut `Unavailable` : l'échange passe en `deferred` et l'appelant lit la date dans `dateDisponibilite`, sans qu'aucun justificatif circule |
| Format nommé | `00`, `format=application/pdf` | le justificatif de démonstration, remis sous `application/pdf` |
| Format non publié | `00`, `format=application/json` | un `422` : le Data Service Directory ne publie pas de JSON pour ce type, et rien ne part |
| Statut étudiant en JSON | `T1`, « FR - Student status (MESRI) », `format=application/json`, pour Martin Jacques, né le `2004-01-01` à `75102`, de sexe masculin | le statut étudiant lu au bac à sable d'API Particulier, remis sous `application/json` |

Le justificatif d'une réponse différée n'est **pas** attendu sur le même échange : le [chapitre 4.5.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932951) veut une nouvelle requête à la date annoncée, et c'est le scénario nominal qui joue cette requête-là.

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
| Statut étudiant en PDF | le même type, pour la même personne, en `application/pdf` seul | l'attestation qu'API Particulier engendre, en `MainEvidence` `application/pdf` |
| Statut étudiant d'un inconnu | le même type, pour une personne que le bac à sable ne connaît pas | une réponse de succès à liste vide, sans prévisualisation ; l'échange est « Aucun justificatif » |
| Aucun document, sans prévisualisation | « FR - Test without evidence match (TC18) », `PossibilityForPreview` à faux | une réponse de succès à liste vide ; l'échange est « Aucun justificatif », et son journal n'a aucune ligne « Prévisualisation terminée » |

[`previsualisation.feature`](../features/previsualisation.feature) la garde en fournisseur et joue son espace de prévisualisation ([chapitre 4.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935)) : le faux correspondant forge les deux requêtes au nom de l'identité de test `dk-substantial` du faux FranceConnect+, et l'usager suit l'adresse émise avec le navigateur sans JavaScript de `features/support/demo_browser.rb`, s'identifie de nouveau sur l'espace sous cette identité, puis choisit. « *l'usager qui s'identifie sous une autre identité ne voit rien, et la seconde requête reçoit "EDM:ERR:0001"* » s'y identifie sous `dk-high` : la page dit que le document ne peut pas être fourni, et l'`error_sent` de la seconde requête porte `EDM:ERR:0001` sans adresse. « *aucun document ne correspond à l'usager, qui le lit sur l'espace, et la seconde requête reçoit une liste vide* » et son jumeau en `oots-edm:v1.2` forgent les deux requêtes pour « FR - Test without evidence match (TC18) » : l'usager reconnu lit qu'aucun document ne lui correspond, sans rien à choisir — puis rouvre la page —, et le `response_sent` de la seconde requête ne porte aucune empreinte. Le statut de l'échange se lit sur la base du serveur et se dit par le libellé de la console : « Refusé par l'usager » pour le refus, « Aucun justificatif » pour TC18, sur l'échange de la seconde requête ; la ligne « Prévisualisation terminée », une seule, de détail `refused` ou `unmatched`, sous l'échange de la première. « *pour le type "FR - Test with preview, without reauthentication", l'usager voit le document sans s'identifier de nouveau, et la seconde requête le reçoit* » et son jumeau en `oots-edm:v1.2` forgent les deux requêtes pour ce type : l'usager ouvre l'espace sans passer par le faux FranceConnect+, accepte, et le journal de l'échange ne porte aucune ligne « Identité contrôlée » ([eidas_context.md](eidas_context.md#ce-que-ce-dépôt-en-fait-aujourdhui)). L'adresse se lit sur l'`error_sent` du journal, et le document servi se compare, par son empreinte, à celui que la page a offert.

| Scénario | Ce qui est forgé | Ce que la France répond |
| --- | --- | --- |
| L'usager accepte | une requête `PossibilityForPreview` à vrai, puis la seconde sous le même `ExchangeId`, avec `PreviewLocation` et `ReturnLocation` | `EDM:ERR:0002` et son adresse, puis le document vu ; l'espace ramène l'usager à l'adresse de retour |
| L'usager refuse | la même paire | `EDM:ERR:0002`, puis une réponse de succès à liste vide |
| Ligne 1.2 | la même paire en `oots-edm:v1.2`, sans `ReturnLocation`, l'adresse de retour venant par `returnurl` | `EDM:ERR:0002` avec `PreviewMethod` à `GET`, puis le document ; le retour dès le choix |
| Espace rouvert | la première requête seule | la page dit le choix enregistré et n'offre plus rien |
| Sans ré-authentification | la paire pour « FR - Test with preview, without reauthentication » | `EDM:ERR:0002`, la page offre le document sans que l'usager s'identifie, puis le document vu ; aucune ligne « Identité contrôlée » |
| Sans ré-authentification, ligne 1.2 | la même paire en `oots-edm:v1.2`, l'adresse de retour venant par `returnurl` | `EDM:ERR:0002` avec `PreviewMethod` à `GET`, la page offre le document sans identification, le retour dès le choix, puis le document |
| Statut étudiant | la paire pour « FR - Student status (MESRI) » au nom de Martin Jacques, l'usager s'identifiant sous `etudiant-inscrit` | `EDM:ERR:0002`, la page affiche le statut lui-même et aucun lien vers un document, puis le statut en `application/json` |
| Statut étudiant en PDF | la même paire en `application/pdf` seul | `EDM:ERR:0002`, la page n'affiche que le lien vers l'attestation, sans le statut, que l'usager ouvre, puis cette attestation en `application/pdf`, de la même empreinte |
| Statut étudiant sans le sexe ni le lieu | la même paire, sans `Gender` ni `PlaceOfBirth` dans la requête et sans `PossibilityForPreview` à vrai | `EDM:ERR:0002` quand même : la France lit le statut une fois l'usager identifié, avec le `gender` et le `birthplace` que rend le faux FranceConnect+, puis le sert |

[`previsualisation_demandee.feature`](../features/previsualisation_demandee.feature) joue le même chapitre du côté qui demande, sur la boucle où la France se répond à elle-même : le faux requêteur demande sous `00`, en nommant l'exigence « *(TEST) Test Requirement 2* », avec `previsualisationRequise`, lit `preview_required` et la description, confirme par `POST /requete/:exchange_id/previsualisation` avec son jeton et `/oots/callback` pour `adresseRetour`, et l'usager, dans le navigateur de `features/support/demo_browser.rb`, ouvre l'espace de la France par le lien reçu, s'y identifie de nouveau sous `dk-substantial` — l'identité au nom de laquelle le faux requêteur a demandé —, choisit, et l'espace le ramène par le relais `/retour/` de la France, qui le redirige vers `/oots/callback?echange=…&conversation=…`, où le faux requêteur relève les deux identifiants.

| Scénario | Ce que l'usager choisit | Ce que le portail reçoit |
| --- | --- | --- |
| L'usager accepte le document, et le portail le reçoit | « Utiliser ce document dans ma démarche » | le justificatif sur `/oots/document`, l'état `delivered` ; le journal porte deux `request_sent` et le `return_to_procedure` |
| L'usager refuse le document, et le portail ne reçoit rien | « Ne pas l'utiliser » | aucun justificatif, l'état `declined` |

[`test_de_connectivite.feature`](../features/test_de_connectivite.feature) éprouve la page des points d'accès de l'espace d'administration : « *le point d'accès de la France acquitte le test de connectivité* » y teste `AP_FR_01`, que la passerelle de la pile déclare seule, et rouvre la page jusqu'à lire « connecté » — la passerelle ne notifiant rien d'un message de test, le verdict n'arrive que quand un job le lit, `FollowConnectivityTestJob` quelques secondes après le départ ou `ReadConnectivityVerdictsJob` à la minute. Il entre dans la console sans ProConnect, comme la démarche.

L'émission en 1.2 — sans `ReturnLocation`, l'adresse de retour ajoutée au lien — se joue par la démarche, de la première requête au retour de l'usager, dans [`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature), ce fichier-ci restant en 2.0 ; `make schematron` juge la seconde requête dans les deux lignes.

Le scénario nominal de [`requete_de_justificatif.feature`](../features/requete_de_justificatif.feature) reste en 2.0 : la France déclare les deux versions dans le DSD d'acceptation, et c'est ce que le service retenu annonce qui décide — il les annonce toutes deux, et la 2.0 est celle que ce dépôt préfère (voir [versions_tdd.md](versions_tdd.md)). L'émission en 1.2 se joue de bout en bout par la démarche, de la première requête au retour de l'usager, dans [`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature) ; `make schematron` la juge en outre sur les règles de l'étiquette 1.2.5.

L'échange boucle sur la seule passerelle `AP_FR_01` du PMode d'exemple : l'application se répond donc à elle-même, sans dépendre d'un autre État membre (voir [domibus_context.md](domibus_context.md)). Le test tient les quatre rôles que l'application n'assure pas :

1. **Faux requêteur** — `features/support/fake_requester.rb`, monté par une étape du `Contexte`, arrêté après le scénario ; il expose `/auth/cles_publiques` (le JWKS qui valide la signature du jeton bénéficiaire), encaisse le justificatif sur `/oots/document` et sert d'URL de retour sur `/oots/callback`.
2. **Jeton bénéficiaire** — un JWT signé en `ES256` par le faux requêteur, puis chiffré en `RSA-OAEP-256` / `A256GCM` pour la clé publique d'OOTS-France. C'est la forme qu'attend `BeneficiaryToken` ; le paramètre `beneficiaire` de l'API n'est pas un nom, mais ce jeton.
3. **Faux correspondant** — `features/support/fake_correspondent.rb`, qui n'intervient que dans les scénarios de réception. La boucle sur une passerelle unique a un effet de bord : la France ne reçoit jamais que des requêtes qu'elle a construites, conformes par construction et sous un identifiant neuf, si bien qu'aucun refus ne serait éprouvé là où le transport est réel. Le faux correspondant forge donc une requête avec les constructeurs du dépôt, dans la version qu'on lui demande, altère le corps RegRep rendu — le geste qu'`envelope_with_body` fait dans la suite unitaire — et la soumet au plugin WS. Sur la ligne 1.2 son entête ne nomme aucun échange, la France en engendre un pour elle-même, et le journal se lit alors par l'identifiant de la requête. Ce que la France en fait se lit dans le **journal**, qu'aucune route n'expose à dessein.
4. **Faux FranceConnect+** — `features/support/fake_france_connect/`, décrit à la section suivante. Seul des quatre à ne pas être monté par le run : c'est un **service de la pile**, que `make up` lance à côté de l'application et qui tourne tant qu'elle tourne. Les scénarios pilotent celui-là — rotation des clés, péremption d'un `code` — par les commandes qu'il expose hors de son *issuer*, et n'en démarrent pas un second ; ils savent en démarrer un pour eux seuls, mais uniquement si rien ne répond déjà à l'adresse annoncée.

> [!IMPORTANT]
> Le jeton est chiffré pour la clé **lue sur `/auth/cles_publiques`**, jamais pour une clé dérivée à côté. C'est précisément le contournement qui a laissé passer, des mois durant, une route qui échouait : la suite ne l'appelait pas.

Le reste du trajet est du code de production : `EvidenceRequest::Fetch` résout le type de justificatif, le fournisseur et le point d'accès, soumet la requête à Domibus et ouvre un `Exchange`. La passerelle notifie ensuite l'application de la requête revenue dans sa propre file ; `EvidenceProvision::Answer` y répond avec le justificatif qu'`EvidenceDocumentBuilder` engendre pour cette réponse-là, et la notification de cette réponse règle l'échange. Le scénario confronte enfin l'empreinte SHA-256 du PDF reçu à celle que le journal a consignée : la France ne garde pas les octets qu'elle a servis, donc il n'y a aucun fichier d'origine à comparer.

La réponse différée de `R1` emprunte exactement le même trajet ; seule change la réponse construite. Un refus du fournisseur, lui, ne s'y joue pas : le faux requêteur demande un type que la France sert, et l'encadré « *La France sert sur le type demandé* » dit où ce refus se joue.

## Le point d'autorisation que les scénarios navigateur joignent

Le faux ci-dessous est un processus lancé à côté de la suite, et le profil par défaut ne le lance pas. Or la page des justificatifs de la démarche n'a d'identité que par le retour de FranceConnect+, et les scénarios de `features/zone_de_demande_de_la_demarche.feature`, de `features/combinaison_de_la_demarche.feature` et de `features/refus_de_france_connect.feature` en ont besoin sans lui.

Ce qu'ils doublent est **un seul aller**. De toute la cinématique, une seule requête part du navigateur — la redirection vers le point d'autorisation ; le document de découverte, le JWKS, `/token` et `/userinfo` sont demandés par l'application, dans le processus du scénario, donc doublés par WebMock comme les specs de requête les doublent. Et cet aller-là ne peut pas être détourné ailleurs : `FranceConnectClient` reconstruit chaque adresse sur l'origine de l'*issuer* du FranceConnect+ qu'on lui a donné, et refuse tout ce qui n'en relève pas, si bien que le point d'autorisation est nécessairement sur cet émetteur.

L'émetteur devient donc, le temps d'un scénario, une adresse du **serveur de Capybara lui-même**, et `features/support/browser_france_connect.rb` enrobe l'application pour servir le seul chemin que le navigateur touche : il lit `state` et `nonce` sur l'adresse reçue, retient le `nonce`, et redirige sur le chemin de `redirect_uri`. Tout le reste de cette origine tombe dans l'application, ce qui rend le montage invisible aux autres scénarios.

Ce que cette forme préserve, et qui l'a fait retenir : le `state` et le `nonce` **ne sont jamais écrits en session à la main**, ils sont lus sur l'adresse où le navigateur a été envoyé — sans quoi le scénario ne prouverait rien de ce qui lie le retour au départ. Le double de `/token` est pour cela bâti à l'appel, afin de sceller le `nonce` que l'enrobage vient de retenir.

ProConnect, que la page de connexion de l'espace d'administration fait joindre au navigateur, lui fait faire **deux allers** : la redirection vers le point d'autorisation, et celle vers la fin de session à la déconnexion. `features/support/browser_pro_connect.rb` les sert de la même façon, sur le serveur de Capybara, et renvoie aussitôt sur le chemin de l'adresse de retour — avec le code et le `state` à la connexion, ou l'`error` d'un refus quand le scénario le demande, et le `state` seul à la déconnexion. Le reste est doublé : la découverte, le JWKS et `/userinfo` par `spec/support/pro_connect_stubs.rb`, `/token` par `features/support/browser_pro_connect_stubs.rb`, qui le signe pour le `nonce` du départ, et aucun scénario de `features/connexion_espace_administration.feature` ne sort vers le réseau.

## L'espace d'administration, sans ProConnect

Les scénarios qui lisent l'espace d'administration y entrent par le bouton « *Se connecter sans ProConnect (Dev)* », que la page de connexion n'offre qu'en développement et en test, et dont la route n'existe pas ailleurs ([espace_administration.md](espace_administration.md#y-accéder-en-local)) : un poste sans la clé des credentials de développement, comme l'intégration continue, n'a pas d'identifiants ProConnect, et `make e2e` comme le profil par défaut s'en passent. Ce bouton connecte l'*administrateur de démonstration*, que le journal, les jobs et les points d'accès n'admettent que nommé administrateur : sous `make e2e`, le seed que joue `make setup` — et `e2e.yml` — l'a nommé ; sous le profil par défaut, dont la base n'est jamais semée, l'étape « *un administrateur connecté à l'espace d'administration* » le nomme elle-même, et « *un agent connecté à l'espace d'administration* » entre sans l'être, pour les pages ouvertes à tout agent. La vraie cinématique n'est donc jouée par aucune suite contre ProConnect lui-même : `make test` l'éprouve contre ses doubles, et `features/connexion_espace_administration.feature` dans un navigateur, le point d'autorisation et la fin de session servis par la suite comme décrit ci-dessus.

## Le faux FranceConnect+

La démarche de démonstration n'a pas d'autre moyen de tenir l'identité d'un usager européen : l'accès au bac à sable FranceConnect+ attend un déploiement joignable, que l'intégration continue ne lui donne pas, et le nœud eIDAS n'est jamais visible d'un fournisseur de service — [« l'accès au noeud d'interopérabilité se fait au travers de FranceConnect+ »](https://docs.partenaires.franceconnect.gouv.fr/fs/passerelle-eidas/projet-fonctionnement-noeud-eidas/). Ce qu'il faut jouer est donc **FranceConnect+ lui-même**, et non une identité injectée dans le code. [eidas_context.md](eidas_context.md) dit ce que le vrai rend et ce que les TDD en attendent ; cette section-ci ne décrit que le faux.

Ce que le faux rend, refuse, vérifie et enchaîne vient du [code source de FranceConnect+](https://github.com/france-connect/sources) lu au commit [`93cd5d7`](https://github.com/france-connect/sources/tree/93cd5d7c16c1d0937586a09f4c4a06dcacdb6645), et de la [documentation fournisseur de service](https://docs.partenaires.franceconnect.gouv.fr/fs/) là où elle suffit. **Aucune ligne de ces sources n'est copiée ni construite** : elles sont sous [AGPL-3.0](https://github.com/france-connect/sources/blob/main/LICENSE.md) et servent de référence de lecture. Les fichiers du dépôt qui les citent nomment le fichier d'origine en commentaire, pour qu'une relecture puisse y retourner.

### Comment il se lance, et ce qu'il coûte

Un **processus fils**, lancé par le `BeforeAll` de `features/support/env.rb` et arrêté par l'`AfterAll` : il tourne à côté des scénarios, aucune étape ne le monte, et ce que le scénario lui commande — la rotation de ses clés de signature, le vieillissement d'un code d'autorisation — passe par une surface HTTP, hors de son processus. C'est ce qui permettra à la pile locale de le lancer elle-même sans que le scénario en démarre un second.

Le lancement tient à deux conditions. `URL_FAUX_FRANCE_CONNECT` doit être renseignée — le profil par défaut tourne sur un runner nu, sans `.env` : il n'en démarre donc aucun — et **rien ne doit déjà répondre à cette adresse**, auquel cas le scénario pilote celui qui tourne. Le coût est de l'ordre de la seconde : un WEBrick et un bundle à charger, aucune image, aucun réseau sortant.

### Les identités de test

Ce sont les identités du faux, pas des personnes : les noms sont des noms d'usage inventés, et « il est interdit d'utiliser de vraies données personnelles » vaut ici comme au bac à sable. Les trois étudiants sont les cas de test du staging d'API Particulier, pris entiers — `birthplace` compris, sans lequel le staging ne retrouve personne de né en France — dans [`mocks/payloads/api_particulier_v3_mesri_statut_etudiant_with_civility/`](https://github.com/datagouv/apistration/tree/develop/mocks/payloads/api_particulier_v3_mesri_statut_etudiant_with_civility) (`civility_etudiant_inscrit`, `civility_etudiant_admis`, `civility_etudiant_formation_continue`), un par situation que le staging distingue ; toute personne au nom de laquelle un scénario demande le statut étudiant est l'un d'eux, et une personne « inconnue » est une personne qu'aucun ne nomme. Leur `birthplace` est le code INSEE que FranceConnect donne à une identité française, et le faux le publie sous tous les pays ; le `birthplace` d'un vrai usager européen est un texte libre ([eidas_context.md](eidas_context.md)), et la France l'interroge alors sans lieu.

La première page du faux offre **un bouton par État membre**, France comprise, et les six identités ci-dessous derrière chacun d'eux : le pays choisi ne change que l'écran, jamais qui s'identifie — ce qui est fidèle, la passerelle ne rendant aucun pays à la démarche.

| Clé | Niveau (`acr`) | Claims |
| --- | --- | --- |
| `dk-substantial` | substantiel (`eidas2`) | `given_name` « Freja Marie », `family_name` « Sørensen », `birthdate` `2001-04-17`, `gender` `female`, `birthplace` « Aarhus » |
| `dk-high` | élevé (`eidas3`) | `given_name` « Mikkel Anker », `family_name` « Bruun », `birthdate` `1998-09-03` — ni `gender`, ni `birthplace`, qui sont facultatifs |
| `etudiant-inscrit` | substantiel (`eidas2`) | `given_name` « Jacques », `family_name` « Martin », `birthdate` `2004-01-01`, `gender` `male`, `birthplace` `75102` — inscrit |
| `etudiant-admis` | substantiel (`eidas2`) | `given_name` « Patrick », `family_name` « Melinard », `birthdate` `1990-01-01`, `gender` `male`, `birthplace` `78000` — admis sans être inscrit |
| `etudiant-formation-continue` | substantiel (`eidas2`) | `given_name` « Walid », `family_name` « Souli », `birthdate` `1998-01-01`, `gender` `male`, `birthplace` `78000` — inscrit en formation continue |
| `pl-substantial` | substantiel (`eidas2`) | `given_name` « Alicja », `family_name` « Roszponka », `birthdate` `1991-04-06`, `person_identifier` `PL/FR/91040665144` — ni `gender`, ni `birthplace` |

Un choix de plus, « *Input an identity* », déplie sur la même page un formulaire où l'exploitant saisit lui-même le prénom, le nom et la date de naissance de l'usager, pour une démonstration qui en veut d'autres que les six ci-dessus. L'identité saisie est de niveau élevé (`eidas3`), pour qu'aucun `acr_values` ne la refuse. Elle ne porte ni `gender` ni `birthplace`, et son identifiant interne est tiré de ce qui a été saisi : la même saisie, sous le même pays, rend le même `sub`. Un champ vide ou une date qui n'en est pas une est refusé par une page 400 `invalid_identity`.

Le même formulaire offre un quatrième champ, **facultatif** : la partie nationale de l'identifiant eIDAS de l'usager — `91040665144` pour une persona polonaise —, que le faux complète en `<pays choisi>/FR/<partie saisie>` comme le veut le [chapitre 2.1 §2.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932924) : la nationalité, la France comme destination, puis la partie saisie, débarrassée de ses blancs aux extrémités. La Grèce s'y écrit `EL` et non `GR`, comme l'exige le même paragraphe. Une partie de moins de 6 ou de plus de 256 caractères, ou qui contient un blanc, est refusée par la même page 400 `invalid_identity` : c'est la forme que `R-EDM-REQ-C040` (FATAL) impose à la requête. L'identifiant ainsi composé est listé à la confirmation, publié par `/userinfo` sous `person_identifier` — quels que soient les scopes demandés, aucun ne le couvrant —, et c'est de lui que le `sub` est alors dérivé. Le formulaire arrive prérempli, quel que soit le pays choisi, avec la persona polonaise qu'un correspondant fournit — Alicja Roszponka, née le 1991-04-06, partie nationale `91040665144` — : ce sont des valeurs et non des exemples, que l'exploitant modifie ou efface, et un identifiant effacé revient à n'en saisir aucun.

Un `preferred_username` égal au `family_name` s'ajoute sous le scope `profile` ou sous le sien, et sous aucun autre. Chacune des six identités fixes publie en plus son identifiant eIDAS sous `person_identifier`, quels que soient les scopes — `DK/FR/…` pour les cinq danoises, `PL/FR/91040665144` pour la persona polonaise —, et le `sub` en est dérivé. Aucune ne porte **ni pays, ni `birthcountry`, ni `email`** : le faux reproduit cette lacune de FranceConnect+ plutôt que de la combler. Une identité saisie sans identifiant ne porte pas non plus d'identifiant eIDAS, et c'est elle qui laisse `sdg:Identifier` absent de la requête, ce que le [XSD du profil de métadonnées](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/xsd/sdg/SDG-GenericMetadataProfile-v2.0.1.xsd) permet (`minOccurs="0"`). Ce qu'elles portent toutes, en revanche : `FamilyName`, `GivenName` et `DateOfBirth`, obligatoires au XSD même, et le niveau de garantie, que le XSD laisse facultatif mais que la règle Schematron `R-EDM-REQ-C036` (FATAL) impose.

L'identifiant interne d'une identité saisie sans identifiant ne sort jamais du faux : il n'entre que dans la dérivation du `sub`, pseudonyme de 64 caractères hexadécimaux suivis de `v1`, propre à chaque fournisseur de service — le faux le dérive de son `client_id`, quand le vrai le dérive de l'`entityId` que son annuaire associe au fournisseur.

### Ce dont il s'écarte sciemment

| Ce que fait le vrai | Ce que fait le faux | Pourquoi |
| --- | --- | --- |
| Chiffre l'ID Token en `ECDH-ES`, `RSA-OAEP` ou `RSA-OAEP-256` | honore `RSA-OAEP` et `RSA-OAEP-256`, refuse `ECDH-ES` par une erreur qui nomme le gem | le gem [`jwe`](https://rubygems.org/gems/jwe) 1.1.1 ne sait pas faire `ECDH-ES` ; `scripts/ci/prepare_environment.sh` rencontre la même limite et engendre une clé RSA. Le cas ne se présente donc pas |
| Accepte `client_secret_post` **et** `private_key_jwt` sur `/token` | n'accepte que `client_secret_post`, et le déclare ainsi dans sa découverte | aucun client de ce déploiement ne publie de jeu de clés de **signature** : la démarche n'en publie qu'un de chiffrement. Implémenter la seconde méthode serait construire pour un appelant qui n'existe pas. **`private_key_jwt` n'a donc jamais été exercée contre le faux** : qui branchera la démarche sur le bac à sable en s'en servant essuiera les plâtres |
| Refuse une identité d'un niveau inférieur à celui demandé par un **HTTP 500** dont le message ne dit rien de la cause (`CoreLowAcrException`, `error_description` « `authentication aborted due to a technical error on the authorization server` ») | répond une page 400 nommant `invalid_acr` | un 500 du faux est déjà ce que produit son filet à exceptions : les confondre rendrait une panne du faux indiscernable d'un refus attendu, et le scénario ne saurait plus ce qu'il éprouve |
| Présente une mire de fournisseurs d'identité français | n'est atteint qu'avec `idp_hint=eidas-bridge`, et refuse un appel sans `idp_hint` | seule la cinématique européenne est jouée ; le reste appartient au projet « L'identité de l'usager » |
| Tient une session unique (`allowedSsoAcrs`), exige un TLD dans les `redirect_uri`, vérifie les adresses IP sortantes | réauthentifie à chaque appel et ne reproduit rien de cela | hors du périmètre de la démonstration |
| Ne rend aucun identifiant eIDAS d'un usager européen : aucun claim de FranceConnect+ ne le porte | publie `person_identifier` pour chaque identité fixe et pour une identité saisie avec un identifiant, quels que soient les scopes | une démonstration doit pouvoir demander un justificatif à un État membre qui exige l'identifiant dans la requête, comme la Pologne, ce que le vrai FranceConnect+ ne permet pas aujourd'hui. Le nom du claim est celui que la démarche lit, un choix de ce dépôt ([eidas_context.md](eidas_context.md)) |
| Montre une page par étape du cœur, de la passerelle et du nœud | condense la cinématique en trois pages : le choix du pays, le choix d'une identité de test, la confirmation en anglais | le faux joue ce que l'usager voit, pas le protocole entre les trois |

### Déclarer le faux, le vrai, ou les deux

La démarche ne connaît FranceConnect+ **que par son document de découverte** : déclarer l'un ou l'autre est un changement de trois variables d'environnement, et rien dans le code. Chacun a son jeu, nommé pour dire lequel des deux il déclare — `URL_FAUX_FRANCE_CONNECT`, `IDENTIFIANT_CLIENT_FAUX_FRANCE_CONNECT` et `SECRET_CLIENT_FAUX_FRANCE_CONNECT` pour le faux du dépôt, `URL_VRAI_FRANCE_CONNECT`, `IDENTIFIANT_CLIENT_VRAI_FRANCE_CONNECT` et `SECRET_CLIENT_VRAI_FRANCE_CONNECT` pour le vrai —, la première de chaque jeu portant l'*issuer* dont la découverte est déduite. **L'accueil de la démarche offre un bouton d'identification par jeu renseigné**, et un déploiement peut donc les porter tous les deux : montrer le parcours sur des identités de test et l'éprouver contre le bac à sable ne demande plus de le reconfigurer entre les deux.

Un jeu renseigné à moitié refuse le démarrage en nommant les variables manquantes, et une configuration qui n'en renseigne aucun aussi : une carte qui mène à un refus certain mentirait, et aucune carte sans un mot laisserait la démonstration sans porte d'entrée.

Sur la pile locale comme en intégration continue, seul le faux est déclaré — son adresse et les deux constantes qu'il déclare (`features/support/fake_france_connect/clients.rb`), que `scripts/ci/prepare_environment.sh` et `.env.oots.template` écrivent sans rien à éditer à la main : le bac à sable exige un domaine déclaré, qu'aucune des deux n'a. L'espace de prévisualisation y ré-authentifie donc toujours par le faux : la dispense de ré-authentification, qui ne joue que là où le vrai est aussi déclaré ([eidas_context.md](eidas_context.md#ce-que-ce-dépôt-en-fait-aujourdhui)), n'y est jamais exercée, et les specs de requête de l'espace la couvrent. Seul « FR - Test with preview, without reauthentication » y passe l'espace sans identification, ce type n'en demandant aucune.

## Les annuaires centraux sont les vrais

La France est inscrite à l'Evidence Broker et au Data Service Directory de l'acceptation, et ces scénarios les interrogent pour de bon. Rien n'est doublé du côté des annuaires : la découverte DNS du [chapitre 3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) résout `fr.{eb,dsd}.v1.cs.acc.oots.tech.ec.europa.eu` vers l'instance de la Commission, les deux requêtes de l'Evidence Broker rendent l'exigence puis le type de justificatif, et le Data Service Directory nomme le point d'accès `AP_FR_01` — celui-là même que le PMode d'exemple déclare, ce qui fait boucler l'échange sur la passerelle locale.

C'est ce que les deux variables d'adresse court-circuitaient ; le [README](../README.md) dit pourquoi les laisser vides.

La signature détachée `oots-response-sig` du [chapitre 3.6.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932954) est vérifiée sur chaque réponse, contre `config/certificats/services_communs_acc.pem` : la chaîne `EC-OOTS-CS-ACC` → `CommisSign - 2 test` → `European Commission Root CA - 2 test`. Le contrôle porte donc sur la racine qui fait foi, et non plus sur une racine que le test s'était donnée.

> [!IMPORTANT]
> **Vérifier à la main demande l'en-tête `Accept-Version`.** L'annuaire rend les identifiants sous une forme qui dépend de la version demandée, à la même adresse : en `oots-cs:v2.0`, celle que `CommonServicesQuery` pose d'abord sur chaque appel ([repli en 1.2](versions_tdd.md#la-version-de-linterface-des-annuaires)), ils portent le segment d'environnement (`https://sr.acc.oots.tech.ec.europa.eu/…`) ; en `oots-cs:v1.0`, et **sans en-tête**, ils ne le portent pas. Un `curl` nu lit donc la v1 et fait conclure à tort que le dépôt écrit la mauvaise forme.

```sh
curl -sG 'https://query.cs.acc.oots.tech.ec.europa.eu/eb/rest/search' \
  -H 'Accept: application/x-ebrs+xml' -H 'Accept-Version: oots-cs:v2.0' \
  --data-urlencode 'queryId=urn:fdc:oots:eb:ebxml-regrep:queries:requirements-by-procedure-and-jurisdiction' \
  --data-urlencode 'procedure-id=00' --data-urlencode 'country-code=FR'
```

### Ce que cela coûte

La CI gagne une **dépendance sortante** : `e2e.yml` ne demandait jusqu'ici rien à l'extérieur hors ses images. Chaque exécution dépend désormais de la disponibilité de l'acceptation, de la validité de la chaîne ci-dessus, et de ce que personne n'a édité l'entrée française entre-temps. C'est un coût assumé — sans lui, la découverte DNS et la conformité des vraies réponses ne seraient éprouvées nulle part —, mais un rouge d'origine extérieure doit se diagnostiquer et non s'ignorer : le tableau « En cas d'échec » ci-dessous dit lequel est lequel.

> [!NOTE]
> L'Evidence Broker rend **deux** exigences pour `00` / FR, conjonctives ([3.2.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932958)) et dans un ordre que rien ne fixe. Relevé le 2026-10-15 : `ffffffff-ffff-ffff-ffff-ffffffffffff` (« (TEST) Test Requirement 2 ») publie une seule liste, `829a5d21-e6cf-4ed0-8c0f-9deedd031d00`, au seul type `https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/869a6748-bfc5-4de6-a0b4-ec0420f6b6a4` (« FR - Test Evidence Type ») ; `00000000-0000-0000-0000-000000000000` (« (TEST) Test Requirement ») en publie cinq (`Accept-Version: oots-cs:v2.0`, relevé du 2026-11-12, la dernière publiée le 2026-11-23 par [OOTS-310](https://linear.app/pole-api/issue/OOTS-310)) : `86e903e8-afa6-4aef-89eb-a196d03f92e5` au type `…/FR/9bc466ca-d785-4b20-a5e2-0da1c0b9e931` (« FR - Test Evidence Type for abroad »), `73ba2347-78d1-480b-8ae2-7b57f107e6f8` au type `…/FR/0a4cf159-133d-4ca7-91a7-749f9a1cc3e3` (« FR - Test Evidence Type not held »), `e4c38d83-4cb8-4038-9053-ac44eb9478d9` au type `…/FR/11cb64a4-6134-4b0e-aa6b-4a90250924ab` (« FR - Test without evidence match (TC18) »), `5b957850-7e75-476f-b633-d36c94e8cfcc` (« FR - Compound test evidence »), la combinaison de `…/FR/869a6748-…` et `…/FR/9bc466ca-…`, et `f7e6a4a8-1836-4712-9e70-a9bab7c68326` au type `…/FR/dc8598fb-b315-41a5-8002-77c4a34e61a9` (« FR - Test with preview, without reauthentication »). Le Data Service Directory sert ces types sur `AP_FR_01`, qui annonce `oots-edm:v1.2` et `oots-edm:v2.0`, en `application/pdf` — « FR - Test Evidence Type not held » sous le service `f18ea00e-6b1e-40bc-aa33-65ebdbcfd513`, « FR - Test without evidence match (TC18) » sous le service `452609b2-efef-484d-bbaf-a1ea11ab6257`, « FR - Test with preview, without reauthentication » sous le service `f482a2d9-7372-4944-8893-d10168bf23d8`, tous trois portés par « FR - Test Evidence Provider ». La France sert d'un justificatif « FR - Test Evidence Type », « FR - Test Evidence Type for abroad » et « FR - Test with preview, without reauthentication » — sans ré-authentifier l'usager pour ce dernier —, répond « FR - Test without evidence match (TC18) » sans justificatif — une liste vide, après que l'usager a lu sur l'espace de prévisualisation qu'aucun document ne lui correspond, ou aussitôt si la requête ne permet pas la prévisualisation — et refuse « FR - Test Evidence Type not held » `EDM:ERR:0004`, n'en détenant aucun. Le faux requêteur nomme donc `ffffffff-…` en `idExigence`, et la démarche de démonstration en demande la carte : le type demandé ne dépend pas de l'ordre des exigences. Que cette exigence cesse de publier un type français, et la requête est refusée en `422`.

## Configuration attendue

Le test vérifie ces points avant de commencer et échoue sur un message explicite si l'un manque :

| Variable | Valeur attendue |
| --- | --- |
| `AVEC_REQUETE_PIECE_JUSTIFICATIVE` | `true`, sinon l'API répond `501` |
| `DONNEES_REQUETEURS` | déclare le requêteur `00000000000002`, dont l'URL fixe aussi le port d'écoute du faux requêteur |
| `URL_FAUX_FRANCE_CONNECT` | l'adresse à laquelle le faux FranceConnect+ répond, de la forme `<schéma>://<hôte>[:<port>]/api/v2` ; c'est son *issuer*, celle dont il compose chaque endpoint de sa découverte, et celle que la démarche appelle. Le port qu'il **écoute** est `PORT_FAUX_FRANCE_CONNECT` quand la composition le lui passe, et celui de cette adresse sinon — les deux ne diffèrent que derrière un frontal qui termine TLS. Laissée vide, le service refuse de démarrer et les scénarios d'identification échouent |
| `IDENTIFIANT_CLIENT_FAUX_FRANCE_CONNECT`, `SECRET_CLIENT_FAUX_FRANCE_CONNECT` | les deux constantes que le faux déclare pour la démarche |
| `URL_VRAI_FRANCE_CONNECT`, `IDENTIFIANT_CLIENT_VRAI_FRANCE_CONNECT`, `SECRET_CLIENT_VRAI_FRANCE_CONNECT` | **vides** : le bac à sable exige un domaine déclaré, que ni la pile locale ni l'intégration continue n'ont |
| `URL_PROCONNECT`, `IDENTIFIANT_CLIENT_PROCONNECT`, `SECRET_CLIENT_PROCONNECT` | **vides**, comme `.env.oots.template` les écrit : la console s'ouvre sans ProConnect ; `DOMAINES_AGENTS_PROCONNECT` à `numerique.gouv.fr` |
| `URL_BASE_EVIDENCE_BROKER`, `URL_BASE_DATA_SERVICE_DIRECTORY` | **vides**, faute de quoi elles remplacent la découverte DNS |
| `CERTIFICATS_SERVICES_COMMUNS` | `config/certificats/services_communs_acc.pem`, la racine de la Commission pour l'acceptation ; les réponses d'une instance qu'un État membre tient se vérifient contre les certificats que `CommonServicesInstance` déclare pour elle |
| `ENVIRONNEMENT_SERVICES_COMMUNS`, `PAYS_SERVICES_COMMUNS` | `acc` et `FR` : les deux segments du nom NAPTR à résoudre pour une requête qui ne nomme pas de pays ; une requête qui en nomme un résout celui de ce pays |
| `URL_API_PARTICULIER`, `JETON_API_PARTICULIER`, `SIRET_DESTINATAIRE_API_PARTICULIER` | les valeurs de `.env.oots.template` : le bac à sable d'API Particulier et son jeton public, que les scénarios du statut étudiant joignent pour de bon — la pile doit sortir sur Internet ([README](../README.md)) |

> [!NOTE]
> **La France sert sur le type demandé, et non sur la démarche** (`EvidenceProvision::ChooseAnswer`, `ServedEvidenceType`) : elle déclare six types et en sert cinq : une requête pour « FR - Test Evidence Type », « FR - Test Evidence Type for abroad » ou « FR - Test with preview, without reauthentication » reçoit le justificatif de démonstration sous n'importe quelle démarche, sauf `R1`, toujours différée ; une requête pour « FR - Student status (MESRI) » reçoit le statut étudiant que le bac à sable d'API Particulier rend pour l'identité de la requête — en `application/json` si elle demande le JSON, en attestation `application/pdf` si elle ne demande que le PDF —, ou une liste vide s'il ne la connaît pas ; une requête pour « FR - Test without evidence match (TC18) » reçoit une réponse de succès à liste vide, aucun document ne correspondant à personne — au second échange, une fois que l'usager reconnu a lu sur l'espace de prévisualisation qu'aucun ne lui correspond, et au premier si la requête ne permet pas la prévisualisation ; tout autre type — « FR - Test Evidence Type not held », ou celui d'un autre État membre — reçoit `EDM:ERR:0004` (`ObjectNotFoundException`), ce qui est le comportement attendu tant qu'aucun fournisseur n'est branché pour ce type.
>
> Ce refus se joue des deux côtés. En requêteur, la démarche de démonstration demande « FR - Test Evidence Type not held », que les annuaires de l'acceptation publient pour la France sous « (TEST) Test Requirement » sans qu'elle le serve, et reçoit l'erreur dans [`demande_de_justificatif_par_la_demarche.feature`](../features/demande_de_justificatif_par_la_demarche.feature) ; en fournisseur, un faux correspondant demande un type allemand.

## En cas d'échec

| Symptôme | Piste |
| --- | --- |
| `501 Not Implemented Yet!` | `AVEC_REQUETE_PIECE_JUSTIFICATIVE` ne vaut pas `true` |
| « `URL_BASE_…` est renseignée » au démarrage du scénario | un `.env.oots` antérieur au retrait du double nomme encore le faux annuaire : vider les deux variables |
| `502` avec « Annuaire injoignable » | l'acceptation ne répond pas, ou le HTTPS sortant et la résolution NAPTR sont filtrés sur le réseau qui joue le test |
| `500` avec « Truststore des annuaires illisible » | `CERTIFICATS_SERVICES_COMMUNS` ne désigne pas `config/certificats/services_communs_acc.pem` |
| `500`, signature refusée | la chaîne `EC-OOTS-CS-ACC` → `CommisSign - 2 test` → racine a été renouvelée : reprendre `config/certificats/services_communs_acc.pem` |
| `422` avec `EB:ERR:0001` à l'étape des types | l'exigence `ffffffff-…` (« (TEST) Test Requirement 2 »), que le faux requêteur nomme sous `00`, ne publie plus de type français. Vérifier l'entrée française de l'Evidence Broker |
| `422` avec `DSD:ERR:0001` | l'entrée française du Data Service Directory a été éditée ou retirée |
| L'application sert une réponse d'annuaire périmée | le cache dure `DUREE_CACHE_SERVICES_COMMUNS` dans le processus du serveur : `docker compose restart web` |
| `422 Le bénéficiaire doit être renseigné` | le paramètre `beneficiaire` n'est pas passé — le contrôle a lieu avant tout appel à Domibus |
| `422` sur le jeton | le faux requêteur n'est pas joignable depuis le conteneur `web` : le test tourne-t-il bien dans le conteneur ? |
| `Toujours pas vrai après 90 s`, les deux scénarios | Le service `worker` ne tourne pas — `docker compose ps`. L'exécution des travaux est `:external` : sans lui, ni la notification ni le ramassage périodique n'aboutissent, et les deux scénarios expirent après un 202 immédiat |
| `Toujours pas vrai après 90 s`, un seul scénario | La réponse n'est pas revenue. Chercher `No rules found for properties` dans `logs/domibus-error.log` : la règle de notification ne s'applique pas. Sinon, PMode chargé ? certificats valides ? |
| La passerelle reçoit `403` de notre route | Ce n'est pas l'authentification : c'est le contrôle d'hôte de Rails, qui refuse le nom de service `web`. Voir `config.hosts` |
| `504` alors que le journal des messages montre un `ACKNOWLEDGED` **et** un `RECEIVED` | l'échange AS4 a abouti, mais le message entrant est parti à un autre plugin : vérifier que son `pluginType` vaut bien `backendWSPlugin` |
| `Unknown column 'PROCESSING_DETAIL' in 'field list'` | la base ne vient pas de l'image MySQL du même tag que Domibus — voir [versions_domibus.md](versions_domibus.md) |
| Un message jamais acquitté, sans erreur explicite | les alias du keystore et du truststore ne sont pas le nom de la partie — `scripts/ci/diagnose_domibus.sh` les affiche |
| `SEND_FAILURE` et un statut `BROKEN` **après un redémarrage** de la passerelle, alors que tout fonctionnait avant | le `MOT_DE_PASSE_KEYSTORE_TRUSTSTORE` du `.env` et celui passé aux scripts divergent. Tant que la passerelle tourne, elle se sert du keystore et du truststore téléversés ; au redémarrage elle les relit depuis le disque avec le mot de passe du `.env`, et ne les ouvre plus |
| `500` avec `Point d'accès inexistant : AP_FR_01` | le PMode n'est pas chargé, ou les identifiants du Plugin User ne correspondent pas |
| « Le faux FranceConnect+ n'a pas répondu sur … » au démarrage du run | le service `fake-france-connect` n'est pas monté — `docker compose logs fake-france-connect` dit pourquoi —, ou le run a tenté d'en démarrer un à lui et le port était déjà pris |
| Les scénarios d'identification échouent tous sur le premier `Étant donné` | `URL_FAUX_FRANCE_CONNECT` n'est pas renseignée dans le `.env.oots` du conteneur `web` |
| La zone de la démarche attend puis abandonne, sans rien dans les journaux de l'application | la passerelle a été configurée sur un autre port que celui que `web` écoute : elle pousse ses notifications sur `web:<PORT_OOTS_FRANCE>`, et rien n'écoute en face. `scripts/ci/diagnose_domibus.sh` signale l'écart ; le remède est dans [domibus_context.md](domibus_context.md#comment-oots-france-utilise-domibus) |
| Un `500` du faux portant « n'est pas géré par le gem jwe » | la clé publiée par `/demo/franceconnect/cles_publiques` déclare `ECDH-ES` : engendrer une clé `RSA-OAEP-256`, comme le fait `scripts/ci/prepare_environment.sh` |

Les refus de Domibus se lisent dans `logs/domibus-error.log`, dont le seuil est `WARN` : ils y figurent sans le bruit de `catalina.out`. Comment suivre ces journaux et y faire apparaître les enveloppes SOAP échangées est décrit dans [domibus_context.md](domibus_context.md#lire-les-journaux).
