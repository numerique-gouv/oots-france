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
| `make up` | L'application : `web` répond aux requêtes, `worker` traite ce que la passerelle notifie, `fake-france-connect` joue FranceConnect+ et la passerelle eIDAS pour la [démarche de démonstration](docs/espace_administration.md#la-démarche-de-démonstration). **Les deux premiers sont nécessaires** — sans le worker, une demande reste indéfiniment en attente. La base de développement est d'abord préparée par `make database`. La base de la passerelle (MySQL) et la passerelle suivent, `docker compose` les tirant par dépendance. Un déploiement, lui, lance `nginx`, qui ne tire pas le faux |
| `make domibus` | La passerelle seule, puis attend que sa console réponde. De quoi la reconfigurer ou l'observer sans monter l'application |

`make down` arrête tout en conservant les volumes.

Une fois `make up` lancé, l'application écoute sur `http://localhost:<PORT_OOTS_FRANCE>` (3000 par défaut), la console Domibus sur `http://localhost:<PORT_DOMIBUS>/domibus` (8180 par défaut, en `admin` / `123456`) et le faux FranceConnect+ sur `http://localhost:<PORT_FAUX_FRANCE_CONNECT>/api/v2` (3100 par défaut). L'espace d'administration, qui suit l'état des échanges et les jobs de fond, est sur `/admin`, derrière une connexion par ProConnect, qu'un poste contourne par « *Se connecter sans ProConnect (Dev)* » — le reste est dans [docs/espace_administration.md](docs/espace_administration.md#y-accéder-en-local). Que le serveur réponde se vérifie ainsi :

```sh
$ curl -X POST http://localhost:3000/api/v1/demandes -H 'Content-Type: application/json' -d '{}'
{"code":"jeton_invalide","erreur":"Le jeton doit être porté dans l'en-tête Authorization: Bearer."}
```

> [!NOTE]
> **`PORT_OOTS_FRANCE` est le port d'écoute autant que le port publié** : `web` écoute celui-là dans son conteneur, et la même adresse `http://localhost:<PORT_OOTS_FRANCE>` vaut donc depuis un navigateur de la machine et depuis le réseau docker. C'est ce qui permet à la démarche de démonstration d'être un client de son propre contrat sans qu'aucune adresse soit écrite deux fois — et pourquoi `nginx`, en production, mandate ce port-là.

> [!NOTE]
> Ce `401` arrive que Domibus tourne ou non : il prouve seulement que le serveur écoute. Pour exercer réellement la chaîne eDelivery, voir [docs/test_e2e.md](docs/test_e2e.md).

### Ce que `make setup` fait

Comptez plusieurs minutes la première fois, dont l'essentiel revient au déploiement de la webapp Domibus et à la récupération de ses images.

| Étape | Ce qu'elle pose |
| --- | --- |
| Environnement | `.env` et `.env.oots`, dérivés de leurs templates — qui portent, variable par variable, la valeur d'un poste de développement — et quatre clés engendrées à la volée. Une configuration déjà présente est conservée telle quelle |
| Bases | MySQL, celle de Domibus, qui se crée à son premier démarrage ; PostgreSQL, qui porte l'état des échanges, le [journal des échanges](docs/journal_des_echanges.md) et la file des jobs, son schéma, et le rôle applicatif restreint décrit plus bas |
| Passerelle | Domibus, avec des certificats à elle, le PMode d'exemple, un compte d'accès à son API, et le redémarrage qui active ses notifications |

Le script ([`scripts/setup.sh`](scripts/setup.sh)) est rejouable : le relancer reprend ce qui manque. Il transpose ce que [`.github/workflows/e2e.yml`](.github/workflows/e2e.yml) fait sur un runner, et les deux doivent rester en phase.

Ce que le relancer ne fait **pas**, c'est compléter un `.env*` déjà là : ces fichiers ne sont pas versionnés, et une valeur locale ne se devine pas. Une variable qu'un template a gagnée depuis l'installation leur manque donc en silence. `make check-env` ([`scripts/check_environment.sh`](scripts/check_environment.sh)) confronte chaque fichier présent aux clés que son template déclare et nomme celles qui manquent, puis, en avertissement, celles qu'il porte et que son template ne déclare plus, sans rien modifier. `make setup` s'appuie dessus dans les deux cas : directement sur une installation déjà faite, et par `prepare_environment.sh` sur une installation neuve.

> [!WARNING]
> `make setup` écrit une configuration de **développement** : certificats auto-signés, mots de passe qui n'en sont pas — ils sont versionnés, dans les templates —, passerelle qui dialogue avec elle-même. Rien de tout cela ne doit servir sur un environnement réel : un serveur s'installe avec `scripts/setup_server.sh`, qui engendre ses secrets, et `make check-secrets` refuse ceux qui seraient restés. Voir [docs/deploiement.md](docs/deploiement.md).

