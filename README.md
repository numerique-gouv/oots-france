# OOTS-France

OOTS-France est la plate-forme française du [système européen OOTS](https://ec.europa.eu/digital-building-blocks/wikis/display/OOTS/OOTSHUB+Home), qui agit comme intermédiaire
- d'une part entre une institution consommatrice de pièces justificatives et la couche eDelivery, et
- d'autre part entre la couche eDelivery et une institution en mesure de fournir des pièces justificatives.

## Installer et lancer

Prérequis : [Git](https://git-scm.com/) et [Docker](https://www.docker.com/) avec [Compose v2](https://docs.docker.com/compose/releases/migrate/) — les scripts du dépôt appellent `docker compose`, et non l'ancien binaire `docker-compose`. Rien d'autre : ni Ruby, ni Java.

```sh
$ git clone https://github.com/numerique-gouv/oots-france.git && cd oots-france
$ make setup   # une fois
$ make up      # à chaque fois
```

`make` seul liste tous les raccourcis. Les deux qui font tourner la pile :

| Commande | Ce qu'elle lance |
| --- | --- |
| `make up` | L'application : `web` répond aux requêtes, `worker` traite ce que la passerelle notifie, `fake-france-connect` imite FranceConnect+ et la passerelle eIDAS pour la [démarche de démonstration](docs/espace_administration.md#la-démarche-de-démonstration). **Les deux premiers sont nécessaires** : sans le worker, une demande reste indéfiniment en attente. `make database` prépare d'abord la base de développement. `docker compose` démarre ensuite, par dépendance, la base de la passerelle (MySQL) et la passerelle. Un déploiement lance en plus `nginx`, qui ne démarre pas le faux par dépendance |
| `make domibus` | Lance la passerelle seule, puis attend que sa console réponde. Pratique pour la reconfigurer ou l'observer sans lancer l'application |

`make down` arrête tout en conservant les volumes.

Une fois `make up` lancé, l'application écoute sur `http://localhost:<PORT_OOTS_FRANCE>` (3000 par défaut), la console Domibus sur `http://localhost:<PORT_DOMIBUS>/domibus` (8180 par défaut, en `admin` / `123456`) et le faux FranceConnect+ sur `http://localhost:<PORT_FAKE_FRANCE_CONNECT>/api/v2` (3100 par défaut). L'espace d'administration, qui suit l'état des échanges et les jobs de fond, est sur `/admin`, derrière une connexion par ProConnect, qu'un poste de développement contourne par « *Se connecter sans ProConnect (Dev)* » (détails dans [docs/espace_administration.md](docs/espace_administration.md#y-accéder-en-local)). Pour vérifier que le serveur répond :

```sh
$ curl -X POST http://localhost:3000/api/v1/evidence_requests -H 'Content-Type: application/json' -d '{}'
{"code":"invalid_token","error":"Le jeton doit être envoyé dans l'en-tête Authorization: Bearer."}
```

> [!NOTE]
> **`PORT_OOTS_FRANCE` est le port d'écoute autant que le port publié** : `web` écoute sur ce port dans son conteneur, et la même adresse `http://localhost:<PORT_OOTS_FRANCE>` fonctionne donc depuis un navigateur de la machine et depuis le réseau docker. La démarche de démonstration peut ainsi appeler son propre contrat sans écrire deux fois la même adresse, et `nginx` mandate ce même port en production.

> [!NOTE]
> Ce `401` s'affiche que Domibus tourne ou non : il indique seulement que le serveur écoute. Pour tester réellement la chaîne eDelivery, voir [docs/test_e2e.md](docs/test_e2e.md).

### Ce que `make setup` fait

Comptez plusieurs minutes la première fois, surtout pour déployer la webapp Domibus et télécharger ses images.

| Étape | Ce qu'elle crée |
| --- | --- |
| Environnement | `.env` et `.env.oots`, copiés de leurs templates, qui donnent pour chaque variable la valeur d'un poste de développement, et quatre clés générées à la volée. Une configuration déjà présente est conservée telle quelle |
| Bases | MySQL, celle de Domibus, créée à son premier démarrage ; PostgreSQL, qui contient l'état des échanges, le [journal des échanges](docs/journal_des_echanges.md) et la file des jobs, avec son schéma et le rôle applicatif restreint décrit plus bas |
| Passerelle | Domibus, avec ses propres certificats, le PMode d'exemple, un compte d'accès à son API, et le redémarrage qui active ses notifications |

Le script ([`scripts/setup.sh`](scripts/setup.sh)) peut être relancé : il reprend ce qui manque. Il reproduit ce que [`.github/workflows/e2e.yml`](.github/workflows/e2e.yml) fait sur un runner, et les deux doivent rester en phase.

Si un `.env*` existe déjà, relancer la commande ne le complète pas : ajoutez vous-même les variables qui manquent. Une variable ajoutée à un template depuis l'installation manque donc sans que rien ne le signale. `make check-env` ([`scripts/check_environment.sh`](scripts/check_environment.sh)) compare chaque fichier présent aux variables que son template déclare et liste celles qui manquent, puis, en avertissement, celles que le fichier contient et que son template ne déclare plus, sans rien modifier. `make setup` l'utilise dans les deux cas : directement sur une installation déjà faite, et par `prepare_environment.sh` sur une installation neuve.

> [!WARNING]
> `make setup` écrit une configuration de **développement** : certificats auto-signés, mots de passe publics (ils sont versionnés dans les templates), passerelle qui dialogue avec elle-même. N'utilisez rien de tout cela sur un environnement réel : installez un serveur avec `scripts/setup_server.sh`, qui génère ses propres secrets ; `make check-secrets` refuse les valeurs de développement restées en place. Voir [docs/deploiement.md](docs/deploiement.md).

Les noms des bases et de leurs comptes sont fixes, les mêmes sur tout déploiement : `oots_france` pour le propriétaire et la base de l'application (`oots_france_test` pour la suite), `domibus` pour la base de la passerelle et son compte. `docker-compose.yml` les passe aux images qui les créent, et une spec échoue si un autre fichier écrit un nom différent. Il ne reste à renseigner que le mot de passe du propriétaire de la base de l'application, une fois, dans `DATABASE_PASSWORD` de `.env` : l'image le lit pour créer le compte, l'application pour s'y connecter.

**Un volume créé avec une version majeure de PostgreSQL plus ancienne que celle de `docker-compose.yml` ne démarre plus** : l'image refuse de servir le cluster d'une autre version, et `make up`, `make database`, `make test` et `make setup` s'arrêtent avant de lancer `postgres`, en affichant la commande de montée de version. Pour garder vos données, lancez `make upgrade-postgres` : il exporte la base de développement, la charge dans un cluster neuf de la nouvelle version, dans le même volume, compare les lignes table par table, puis bascule. L'ancien cluster reste dans le volume, et la commande indique à la fin comment le supprimer. La base de test n'est pas reprise : `make database-test` la recrée. Sinon, repartez de zéro, avec une base recréée et chargée des seeds :

```sh
$ docker compose down
$ docker volume rm "$(basename "$PWD")_postgres_data"
$ make database
```

Sur un serveur, `make update` fait cette montée de version ; elle est décrite dans [docs/deploiement.md](docs/deploiement.md#monter-la-base-de-lapplication-dune-version-majeure-de-postgresql).

PostgreSQL a deux rôles. Le **propriétaire** des tables est créé par l'image : il exécute le DDL, et les tâches `db:*` comme la console Rails l'utilisent. `web` et `worker` se connectent avec le **rôle applicatif** (`*_APPLICATIF_BASE_DE_DONNEES`), et `rails db:privileges` lui refuse l'`UPDATE` sur le [journal des échanges](docs/journal_des_echanges.md) et sur ses [traces de lecture](docs/journal_des_echanges.md#le-relire), que rien ne doit pouvoir réécrire. Si ces deux variables restent vides, tout tourne avec le propriétaire.

### Les identifiants ProConnect du poste

On entre dans l'espace d'administration par ProConnect ([docs/espace_administration.md](docs/espace_administration.md#qui-peut-y-entrer)), et un poste de développement utilise le **ProConnect d'intégration**. Ses identifiants sont versionnés, chiffrés, dans `config/credentials/development.yml.enc`, qui ne contient rien d'autre :

```yaml
proconnect:
  issuer: https://fca.integ01.dev-agentconnect.fr/api/v2
  client_id: …
  client_secret: …
```

`Settings` ne lit ces identifiants qu'en environnement `development`, et chacun seulement si `.env.oots` laisse vide la variable correspondante (`PROCONNECT_ISSUER`, `PROCONNECT_CLIENT_ID`, `PROCONNECT_CLIENT_SECRET`) : une variable renseignée l'emporte. Le client d'intégration déclare les adresses de retour des ports 3000 à 3005 : un poste ou un worktree sur l'un d'eux n'a rien à déclarer.

La clé qui déchiffre ces identifiants n'est pas versionnée. Demandez-la à quelqu'un qui l'a, puis mettez-la au choix dans `config/credentials/development.key` (ignoré par git) ou dans la variable `RAILS_MASTER_KEY` avant de lancer la pile. Pour l'intégration, il ne reste qu'à écrire à la main `PROCONNECT_AGENT_DOMAINS=test.proconnect.gouv.fr` dans `.env.oots`, le domaine de ses identités de test. **Sans la clé, le poste fonctionne quand même** : les trois variables restent vides, la page de connexion indique qu'aucun ProConnect n'est déclaré, et le bouton « *Se connecter sans ProConnect (Dev)* », disponible en développement et en test seulement, ouvre l'espace.

```sh
$ docker compose exec web bin/rails credentials:edit --environment development   # éditer
$ docker compose exec web bin/rails credentials:show --environment development   # relire
```

> [!IMPORTANT]
> **Une clé déchiffre le fichier entier, pour quiconque la détient.** Pour couper l'accès à une personne qui l'a eue, générez une nouvelle clé, rechiffrez le fichier **et** renouvelez le `client_secret` sur l'[espace partenaires](https://partenaires.proconnect.gouv.fr/docs/fournisseur-service) de ProConnect : l'historique du dépôt contient l'ancien fichier, que l'ancienne clé ouvre toujours.

### Les annuaires centraux

L'application interroge les **Common Services réels** (l'Evidence Broker et le Data Service Directory), et non une copie locale. Trois variables les désignent, toutes écrites par `make setup` :

| Variable | Rôle |
| --- | --- |
| `COMMON_SERVICES_ENVIRONMENT` | `acc` ou `prod` : le segment du nom DNS qui désigne l'environnement, et le truststore qui vérifie la signature des réponses de l'instance de la Commission. Il y a un fichier par environnement, [`services_communs_acc.pem`](config/certificats/services_communs_acc.pem) et [`services_communs_prod.pem`](config/certificats/services_communs_prod.pem), parce que le CN de la racine d'acceptation se termine par « test » et qu'elle ne doit rien valider en production. L'instance qu'un État membre héberge lui-même est vérifiée avec les certificats que `CommonServicesInstance` déclare pour elle : [`services_communs_it_acc.pem`](config/certificats/services_communs_it_acc.pem) pour l'Italie en acceptation, [`services_communs_it_prod.pem`](config/certificats/services_communs_it_prod.pem) pour l'Italie en production |
| `EVIDENCE_BROKER_BASE_URL`, `DATA_SERVICE_DIRECTORY_BASE_URL` | l'adresse de chaque instance. **À laisser vides** : l'application trouve alors chaque instance par DNS (le [chapitre 3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) laisse chaque État membre publier la sienne). Ces variables ne servent qu'à un déploiement qu'aucun enregistrement DNS ne désigne, par exemple un cache mandataire |

> [!NOTE]
> La pile sort vers `query.cs.acc.oots.tech.ec.europa.eu` en HTTPS, et la découverte de l'instance demande une **résolution DNS de type NAPTR**. Un réseau qui filtre l'un ou l'autre fait échouer toute demande de justificatif, en `502`, l'annuaire étant alors injoignable plutôt que sans réponse. C'est vrai du test de bout en bout comme de l'installation locale : les deux interrogent l'acceptation. [`make discovery`](#contrôler-la-découverte-des-common-services-de-chaque-pays) indique si le résolveur de la machine rend ces enregistrements.

### Contrôler la découverte des Common Services de chaque pays

`make discovery` résout, sans que la pile tourne (ni base, ni passerelle), les enregistrements NAPTR de découverte de l'Evidence Broker (`eb`) et du Data Service Directory (`dsd`) de chacun des trente pays d'OOTS, en acceptation (`acc`) et en production (`prod`), selon le gabarit du [chapitre 3.4 § 3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) : les 120 résolutions que demande l'indicateur « *Common Services readiness* » de la Commission. Les pays sont ceux de `IdentifierScheme::OOTS_COUNTRIES`, la Grèce sous `el` ; `eu` est résolu en plus, en acceptation seulement, l'indicateur le demandant « *as this may be used for some testing services* ». Chaque nom est résolu au moment même par `CommonServicesInstance`, la résolution qui sert aux demandes de justificatifs (même enregistrement retenu, mêmes refus), sans passer par son cache ni par `EVIDENCE_BROKER_BASE_URL` ou `DATA_SERVICE_DIRECTORY_BASE_URL`.

Le tableau a une ligne par nom, avec l'une de ces cinq issues :

| Issue | Ce qu'elle signifie |
| --- | --- |
| Commission | l'enregistrement rend une adresse dont l'hôte est sous `ec.europa.eu` |
| instance nationale | il rend toute autre adresse : le pays héberge sa propre instance, ce que le [chapitre 3.4 § 2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) permet |
| absent | le DNS a répondu, sans enregistrement NAPTR terminal |
| erreur DNS | la résolution elle-même a échoué (délai dépassé, résolveur injoignable), avec l'erreur du résolveur |
| enregistrement refusé | l'application refuserait l'enregistrement trouvé : substitution illisible, ou adresse hors `https://` |

Un décompte par issue suit, celui des 120 noms des pays d'abord, celui des deux noms `eu` à part. La commande sort en erreur dès qu'une des 120 lignes n'est ni « Commission » ni « instance nationale », et dès qu'une ligne `eu` est en « erreur DNS » ou en « enregistrement refusé ». Une ligne `eu` « absent » est signalée en avertissement et ne fait pas échouer la commande : le chapitre 3.4 n'impose la publication d'aucun enregistrement `eu`. En cas d'erreur DNS, lisez l'erreur dans le tableau et relancez la commande.

> [!WARNING]
> **Un résolveur qui ne rend pas les enregistrements NAPTR fausse tout le tableau** : les 122 lignes sont alors « absent », aucune « Commission », et le code de sortie est non nul. C'est le cas d'une machine virtuelle [lima](https://lima-vm.io/) qui garde son résolveur par défaut. La commande passe par le résolveur du conteneur, donc de la machine, comme l'application. Avant de conclure à une panne de la Commission, lancez `resolvectl query -t NAPTR fr.eb.v1.cs.acc.oots.tech.ec.europa.eu` pour vérifier que ce résolveur rend l'enregistrement.

### API Particulier

La France sert le statut étudiant qu'elle lit chez [API Particulier](https://particulier.api.gouv.fr/catalogue/mesri/statut_etudiant) ([oots_context.md](docs/oots_context.md#côté-evidence-provider-un-autre-pays-demande-un-justificatif-à-la-france)). Deux variables la désignent, écrites par `make setup` avec les valeurs de son staging, le [bac à sable](https://particulier.api.gouv.fr/developpeurs) : c'est l'environnement qu'appellent un poste de développement, l'intégration continue et le serveur d'acceptation, et le seul où l'en-tête `X-Generate-Proof: pdf` renvoie l'attestation PDF : la production l'ignore tant qu'[apistration #671](https://github.com/datagouv/apistration/pull/671) n'est pas fusionnée. Le bac à sable ne connaît que les identités fictives de ses [cas de test](https://github.com/datagouv/apistration/tree/develop/mocks/payloads/api_particulier_v3_mesri_statut_etudiant_with_civility), que le faux FranceConnect+ reprend ([test_e2e.md](docs/test_e2e.md)) :

| Variable | Rôle |
| --- | --- |
| `API_PARTICULIER_URL` | son adresse : `https://staging.particulier.api.gouv.fr`, sur un poste comme sur le serveur d'acceptation |
| `API_PARTICULIER_TOKEN` | le jeton présenté en `Authorization: Bearer` : le jeton public du bac à sable, celui de [`mocks/tokens/default`](https://github.com/datagouv/apistration/tree/develop/mocks/tokens/default), que `make check-secrets` n'admet qu'à côté de l'adresse du bac à sable ; avec une autre adresse, celui que DataPass a délivré ([deploiement.md](docs/deploiement.md)) |

Le SIRET présenté en `recipient`, que l'endpoint vérifie, est celui de l'organisation habilitée, la DINUM : `13002526500013`, fixé par le code (`ApiParticulierClient::RECIPIENT`).

## Tests

```sh
$ make test        # rubocop puis rspec, en conteneur
$ make cucumber    # les scénarios Cucumber, navigateur compris
$ make e2e         # un échange OOTS réel à travers la passerelle
$ make schematron  # les messages produits, contre les règles des TDD
```

`make test` et `make cucumber` recréent d'abord la base de test depuis `db/schema.rb` (`make database-test`) : ils ne demandent que les fichiers `.env*`, que `make setup` écrit sur un clone neuf et que `scripts/worktree.sh` copie dans un worktree. `make test` remplace tous les systèmes externes par des doublures : il n'appelle jamais Domibus. `make e2e` teste la chaîne eDelivery réelle ; il demande que la pile soit démarrée (voir [docs/test_e2e.md](docs/test_e2e.md)).

`make cucumber` lance le profil Cucumber par défaut, le même que la CI. Les scénarios qui ont l'étiquette `@javascript` sont pilotés par un **Chromium sans tête**, installé dans l'image : rien à installer sur le poste, et `docker compose build web` suffit après un clone neuf ou une mise à jour du `Dockerfile`.

Hors conteneur, la commande est `bundle exec cucumber`, et elle demande alors un navigateur sur le `PATH`, sous l'un des sept noms que Ferrum essaie : `chrome`, `google-chrome`, `google-chrome-stable`, `google-chrome-beta`, `chromium`, `chromium-browser`, `google-chrome-unstable`. Sur Debian et Ubuntu, `sudo apt install chromium` suffit ; ailleurs, n'importe quel Chrome ou Chromium récent accessible sous l'un de ces noms.

Hors conteneur, la suite unitaire demande Ruby et une base joignable ; le service `postgres` en publie une sur le port `PORT_POSTGRES` de `.env` (5433, la valeur écrite par `make setup`) :

```sh
$ DATABASE_HOST=localhost DATABASE_PORT=5433 bundle exec rspec
```

### Validation des messages contre les règles des TDD

```sh
$ make schematron                          # les deux lignes : 2.0.1 puis 1.2.5
$ scripts/validate_schematron.sh 1.2.5     # une seule, ou une autre version publiée
$ VERBOSE=1 scripts/validate_schematron.sh  # détaille aussi les slots facultatifs absents
```

Le script fait produire un exemplaire de chaque message par le code du dépôt, **dans la version que vérifie l'étiquette demandée** (`oots-edm:v1.2` pour la 1.2.5, `oots-edm:v2.0` pour la 2.0.1), puis le confronte aux [règles Schematron officielles](https://code.europa.eu/oots/tdd/tdd_chapters/-/tree/master/OOTS-EDM/sch) publiées avec cette étiquette. La France écrit les deux lignes ([versions_tdd.md](docs/versions_tdd.md)), et un succès sur l'une ne garantit rien pour l'autre : `make schematron` les valide toutes les deux, et le workflow `schematron.yml` leur donne un job chacune. Il télécharge dans `.schematron/` (git-ignoré) les règles, [SchXslt](https://codeberg.org/SchXslt/schxslt) et [Saxon-HE](https://www.saxonica.com/), et utilise Java, via Docker si la machine n'en a pas.

> [!NOTE]
> Seul `make schematron` demande **Ruby sur la machine** : il fait produire les messages par `bundle exec rake oots:messages`, hors conteneur. `make setup`, `make up`, `make test` et `make e2e` n'ont besoin que de Docker.

Chaque message est validé sur deux plans : son corps RegRep contre les règles `EDM-REQ-*`, `EDM-RESP-*` et `EDM-ERR-*`, et son **entête ebMS** contre [`EDM-ebMS.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ebMS.sch). Cet entête est celui que le dépôt construit lui-même et transmet à Domibus dans le `soap:Header` du `submitRequest`. Les fichiers produits ont le suffixe `.header.xml`.

Le script sort en `0` si les messages sont conformes, en `2` si une règle est violée, et en `1` pour toute autre erreur, un téléchargement interrompu par exemple. En CI, le script est lancé jusqu'à trois fois tant qu'il sort en `1` ; un code `2` arrête tout de suite le job.

**Deux spécimens doivent être *refusés*.** Un lot entièrement conforme montre que le dépôt respecte les règles, mais pas qu'une règle donnée détecte réellement une erreur : l'expression rationnelle `Exchange::UUID` ne serait alors vérifiée que par elle-même. Un spécimen refusé n'est compté ✓ que si **exactement** les règles nommées le refusent : une règle attendue qui ne refuse pas, ou une règle de plus qui refuse, font échouer la validation comme n'importe quelle non-conformité.

- `malformedIdentifiers.header` contient deux identifiants qui ne sont pas des UUID. En 2.0.1, [`R-EDM-ebMS-017`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ebMS.sch) et `R-EDM-ebMS-037` le refusent ; en 1.2.5, `-017` seule, l'`ExchangeId` n'y étant pas une propriété d'entête. Le refus que `EvidenceProvision::RejectMalformedIdentifiers` oppose à une requête aux identifiants malformés est ainsi vérifié contre un artefact publié.
- `earlierVersion.header` est l'entête de la ligne 1.2, confronté à dessein aux règles de la 2.0.1, qui le refusent par `R-EDM-ebMS-018` **et** `R-EDM-ebMS-019`. La seconde change de contexte entre les deux étiquettes : ancrée sur `eb:Property` en 1.2.5, elle l'est sur `eb:MessageProperties` en 2.0.1, où elle compte chacun des quatre noms une fois. Ce spécimen n'est produit que dans le lot 2.0.

#### La validation croisée

Un message conforme seul peut contredire celui auquel il répond, ou son propre entête : une réponse qui annonce un autre fournisseur que celui que la requête nomme passe `EDM-RESP-*` sans erreur. Les [règles de validation croisée](https://code.europa.eu/oots/tdd/tdd_chapters/-/tree/2.0.1/OOTS-EDM/crossvalidation/sch) publiées avec chaque étiquette vérifient ensemble deux messages d'un même échange. Le script en applique dix, sur chaque ligne, en présentant chaque paire dans la forme que leurs `sch:let` lisent ([`crossvalidation/README.md`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/crossvalidation/README.md) §2.3) : une racine `Documents` sans espace de noms, et un `Document name="…"` par message, dont l'enfant est la racine RegRep ou l'élément `eb:Messaging`. [`scripts/pair_messages.py`](scripts/pair_messages.py) les assemble, et le document comme son rapport restent sous `.schematron/<étiquette>/messages/paires/`.

| Jeu de règles | Ce qui y est confronté |
| --- | --- |
| `ebMS_EDM-REQ`, `ebMS_EDM-RESP`, `ebMS_EDM-ERR` | Chaque corps que la France émet et que le script attend conforme, face à son propre entête (requêtes, réponses de justificatif, réponses d'erreur) ; et chaque message de correspondant, face à son entête |
| `EDM-REQ_EDM-RESP`, `ebMS-REQ_ebMS-RESP` | La requête d'un correspondant, et ce que la France y répond : la réponse avec justificatif, la liste vide, la réponse annoncée pour plus tard ; corps contre corps, entête contre entête |
| `EDM-REQ_EDM-ERR` | La même requête, et chaque réponse d'erreur de la France qui contient un `requestId` : objet introuvable, requête invalide, capacité non prise en charge, délai dépassé, prévisualisation requise |
| `EDM-REQ1_EDM-REQ2`, `ebMS-REQ1_ebMS-REQ2` | La première et la seconde requête que la France émet pour une même prévisualisation |
| `EDM-ERR_EDM-REQ2`, `ebMS-ERR_ebMS-REQ2` | L'erreur `PreviewRequired` d'un correspondant, et la seconde requête que la France émet d'après elle |

Les réponses de la France y sont produites **par le code de la production** (`AnswerBuilder`, que `EvidenceProvision::ChooseAnswer` appelle), à partir de la requête du correspondant lue par `RetrievedMessageParser`. La seconde requête est produite d'après l'erreur du correspondant, dont elle reprend l'adresse de prévisualisation, la conversation et l'échange. Les messages du correspondant, eux, sont figés sous [`spec/fixtures/correspondent/`](spec/fixtures/README.md), une version par ligne : produits par les builders qu'ils servent à vérifier, ils en auraient les défauts. Ils sont d'abord validés, seuls et contre leur entête, par les règles d'un message de leur nature, pour qu'une paire n'attribue jamais à la France une infraction qu'ils ont eux-mêmes commise. La requête du correspondant nomme un fournisseur français **autre** que celui de la configuration : chaque validation réussie montre ainsi que la réponse annonce le fournisseur que la requête nomme.

Une paire échoue quand elle enfreint une règle `FATAL`, et le script sort alors en `2` ; une règle `WARNING` ou `CAUTION` enfreinte ne s'affiche qu'avec `VERBOSE=1`. Aucune paire n'est aujourd'hui attendue refusée.

L'entête de toute réponse de la France recopie celui de la requête, inversé : son `finalRecipient` est l'`originalSender` de la requête, son `originalSender` le `finalRecipient` de la requête, valeur et `type`, sans rien lire des corps ([4.7 §2.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931), `R-ebMS_ebMS-05` à `-08`). C'est une décision du 2026-11-26, qui applique une consigne de la Commission ([OOTS-329](https://linear.app/pole-api/issue/OOTS-329)) : quand l'entête et le corps de la requête nomment des parties différentes (un requêteur dont l'entête nomme sa plateforme intermédiaire), aucune réponse ne peut satisfaire à la fois les règles qui la lient à l'entête de la requête et celles qui lient son entête à son propre corps, et la Commission tranche pour l'entête.

> [!IMPORTANT]
> Ne « corrigez » pas les règles du tableau ci-dessous quand la validation les signale sur une réponse à une requête dont l'entête et le corps divergent : ces infractions sont voulues.

| Divergence de la requête | Règles enfreintes par la réponse |
| --- | --- |
| Son `originalSender` n'est pas son agent `ER` | `R-ebMS_EDM-RESP-03` et `-04` (`FATAL`) sur une réponse de justificatif, `R-ebMS_EDM-ERR-03` et `-04` (`FATAL`) sur une réponse d'erreur ([`ebMS_EDM-RESP.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/crossvalidation/sch/ebMS_EDM-RESP.sch), [`ebMS_EDM-ERR.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/crossvalidation/sch/ebMS_EDM-ERR.sch)) |
| Son `finalRecipient` n'est pas le fournisseur de son slot `EvidenceProvider` | `R-ebMS_EDM-RESP-01` et `-02` (`FATAL`) sur une réponse de justificatif |
| Son `finalRecipient` n'est pas le fournisseur de la configuration | `R-ebMS_EDM-ERR-01` et `-02` (`CAUTION`) sur une réponse d'erreur, dont l'`ErrorProvider` reste le fournisseur de la configuration |

La requête du correspondant que le script confronte nomme les mêmes parties dans son entête et dans son corps : aucune de ces règles `FATAL` n'y est signalée. La suite RSpec vérifie l'inversion sur une requête qui diverge.

Ce que le script ne confronte pas :

- les sept jeux qui confrontent un message à une réponse d'annuaire (`DSD-ERR_DSD-RESP`, `DSD-RESP_EDM-REQ`, `DSD-RESP_ebMS-REQ`, `EB-EVI_DSD-ERR005`, `EB-EVI_DSD-RESP`, `EB-EVI_EDM-REQ`, `EB-REQ_EB-EVI`) : il ne produit aucune réponse d'annuaire, et seul le [validateur en ligne](docs/testing_services.md) les applique ;
- une requête de la France à ce qu'un correspondant lui répond, hors l'erreur `PreviewRequired` qui la précède : ces paires vérifient le message du correspondant ;
- la réponse d'erreur sans `requestId` à une requête, que `R-EDM-REQ_EDM-ERR-01` n'admet que si la requête n'en a pas non plus ; et l'entête d'une erreur face à celui de la requête refusée, qu'aucun jeu ne couvre ;
- les messages réellement échangés : le journal des échanges n'est pas lu.

> [!NOTE]
> C'est une validation autonome : elle ne dépend d'aucun autre État membre, à la différence des [Testing Services](https://ec.europa.eu/digital-building-blocks/sites/spaces/OOTS/pages/787775546/Testing+Services) de la Commission, qui restent la référence avant toute interopérabilité réelle.

Le workflow `schematron.yml` la lance à chaque PR. C'est la seule vérification automatique de la conformité des messages : la suite unitaire ne vérifie que la présence des slots.

## Reconfigurer la passerelle

### Configurer Domibus en une commande

`make setup` appelle ce script, qu'on peut aussi lancer seul, sur une passerelle repartie de zéro ou sur une passerelle en service pour y appliquer ce que le dépôt a changé. Il configure ce dont une passerelle neuve a besoin : un compte d'accès pour l'API REST (« Plugin User »), ses propres certificats, un PMode, et la configuration de la notification vers l'application.

```sh
$ scripts/configure_domibus.sh                # tout
$ scripts/configure_domibus.sh notification   # ws-plugin.properties seul, sans appeler la console
```

Lancez-le depuis la racine de la pile à configurer. Il lit dans ses `.env` et `.env.oots` les variables que vous ne lui passez pas : `PORT_OOTS_FRANCE` et `KEYSTORE_TRUSTSTORE_PASSWORD` dans le premier, `DOMIBUS_PASSWORD`, `GATEWAY_NOTIFICATION_PASSWORD` et `DOMIBUS_SENDER_ID` dans le second, `PORT_DOMIBUS` dans le premier aussi, `8180` par défaut. Une variable passée à la commande l'emporte sur le fichier ; si une variable manque dans les deux, le script s'arrête avant de modifier la passerelle et nomme le fichier à compléter.

Ces valeurs doivent être celles de la pile en marche, d'où cette lecture. Le Plugin User, `oots_ci`, est le compte que l'application présentera à la passerelle. Les identifiants de la notification, `domibus_push` et son mot de passe, sont ceux que l'application vérifie à chaque appel : le code fixe les deux noms, seuls leurs mots de passe sont à renseigner, et au moindre écart chaque échange reste « en cours » sans erreur visible. `PORT_OOTS_FRANCE` sert à composer l'adresse de ces appels, et `KEYSTORE_TRUSTSTORE_PASSWORD` est le mot de passe avec lequel la passerelle rouvre ses stores à chaque démarrage. La notification seule n'utilise que les deux variables qu'elle écrit, `PORT_OOTS_FRANCE` et `GATEWAY_NOTIFICATION_PASSWORD`.

Il peut être relancé, et conserve ce que la passerelle a déjà :

- **le PMode** : sans `PMODE_FILE`, celui de la passerelle est conservé s'il déclare notre point d'accès, `DOMIBUS_SENDER_ID` de `.env.oots`, et le PMode d'exemple `exemples/configuration_PMode_Domibus.xml` n'est chargé que sur une passerelle qui n'a pas de tel PMode (l'image démarre avec son propre PMode, qui ne le déclare pas). Si la passerelle ne sait pas renvoyer son PMode, le script s'arrête. `PMODE_FILE=<fichier>` en charge un, l'exemple compris ;
- **le keystore et le truststore** : sans `KEYSTORE_TRUSTSTORE_DIR`, ils sont conservés dès que le keystore contient la clé de ce point d'accès, et générés sinon par `scripts/generate_certificates.sh`, qui ne connaît que `AP_FR_01` : un autre nom demande ses propres stores, voir [docs/domibus_context.md](docs/domibus_context.md#concepts-clés). Si la passerelle ne sait pas lister son keystore, le script s'arrête plutôt que de l'écraser, sauf s'il est certain qu'aucun fichier n'existe là où `docker-compose.yml` lui dit de le chercher. `KEYSTORE_TRUSTSTORE_DIR=<répertoire>` téléverse les deux stores qu'il contient ;
- **le Plugin User** n'est créé que s'il manque ;
- **les filtres de message** ne sont réécrits que si `backendWSPlugin` n'est pas en tête : l'image installe aussi le plugin REST, qui prendrait sinon les messages entrants ;
- **la notification** est réécrite à chaque passage, sans empiler de bloc dans `ws-plugin.properties`.

> [!IMPORTANT]
> **Redémarrez la passerelle après ce script.** L'API ne permet pas de modifier les règles de notification (`wsplugin.push.rules`) : elles sont dans le fichier de propriétés du plugin, que le script écrit, et ne sont prises en compte qu'au redémarrage.
>
> ```sh
> $ docker compose restart domibus && scripts/ci/wait_for_domibus.sh
> ```

Le script s'authentifie sur la console en `admin`/`123456`, identifiants par défaut de l'image. Si le mot de passe de la passerelle a déjà été changé (ce que recommande [Sécuriser les comptes d'administration](docs/configurer_domibus_via_l_interface.md#sécuriser-les-comptes-dadministration)), passez les identifiants au script par `DOMIBUS_ADMIN` et `DOMIBUS_ADMIN_PASSWORD`.

Pour faire les mêmes réglages à la main dans la console, voir [docs/configurer_domibus_via_l_interface.md](docs/configurer_domibus_via_l_interface.md). [docs/domibus_context.md](docs/domibus_context.md#spécificités-de-linstallation-locale) explique ce que devient le répertoire `./domibus`, comment lire les journaux de la passerelle et quels réglages survivent à une table rase.

## Sur un serveur

[docs/deploiement.md](docs/deploiement.md) explique comment installer la même composition sur un serveur de test ou de démonstration : le gabarit de la machine, l'ordre des opérations et ce qui les rend irréversibles, le frontal HTTPS, ce qu'il faut cacher, comment mettre à jour. Par rapport à un poste de développement, remplissez les fichiers d'environnement **avant** `make setup`, et lancez `make assets`, qui compile ce que la production ne sert pas à la volée.

## Documentation

- [docs/oots_context.md](docs/oots_context.md) — contexte du projet OOTS : l'écosystème européen, les spécifications, ce que couvre ce dépôt et la cartographie du code. **À lire en premier** pour comprendre le projet.
- [docs/glossaire.md](docs/glossaire.md) — tous les sigles et termes du domaine, une phrase chacun : DSD, EDM, ebMS3, requêteur, bouchon… **Aucun autre fichier ne définit le vocabulaire.**
- [docs/reste_à_faire.md](docs/reste_à_faire.md) — ce qui sépare le dépôt d'une conformité complète aux TDD, chapitre par chapitre, avec le projet Linear qui suit chaque manque.
- [docs/domibus_context.md](docs/domibus_context.md) — contexte de l'application Domibus (point d'accès eDelivery) : concepts, usage par OOTS-France, installation locale et pièges connus.
- [docs/eidas_context.md](docs/eidas_context.md) — d'où vient l'identité de l'usager : ce que les TDD attendent de l'authentification eIDAS, et FranceConnect+, seule voie vers le nœud eIDAS français : habilitation, adresses à déclarer, protocole, bac à sable.
- [docs/journal_des_echanges.md](docs/journal_des_echanges.md) — le journal que l'article 17 impose de conserver douze mois : ce qu'il consigne, comment ses données personnelles sont protégées, comment le relire.
- [docs/deploiement.md](docs/deploiement.md) — installer la composition sur un serveur : gabarit de la machine, ordre des opérations, frontal HTTPS, ce qu'il faut cacher et sauvegarder, mise à jour.
- [docs/test_e2e.md](docs/test_e2e.md) — comment lancer un échange OOTS complet en local, à travers Domibus.
- [docs/configurer_domibus_via_l_interface.md](docs/configurer_domibus_via_l_interface.md) — configurer la passerelle étape par étape dans sa console, quand le script ne convient pas.
- [docs/versions_domibus.md](docs/versions_domibus.md) — version de Domibus utilisée, ce qu'elle coûte et ce qu'apporterait une mise à jour.
- [docs/versions_tdd.md](docs/versions_tdd.md) — versionnement des spécifications OOTS (TDD), négociation de version entre États membres et version à viser pour la reprise du développement.
- [docs/securite_transport.md](docs/securite_transport.md) — le profil TLS employé pour interroger les annuaires centraux, confronté exigence par exigence au chapitre 3.7 des TDD : versions, suites, groupes d'échange de clés, TLS mutuel, charge imposée aux annuaires, DNSSEC.
- [docs/carte_des_tdd.md](docs/carte_des_tdd.md) — carte de navigation dans les TDD : quel chapitre répond à quelle question, où sont les schémas et listes de codes, quelles valeurs sont figées.
- [docs/espace_administration.md](docs/espace_administration.md) — l'espace `/admin` : ce qu'il montre du suivi des échanges et des jobs, ce qu'il ne montre délibérément pas, et ProConnect, par lequel on y entre.
- [CLAUDE.md](CLAUDE.md) — consignes spécifiques aux agents LLM (conventions, commandes, travail en parallèle par worktrees).