Les noms des bases et de leurs comptes sont fixes, les mêmes sur tout déploiement : `oots_france` pour le propriétaire et la base de l'application — `oots_france_test` pour la suite —, `domibus` pour la base de la passerelle et son compte. `docker-compose.yml` les donne aux images qui les créent, et une suite d'exemples refuse qu'une autre écriture diverge. Seul le mot de passe du propriétaire de la base de l'application se renseigne, une fois, sous `MOT_DE_PASSE_BASE_DE_DONNEES` dans `.env` : l'image le lit pour créer le compte, l'application pour s'y connecter.

**Un volume créé sous une version majeure de PostgreSQL antérieure à celle que `docker-compose.yml` nomme ne démarre plus** : l'image refuse de servir le cluster d'une autre version, et `make up`, `make database`, `make test` comme `make setup` s'arrêtent avant de toucher à `postgres`, en nommant la commande de montée. Deux issues. Garder ses données : `make upgrade-postgres` exporte la base de développement, la charge dans un cluster neuf de la nouvelle version posé dans le même volume, compare les lignes table par table, puis bascule — l'ancien cluster reste dans le volume, et la commande dit en finissant comment le retirer ; la base de test n'est pas portée, `make database-test` la recrée. Ou repartir de zéro, la base recréée et chargée des seeds :

```sh
$ docker compose down
$ docker volume rm "$(basename "$PWD")_postgres_data"
$ make database
```

La montée d'un serveur, qui la joue par `make update`, est décrite dans [docs/deploiement.md](docs/deploiement.md#monter-la-base-de-lapplication-dune-version-majeure-de-postgresql).

Deux rôles PostgreSQL cohabitent. Le **propriétaire** des tables est celui que l'image crée : il fait le DDL, et les tâches `db:*` comme la console Rails s'en servent. Le **rôle applicatif** (`*_APPLICATIF_BASE_DE_DONNEES`) est celui avec lequel `web` et `worker` se connectent, et `rails db:privileges` lui refuse l'`UPDATE` sur le [journal des échanges](docs/journal_des_echanges.md) et sur ses [traces de lecture](docs/journal_des_echanges.md#le-relire), que rien ne doit pouvoir réécrire. Les deux variables laissées vides, tout tourne en propriétaire.

### Les identifiants ProConnect du poste

L'espace d'administration s'ouvre par ProConnect ([docs/espace_administration.md](docs/espace_administration.md#qui-peut-y-entrer)), et un poste se présente au **ProConnect d'intégration**. Ses identifiants sont versionnés, chiffrés, dans `config/credentials/development.yml.enc`, et rien d'autre :

```yaml
proconnect:
  issuer: https://fca.integ01.dev-agentconnect.fr/api/v2
  client_id: …
  client_secret: …
```

`Settings` ne les lit qu'en environnement `development`, et chacun seulement là où `.env.oots` laisse vide la variable qui lui répond — `URL_PROCONNECT`, `IDENTIFIANT_CLIENT_PROCONNECT`, `SECRET_CLIENT_PROCONNECT` : l'environnement l'emporte. Le client d'intégration déclare les adresses de retour des ports 3000 à 3005 : un poste ou un worktree sur l'un d'eux n'a rien à déclarer.

La clé qui les déchiffre ne se versionne pas : elle se pose dans `config/credentials/development.key`, que `.gitignore` exclut, ou dans `RAILS_MASTER_KEY` de qui lance la pile, que `docker-compose.yml` relaie aux conteneurs, et se demande à qui la détient. Contre l'intégration, la seule saisie à la main est `DOMAINES_AGENTS_PROCONNECT=test.proconnect.gouv.fr` dans `.env.oots`, le domaine des identités de test qu'elle offre. **Sans la clé, le poste est complet** : les trois variables sont vides, la page de connexion dit qu'aucun ProConnect n'est déclaré, et le bouton « *Se connecter sans ProConnect (Dev)* », offert en développement et en test seulement, ouvre l'espace.

```sh
$ docker compose exec web bin/rails credentials:edit --environment development   # éditer
$ docker compose exec web bin/rails credentials:show --environment development   # relire
```

> [!IMPORTANT]
> **Une clé déchiffre le fichier entier, pour quiconque la détient.** Retirer une personne qui l'a eue, c'est une clé neuve, le fichier rechiffré **et** le `client_secret` renouvelé sur l'[espace partenaires](https://partenaires.proconnect.gouv.fr/docs/fournisseur-service) de ProConnect : l'historique du dépôt garde l'ancien fichier, que l'ancienne clé ouvre toujours.

### Les annuaires centraux

L'application interroge les **Common Services réels** — l'Evidence Broker et le Data Service Directory — et non une copie locale. Trois variables les désignent, toutes écrites par `make setup` :

| Variable | Rôle |
| --- | --- |
| `ENVIRONNEMENT_SERVICES_COMMUNS` | `acc` ou `prod` : le segment du nom DNS qui désigne l'environnement, et le truststore qui vérifie la signature des réponses de l'instance de la Commission. Un fichier par environnement — [`services_communs_acc.pem`](config/certificats/services_communs_acc.pem) et [`services_communs_prod.pem`](config/certificats/services_communs_prod.pem) — parce que la racine d'acceptation porte le suffixe « test » dans son CN et ne doit rien valider en production. L'instance qu'un État membre tient se vérifie contre les certificats que `CommonServicesInstance` déclare pour elle — [`services_communs_it_acc.pem`](config/certificats/services_communs_it_acc.pem) pour l'Italie en acceptation, [`services_communs_it_prod.pem`](config/certificats/services_communs_it_prod.pem) pour l'Italie en production |
| `URL_BASE_EVIDENCE_BROKER`, `URL_BASE_DATA_SERVICE_DIRECTORY` | l'adresse de chaque instance. **À laisser vides**, ce qui rend la main à la découverte DNS — le [chapitre 3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) laisse chaque État membre exposer la sienne, et elles n'existent que pour un déploiement qu'aucun enregistrement ne nomme, tel un mandataire de cache |

> [!NOTE]
> La pile sort vers `query.cs.acc.oots.tech.ec.europa.eu` en HTTPS, et la découverte de l'instance demande une **résolution DNS de type NAPTR**. Un réseau qui filtre l'un ou l'autre fait échouer toute demande de justificatif, en `502`, l'annuaire étant alors injoignable plutôt que sans réponse. C'est vrai du test de bout en bout comme de l'installation locale : les deux interrogent l'acceptation. [`make discovery`](#contrôler-la-découverte-des-common-services-de-chaque-pays) dit si le résolveur de la machine rend ces enregistrements.

### Contrôler la découverte des Common Services de chaque pays

`make discovery` résout, sans que la pile tourne — ni base, ni passerelle —, les enregistrements NAPTR de découverte de l'Evidence Broker (`eb`) et du Data Service Directory (`dsd`) de chacun des trente pays d'OOTS, en acceptation (`acc`) et en production (`prod`), selon le gabarit du [chapitre 3.4 § 3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) : les 120 résolutions que demande l'indicateur « *Common Services readiness* » de la Commission. Les pays sont ceux de `IdentifierScheme::OOTS_COUNTRIES`, la Grèce sous `el` ; `eu` est joué en plus, en acceptation seulement, l'indicateur le demandant « *as this may be used for some testing services* ». Chaque nom est résolu au moment même par `CommonServicesInstance`, la résolution qui sert aux demandes de justificatifs — même enregistrement retenu, mêmes refus —, sans passer par son cache ni par `URL_BASE_EVIDENCE_BROKER` ou `URL_BASE_DATA_SERVICE_DIRECTORY`.

Le tableau porte une ligne par nom, et l'issue de chacune est l'une de cinq :

| Issue | Ce qu'elle dit |
| --- | --- |
| Commission | l'enregistrement rend une adresse dont l'hôte est sous `ec.europa.eu` |
| instance nationale | il rend toute autre adresse : le pays tient sa propre instance, ce que le [chapitre 3.4 § 2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) permet |
| absent | le DNS a répondu, sans enregistrement NAPTR terminal |
| erreur DNS | la résolution elle-même a échoué — délai dépassé, résolveur injoignable —, avec l'erreur du résolveur |
| enregistrement refusé | l'application refuserait l'enregistrement trouvé : substitution illisible, ou adresse hors `https://` |

Un décompte par issue suit, celui des 120 noms des pays d'abord, celui des deux noms `eu` à part. La commande sort en erreur dès qu'une des 120 lignes n'est ni « Commission » ni « instance nationale », et dès qu'une ligne `eu` est en « erreur DNS » ou en « enregistrement refusé ». Une ligne `eu` « absent » est dite en avertissement et ne fait pas échouer la commande : le chapitre 3.4 n'impose la publication d'aucun enregistrement `eu`. Une erreur DNS se lit au tableau, et la commande se rejoue.

> [!WARNING]
> **Un résolveur qui ne rend pas les enregistrements NAPTR fausse tout le tableau** : les 122 lignes sont alors « absent », aucune « Commission », et le code de sortie est non nul — c'est le cas d'une machine virtuelle [lima](https://lima-vm.io/) laissée à son résolveur. La commande résout par le résolveur du conteneur, donc de la machine, comme l'application. `resolvectl query -t NAPTR fr.eb.v1.cs.acc.oots.tech.ec.europa.eu` dit, avant de conclure à une panne de la Commission, si ce résolveur rend l'enregistrement.

### API Particulier

La France sert le statut étudiant qu'elle lit chez [API Particulier](https://particulier.api.gouv.fr/catalogue/mesri/statut_etudiant) ([oots_context.md](docs/oots_context.md#côté-evidence-provider-un-autre-pays-demande-un-justificatif-à-la-france)). Deux variables la désignent, écrites par `make setup` avec les valeurs de son staging, le [bac à sable](https://particulier.api.gouv.fr/developpeurs) : c'est l'environnement que joignent un poste, l'intégration continue et le serveur d'acceptation, le seul où l'en-tête `X-Generate-Proof: pdf` rend l'attestation PDF — la production l'ignore tant qu'[apistration #671](https://github.com/datagouv/apistration/pull/671) n'est pas fusionnée. Le bac à sable ne connaît que les identités fictives de ses [cas de test](https://github.com/datagouv/apistration/tree/develop/mocks/payloads/api_particulier_v3_mesri_statut_etudiant_with_civility), que le faux FranceConnect+ reprend ([test_e2e.md](docs/test_e2e.md)) :

| Variable | Rôle |
| --- | --- |
| `URL_API_PARTICULIER` | son adresse : `https://staging.particulier.api.gouv.fr`, sur un poste comme sur le serveur d'acceptation |
| `JETON_API_PARTICULIER` | le jeton présenté en `Authorization: Bearer` : le jeton public du bac à sable, celui de [`mocks/tokens/default`](https://github.com/datagouv/apistration/tree/develop/mocks/tokens/default), que `make check-secrets` n'admet qu'à côté de l'adresse du bac à sable ; avec une autre adresse, celui que DataPass a délivré ([deploiement.md](docs/deploiement.md)) |

Le SIRET présenté en `recipient`, que l'endpoint vérifie, est celui de l'organisation habilitée, la DINUM : `13002526500013`, fixé par le code (`ApiParticulierClient::RECIPIENT`).

## Tests

```sh
$ make test        # rubocop puis rspec, en conteneur
$ make cucumber    # les scénarios Cucumber, navigateur compris
$ make e2e         # un échange OOTS réel à travers la passerelle
$ make schematron  # les messages produits, contre les règles des TDD
```

`make test` et `make cucumber` recréent d'abord la base de test depuis `db/schema.rb` (`make database-test`) : ils ne demandent que les fichiers `.env*`, que `make setup` écrit sur un clone neuf et que `scripts/worktree.sh` copie dans un worktree. `make test` remplace toutes les frontières par des doublures : il ne touche jamais Domibus. C'est `make e2e` qui exerce la chaîne eDelivery réelle, et il demande la pile démarrée — voir [docs/test_e2e.md](docs/test_e2e.md).

`make cucumber` joue le profil Cucumber par défaut, le même que la CI. Les scénarios qui y portent l'étiquette `@javascript` sont pilotés par un **Chromium sans tête**, qui vit dans l'image : rien à installer sur le poste, et `docker compose build web` suffit après un clone neuf ou une mise à jour du `Dockerfile`.

Hors conteneur, la commande est `bundle exec cucumber`, et elle demande alors un navigateur sur le `PATH`, sous l'un des sept noms que Ferrum essaie — `chrome`, `google-chrome`, `google-chrome-stable`, `google-chrome-beta`, `chromium`, `chromium-browser`, `google-chrome-unstable`. Sur Debian et Ubuntu, `sudo apt install chromium` suffit ; ailleurs, n'importe quel Chrome ou Chromium récent accessible sous l'un de ces noms.

Hors conteneur, la suite unitaire demande Ruby et une base joignable ; le service `postgres` en publie une sur le port que `.env` donne à `PORT_POSTGRES`, que `make setup` fixe à 5433 :

```sh
$ HOTE_BASE_DE_DONNEES=localhost PORT_BASE_DE_DONNEES=5433 bundle exec rspec
```

### Validation des messages contre les règles des TDD

```sh
$ make schematron                          # les deux lignes : 2.0.1 puis 1.2.5
$ scripts/validate_schematron.sh 1.2.5     # une seule, ou une autre version publiée
$ BAVARD=1 scripts/validate_schematron.sh  # détaille aussi les slots facultatifs absents
```

Le script fait produire un exemplaire de chaque message par le code du dépôt, **dans la version que l'étiquette demandée juge** — `oots-edm:v1.2` pour la 1.2.5, `oots-edm:v2.0` pour la 2.0.1 —, puis le confronte aux [règles Schematron officielles](https://code.europa.eu/oots/tdd/tdd_chapters/-/tree/master/OOTS-EDM/sch) publiées avec cette étiquette. La France écrit les deux lignes ([versions_tdd.md](docs/versions_tdd.md)), et une passe sur l'une ne dit rien de l'autre : `make schematron` les joue toutes les deux, et le workflow `schematron.yml` leur donne un job chacune. Il télécharge dans `.schematron/` (git-ignoré) les règles, [SchXslt](https://codeberg.org/SchXslt/schxslt) et [Saxon-HE](https://www.saxonica.com/), et s'appuie sur Java — via Docker si la machine n'en dispose pas.

> [!NOTE]
> C'est le seul `make` qui demande **Ruby sur la machine** : il fait produire les messages par `bundle exec rake oots:messages`, hors conteneur. `make setup`, `make up`, `make test` et `make e2e` n'ont besoin que de Docker.

Chaque message est validé sur deux plans : son corps RegRep contre les règles `EDM-REQ-*`, `EDM-RESP-*` et `EDM-ERR-*`, et son **entête ebMS** contre [`EDM-ebMS.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ebMS.sch) — celle que le dépôt construit lui-même et remet à Domibus dans le `soap:Header` du `submitRequest`. Les fichiers produits portent le suffixe `.entete.xml`.

Le script sort en `0` si les messages sont conformes, en `2` si une règle est violée, et en `1` pour toute autre défaillance — un téléchargement interrompu, par exemple. La CI rejoue les seconds, jamais les premiers.

**Deux spécimens font exception : on les attend *refusés*.** Un lot dont tout est conforme prouve que le dépôt respecte les règles, jamais qu'une règle donnée mord — l'expression rationnelle `Exchange::UUID` ne s'attesterait alors qu'elle-même. Un spécimen refusé n'est compté ✓ que si ce sont **exactement** les règles nommées qui le refusent : une règle attendue qui ne refuse pas, ou une règle de plus qui refuse, font échouer la validation comme n'importe quelle non-conformité.

- `identifiantsMalformes.entete` porte deux identifiants qui ne sont pas des UUID. En 2.0.1, [`R-EDM-ebMS-017`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ebMS.sch) et `R-EDM-ebMS-037` le refusent ; en 1.2.5, `-017` seule, l'`ExchangeId` n'y étant pas une propriété d'entête. C'est ce qui adosse à l'artefact publié le refus qu'oppose `EvidenceProvision::RejectMalformedIdentifiers` à une requête dont les identifiants sont malformés.
- `versionAnterieure.entete` est l'entête de la ligne 1.2, confronté à dessein aux règles de la 2.0.1, qui le refusent par `R-EDM-ebMS-018` **et** `R-EDM-ebMS-019` : la seconde change de contexte entre les deux étiquettes — ancrée sur `eb:Property` en 1.2.5, elle l'est sur `eb:MessageProperties` en 2.0.1, où elle compte chacun des quatre noms une fois. Ce spécimen n'est produit que dans le lot 2.0.

#### La validation croisée

Un message conforme seul peut contredire celui auquel il répond, ou son propre entête : une réponse qui annonce un autre fournisseur que celui que la requête nomme passe `EDM-RESP-*` sans un mot. Les [règles de validation croisée](https://code.europa.eu/oots/tdd/tdd_chapters/-/tree/2.0.1/OOTS-EDM/crossvalidation/sch) publiées avec chaque étiquette jugent deux messages d'un même échange ensemble. Le script en joue dix, sur chaque ligne, en présentant chaque paire dans la forme que leurs `sch:let` lisent ([`crossvalidation/README.md`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/crossvalidation/README.md) §2.3) : une racine `Documents` sans espace de noms, et un `Document name="…"` par message, dont l'enfant est la racine RegRep ou l'élément `eb:Messaging`. [`scripts/pair_messages.py`](scripts/pair_messages.py) les assemble, et le document comme son rapport restent sous `.schematron/<étiquette>/messages/paires/`.

| Jeu de règles | Ce qui y est confronté |
| --- | --- |
| `ebMS_EDM-REQ`, `ebMS_EDM-RESP`, `ebMS_EDM-ERR` | Chaque corps que la France émet et que le script attend conforme, à son propre entête — requêtes, réponses de justificatif, réponses d'erreur ; et chaque message de correspondant, à son entête |
| `EDM-REQ_EDM-RESP`, `ebMS-REQ_ebMS-RESP` | La requête d'un correspondant, et ce que la France y répond : la réponse avec justificatif, la liste vide, la réponse annoncée pour plus tard — corps contre corps, entête contre entête |
| `EDM-REQ_EDM-ERR` | La même requête, et chaque réponse d'erreur de la France qui porte un `requestId` : objet introuvable, requête invalide, capacité non prise en charge, délai dépassé, prévisualisation requise |
| `EDM-REQ1_EDM-REQ2`, `ebMS-REQ1_ebMS-REQ2` | La première et la seconde requête que la France émet pour une même prévisualisation |
| `EDM-ERR_EDM-REQ2`, `ebMS-ERR_ebMS-REQ2` | L'erreur `PreviewRequired` d'un correspondant, et la seconde requête que la France émet d'après elle |

Les réponses de la France y sont rendues **par le code de la production** — `AnswerBuilder`, que `EvidenceProvision::ChooseAnswer` appelle —, à partir de la requête du correspondant lue par `RetrievedMessageParser` : ce qu'elles reprennent de la requête, c'est le code qui le reprend. La seconde requête est rendue d'après l'erreur du correspondant, dont elle reprend l'adresse de prévisualisation, la conversation et l'échange. Les messages du correspondant, eux, sont figés sous [`spec/fixtures/correspondent/`](spec/fixtures/README.md), une version par ligne : rendus par les builders qu'ils jugent, ils en partageraient les défauts. Ils passent d'abord, seuls et contre leur entête, les règles d'un message de leur nature, pour qu'une paire n'impute jamais à la France ce qu'eux enfreignent. La requête du correspondant nomme un fournisseur français **autre** que celui de la configuration : chaque passe prouve ainsi que la réponse annonce celui que la requête nomme.

Une paire échoue sur une règle `FATAL` enfreinte, et sort le script en `2` ; une règle `WARNING` ou `CAUTION` enfreinte ne s'affiche qu'avec `BAVARD=1`. Aucune paire n'est aujourd'hui attendue refusée.

L'entête de toute réponse de la France recopie celui de la requête, inversé : son `finalRecipient` est l'`originalSender` de la requête, son `originalSender` le `finalRecipient` de la requête, valeur et `type`, sans rien lire des corps ([4.7 §2.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931), `R-ebMS_ebMS-05` à `-08`). C'est une décision du 2026-11-26, qui applique une consigne de la Commission ([OOTS-329](https://linear.app/pole-api/issue/OOTS-329)) : quand l'entête et le corps de la requête nomment des parties différentes — un requêteur dont l'entête nomme sa plateforme intermédiaire —, aucune réponse ne peut satisfaire à la fois les règles qui la lient à l'entête de la requête et celles qui lient son entête à son propre corps, et la Commission tranche pour l'entête.

> [!IMPORTANT]
> Ne pas « corriger » les règles du tableau ci-dessous quand elles se lèvent sur une réponse à une requête dont l'entête et le corps divergent : elles sont enfreintes par décision.

| Divergence de la requête | Règles enfreintes par la réponse |
| --- | --- |
| Son `originalSender` n'est pas son agent `ER` | `R-ebMS_EDM-RESP-03` et `-04` (`FATAL`) sur une réponse de justificatif, `R-ebMS_EDM-ERR-03` et `-04` (`FATAL`) sur une réponse d'erreur ([`ebMS_EDM-RESP.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/crossvalidation/sch/ebMS_EDM-RESP.sch), [`ebMS_EDM-ERR.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/crossvalidation/sch/ebMS_EDM-ERR.sch)) |
| Son `finalRecipient` n'est pas le fournisseur de son slot `EvidenceProvider` | `R-ebMS_EDM-RESP-01` et `-02` (`FATAL`) sur une réponse de justificatif |
| Son `finalRecipient` n'est pas le fournisseur de la configuration | `R-ebMS_EDM-ERR-01` et `-02` (`CAUTION`) sur une réponse d'erreur, dont l'`ErrorProvider` reste le fournisseur de la configuration |

La requête du correspondant que le script confronte nomme les mêmes parties dans son entête et dans son corps : aucune de ces règles `FATAL` n'y est levée. La preuve de l'inversion sur une requête qui diverge se fait dans la suite RSpec.

Ce que le script ne confronte pas :

- les sept jeux qui confrontent un message à une réponse d'annuaire — `DSD-ERR_DSD-RESP`, `DSD-RESP_EDM-REQ`, `DSD-RESP_ebMS-REQ`, `EB-EVI_DSD-ERR005`, `EB-EVI_DSD-RESP`, `EB-EVI_EDM-REQ`, `EB-REQ_EB-EVI` : il ne rend aucune réponse d'annuaire, et le [validateur en ligne](docs/testing_services.md) les garde en propre ;
- une requête de la France à ce qu'un correspondant lui répond, hors l'erreur `PreviewRequired` qui la précède : ces paires jugent le message du correspondant ;
- la réponse d'erreur sans `requestId` à une requête, que `R-EDM-REQ_EDM-ERR-01` n'admet que si la requête n'en porte pas non plus ; et l'entête d'une erreur à celui de la requête refusée, qu'aucun jeu ne porte ;
- les messages réellement échangés : le journal des échanges n'est pas lu.

> [!NOTE]
> C'est une validation autonome : elle ne dépend d'aucun autre État membre, à la différence des [Testing Services](https://ec.europa.eu/digital-building-blocks/sites/spaces/OOTS/pages/787775546/Testing+Services) de la Commission, qui restent le juge de paix avant toute interopérabilité réelle.

Le workflow `schematron.yml` la rejoue à chaque PR ; c'est le seul garde-fou automatique sur la conformité des messages, la suite unitaire ne vérifiant que la présence des slots.

## Reconfigurer la passerelle

### Configurer Domibus en une commande

`make setup` appelle ce script, qui sert aussi seul — sur une passerelle repartie de zéro, ou sur une passerelle en service pour y porter ce que le dépôt a changé. Il pose ce dont une passerelle fraîche a besoin : un compte d'accès pour l'API REST (« Plugin User »), des certificats à elle, un PMode, et la configuration de la notification vers l'application.

```sh
$ scripts/configure_domibus.sh                # tout
$ scripts/configure_domibus.sh notification   # ws-plugin.properties seul, sans appeler la console
```

Il se lance depuis la racine de la pile qu'il configure, et lit dans ses `.env` et `.env.oots` les variables qu'on ne lui passe pas : `PORT_OOTS_FRANCE` et `MOT_DE_PASSE_KEYSTORE_TRUSTSTORE` dans le premier, `MOT_DE_PASSE_API_REST`, `MOT_DE_PASSE_NOTIFICATION_DOMIBUS` et `IDENTIFIANT_EXPEDITEUR_DOMIBUS` dans le second, `PORT_DOMIBUS` dans le premier aussi, `8180` à défaut. Une variable passée à la commande l'emporte sur le fichier ; une variable absente des deux arrête le script avant qu'il ne touche à la passerelle, en nommant le fichier à compléter. Ces valeurs doivent être celles avec lesquelles tourne la pile, et c'est pourquoi il les prend là : le Plugin User, `oots_ci`, est le compte que l'application présentera à la passerelle, les identifiants de la notification, `domibus_push` et son mot de passe, sont ceux qu'elle vérifie sur chaque appel — les deux noms sont fixés par le code, seuls leurs mots de passe se renseignent — un écart, et chaque échange reste « en cours » sans un mot —, `PORT_OOTS_FRANCE` compose l'adresse de ces appels, et `MOT_DE_PASSE_KEYSTORE_TRUSTSTORE` est celui avec lequel la passerelle rouvre ses stores à chaque démarrage. La notification seule n'emploie que les deux variables qui l'écrivent, `PORT_OOTS_FRANCE` et `MOT_DE_PASSE_NOTIFICATION_DOMIBUS`.

Il est rejouable, et garde ce que la passerelle tient déjà :

- **le PMode** : sans `FICHIER_PMODE`, celui de la passerelle est conservé s'il déclare notre point d'accès, `IDENTIFIANT_EXPEDITEUR_DOMIBUS` de `.env.oots`, et le PMode d'exemple `exemples/configuration_PMode_Domibus.xml` ne va qu'à une passerelle qui n'en a pas de tel — l'image démarre avec un PMode à elle, qui ne le déclare pas. Un PMode que la passerelle ne sait pas rendre arrête le script. `FICHIER_PMODE=<fichier>` en charge un, l'exemple compris ;
- **le keystore et le truststore** : sans `REPERTOIRE_KEYSTORE_TRUSTSTORE`, ils sont conservés dès que le keystore porte la clé de ce point d'accès, et engendrés par `scripts/generate_certificates.sh` sinon — qui ne connaît que `AP_FR_01` : un autre nom demande ses propres stores, voir [docs/domibus_context.md](docs/domibus_context.md#concepts-clés). Un keystore que la passerelle ne sait pas lister arrête le script plutôt que de l'écraser, sauf s'il est certain qu'aucun fichier n'existe là où `docker-compose.yml` la fait le chercher. `REPERTOIRE_KEYSTORE_TRUSTSTORE=<répertoire>` téléverse les deux stores qu'il contient ;
- **le Plugin User** n'est créé que s'il manque ;
- **les filtres de message** ne sont réécrits que si `backendWSPlugin` n'est pas en tête — l'image installe aussi le plugin REST, qui capterait sinon les messages entrants ;
- **la notification** est réécrite à chaque passage, sans empiler de bloc dans `ws-plugin.properties`.

> [!IMPORTANT]
> **La passerelle doit être redémarrée après ce script.** Les règles de notification (`wsplugin.push.rules`) ne sont pas modifiables par l'API : elles ne vivent que dans le fichier de propriétés du plugin, que le script écrit, et ne prennent effet qu'au redémarrage.
>
> ```sh
> $ docker compose restart domibus && scripts/ci/wait_for_domibus.sh
> ```

Le script s'authentifie sur la console en `admin`/`123456`, identifiants par défaut de l'image. Sur une passerelle dont le mot de passe a déjà été changé — ce que recommande [Sécuriser les comptes d'administration](docs/configurer_domibus_via_l_interface.md#sécuriser-les-comptes-dadministration) —, les lui passer par `DOMIBUS_ADMIN` et `DOMIBUS_MOT_DE_PASSE_ADMIN`.

Les mêmes gestes se font à la main dans la console : [docs/configurer_domibus_via_l_interface.md](docs/configurer_domibus_via_l_interface.md). Ce que devient le répertoire `./domibus`, comment lire les journaux de la passerelle et quels réglages survivent à une table rase sont décrits dans [docs/domibus_context.md](docs/domibus_context.md#spécificités-de-linstallation-locale).

## Sur un serveur

Installer la même composition sur un serveur de test ou de démonstration — le gabarit de la machine, l'ordre des opérations et ce qui les rend irréversibles, le frontal HTTPS, ce qu'il faut cacher, comment mettre à jour — est l'objet de [docs/deploiement.md](docs/deploiement.md). Deux choses y changent par rapport à ce poste : les fichiers d'environnement se remplissent **avant** `make setup`, et `make assets` compile ce que la production ne sert pas à la volée.

## Documentation

- [docs/oots_context.md](docs/oots_context.md) — contexte du projet OOTS : l'écosystème européen, les spécifications, ce que couvre ce dépôt et la cartographie du code. **À lire en premier** pour comprendre le projet.
- [docs/glossaire.md](docs/glossaire.md) — tous les sigles et termes du domaine, une phrase chacun : DSD, EDM, ebMS3, requêteur, bouchon… **Le seul endroit où le vocabulaire est défini.**
- [docs/reste_à_faire.md](docs/reste_à_faire.md) — ce qui sépare le dépôt d'une conformité complète aux TDD, chapitre par chapitre, avec le projet Linear qui porte chaque manque.
- [docs/domibus_context.md](docs/domibus_context.md) — contexte de l'application Domibus (point d'accès eDelivery) : concepts, usage par OOTS-France, installation locale et pièges connus.
- [docs/eidas_context.md](docs/eidas_context.md) — d'où vient l'identité de l'usager : ce que les TDD attendent de l'authentification eIDAS, et FranceConnect+, seule voie vers le nœud eIDAS français — habilitation, adresses à déclarer, protocole, bac à sable.
- [docs/journal_des_echanges.md](docs/journal_des_echanges.md) — le journal que l'article 17 impose de conserver douze mois : ce qu'il consigne, comment ses données personnelles sont protégées, comment le relire.
- [docs/deploiement.md](docs/deploiement.md) — installer la composition sur un serveur : gabarit de la machine, ordre des opérations, frontal HTTPS, ce qu'il faut cacher et sauvegarder, mise à jour.
- [docs/test_e2e.md](docs/test_e2e.md) — comment jouer un échange OOTS complet en local, à travers Domibus.
- [docs/configurer_domibus_via_l_interface.md](docs/configurer_domibus_via_l_interface.md) — configurer la passerelle geste par geste dans sa console, quand le script ne convient pas.
- [docs/versions_domibus.md](docs/versions_domibus.md) — version de Domibus utilisée, ce qu'elle coûte et ce qu'apporterait une mise à jour.
- [docs/versions_tdd.md](docs/versions_tdd.md) — versionnement des spécifications OOTS (TDD), négociation de version entre États membres et version à viser pour la reprise du développement.
- [docs/securite_transport.md](docs/securite_transport.md) — le profil TLS employé pour interroger les annuaires centraux, confronté exigence par exigence au chapitre 3.7 des TDD : versions, suites, groupes d'échange de clés, TLS mutuel, charge posée aux annuaires, DNSSEC.
- [docs/carte_des_tdd.md](docs/carte_des_tdd.md) — carte de navigation dans les TDD : quel chapitre répond à quelle question, où sont les schémas et listes de codes, quelles valeurs sont figées.
- [docs/espace_administration.md](docs/espace_administration.md) — l'espace `/admin` : ce qu'il montre du suivi des échanges et des jobs, ce qu'il ne montre délibérément pas, et ProConnect, par lequel on y entre.
- [CLAUDE.md](CLAUDE.md) — consignes spécifiques aux agents LLM (conventions, commandes, travail en parallèle par worktrees).
