# Versions de Domibus et perspectives de mise à jour

> Ce document explique quelle version de Domibus ce dépôt utilise, ses limites, et ce qu'apporterait une version plus récente. Les autres sujets sont traités ailleurs :
>
> | Pour… | Voir |
> | --- | --- |
> | ce qu'est Domibus, son mode de sécurité et ses alias, les filtres de message, le PMode d'exemple | [domibus_context.md](domibus_context.md) |
> | installer et configurer Domibus | [README](../README.md#configurer-domibus-en-une-commande) |
> | refaire cette configuration dans l'interface | [configurer_domibus_via_l_interface.md](configurer_domibus_via_l_interface.md) |
> | le scénario de bout en bout et la configuration automatisée | [test_e2e.md](test_e2e.md) |
> | le versionnement des **spécifications OOTS**, sans rapport avec celui de Domibus | [versions_tdd.md](versions_tdd.md) |

## La version utilisée ici

`docker-compose.yml` fige **Domibus 5.2.2-JEE10** (images `domibus-tomcat10` et `domibus-mysql8`, toutes deux publiées le 18 novembre 2026, [notes de version](https://ec.europa.eu/digital-building-blocks/sites/spaces/DIGITAL/pages/991265649/Domibus+-+v5.2.2)) : Tomcat 10.1, Java 21, Jakarta EE 10, et **MySQL 8.4** pour la base, alors que la 5.2 embarquait MySQL 8.0. C'est la version que la Commission maintient, et la première depuis la 5.2 dont les deux images s'accordent : `domibus-mysql8` contient le schéma 5.2.2 (`DOMIBUS_SQL_VERSION=5.2.2`) et les deux scripts de montée, `mysql-5.2-to-5.2.1-upgrade.ddl` et `mysql-5.2.1-to-5.2.2-upgrade.ddl`. La reprise d'un serveur dont la base existe suit une autre procédure, décrite dans [deploiement.md](deploiement.md#monter-la-passerelle-dun-serveur-dont-la-base-existe).

### Pourquoi la 5.2.1 a été sautée

L'image `5.2.1-JEE10` de `domibus-mysql8` n'embarquait que le schéma de la 5.2, alors que le WAR de `domibus-tomcat10` au même tag attendait quatre colonnes de plus (`TB_PART_INFO.TYPE`, `.PROCESSING_STATE`, `.PROCESSING_DETAIL` et `TB_USER_MESSAGE_LOG.AUTO_SEND_IF_COMPLETE`) : le premier message émis échouait sur `Unknown column 'PROCESSING_DETAIL' in 'field list'`, et aucun script de montée n'était livré. La 5.2 est restée en place jusqu'à la 5.2.2, qui livre les deux.

### Changements de la 5.2.2

| Changement, lu aux tags `5.2-JEE10` et `5.2.2-JEE10` | Ce que le dépôt en fait |
| --- | --- |
| Les images ne lisent plus les mots de passe de la base et du broker ActiveMQ que dans des secrets Docker ([`Dockerfile10`](https://code.europa.eu/edelivery/docker/-/blob/5.2.2-JEE10/images/domibus-tomcat/Dockerfile10) : `DB_PASS_FILE`, `ACTIVEMQ_PASSWORD_FILE`), et leur entrypoint s'arrête quand l'un manque ; l'image MySQL définit elle-même `MYSQL_PASSWORD_FILE` et `MYSQL_ROOT_PASSWORD_FILE`, et l'entrypoint de MySQL refuse une variable définie en même temps que son `_FILE` | `MYSQL_PASSWORD`, `MYSQL_ROOT_PASSWORD` et `ACTIVEMQ_PASSWORD` sont dans `.env`, et `docker-compose.yml` en tire les trois secrets ; `DB_PASS` a disparu. Le mot de passe d'ActiveMQ, que l'image 5.2 fixait à `changeit`, est un secret que chaque déploiement génère |
| La liste des entrées d'un store est désormais sous `storeEntries` ([`StoreListRO`](https://code.europa.eu/edelivery/domibus/-/blob/5.2.2-JEE10/Core/Domibus-MSH/src/main/java/eu/domibus/web/rest/ro/StoreListRO.java)), au lieu de `trustStoreList` | `scripts/configure_domibus.sh` lit `storeEntries` |
| La notification des plugins devient asynchrone quand le PMode ne dit rien (`asyncNotification`, [guide de montée](https://docs.edelivery.tech.ec.europa.eu/domibus-upgrade/) 5.2.1 → 5.2.2) | Rien : le PMode d'exemple reste sans l'attribut, comme celui du Technical Support Dashboard, et le test de bout en bout passe avec une notification asynchrone |
| L'image installe le Domibus REST Plugin, et ses tables sur une base neuve | Voir [plus bas](#le-domibus-rest-plugin) |
| MySQL 8.4 démarre avec `--lower-case-table-names=1`, option que la 5.2 ne passait pas | Un volume de la 5.2 ne s'ouvre pas sous la 5.2.2 (`Different lower_case_table_names settings for server ('1') and data dictionary ('0')`) : on reprend la base d'un serveur par un export et un import, voir [deploiement.md](deploiement.md#monter-la-passerelle-dun-serveur-dont-la-base-existe) |

> [!NOTE]
> La page de version dit « *No database schemas upgrades required* », là où le guide de montée et les scripts que l'image livre disent le contraire. La procédure suit le guide et les scripts.

> [!NOTE]
> Les versions de Domibus et des TDD sont indépendantes : Domibus transporte les messages sans connaître le modèle de données OOTS, donc migrer l'un n'oblige pas à migrer l'autre. Pour les TDD, voir [versions_tdd.md](versions_tdd.md).

### Mise à jour d'un poste installé en 5.2

> [!IMPORTANT]
> Un poste installé en 5.2 repart d'une base et d'un `./domibus` neufs : son volume `shared_db_file_system` ne s'ouvre plus sous MySQL 8.4, et `./domibus` contient encore les jars des plugins 5.2, que l'image ne remplace pas tant qu'elle y trouve son `.configured`.

`make check-env` nomme les trois variables à ajouter à `.env`. Recopiez-les depuis `.env.template`, supprimez `MYSQL_ROOT_PASSWORD`, `MYSQL_PASSWORD` et `DB_PASS` de `.env.domibus` (l'image MySQL refuse de démarrer avec les deux premiers), puis lancez :

```sh
docker compose down --volumes
rm -rf domibus
make setup
```

Vous ne perdez rien d'utile : `make setup` recrée le keystore, le truststore, le PMode et le Plugin User.

## Limites de la version actuelle

| Constat | Conséquence |
| --- | --- |
| L'API d'administration de la console n'est toujours pas documentée | Les routes se lisent dans le code source (voir plus bas) : la méthode est fiable, mais ces routes ne sont pas garanties |
| Les réponses de la console sont préfixées par `)]}',` | Supprimez ce préfixe avant d'analyser la réponse |

Le keystore et le truststore sont au format **PKCS#12**, JKS étant un format propriétaire déprécié depuis Java 9. La conversion demande deux précautions, car Domibus ne traite pas son keystore et son truststore de la même façon :

- le **truststore** se convertit sans réglage : le téléversement change `domibus.security.truststore.type` et son emplacement ;
- le **keystore** doit recevoir son type et son emplacement au démarrage, dans `SERVER_INIT_PROPERTIES`. Sans le type, la passerelle écrit le PKCS#12 reçu à l'emplacement `.jks` en le croyant JKS, répond `200`, puis échoue à la relecture suivante sur une `java.io.EOFException`. Sans l'emplacement, elle refuse explicitement le téléversement : `[DOM_005] Store file extension [jks] should match the configured truststore type [pkcs12]`.

On ne peut régler ni l'un ni l'autre à chaud : l'API des propriétés modifie le type, mais pas l'emplacement, et un réglage à chaud ne résisterait pas à la réinitialisation du répertoire de configuration.

> [!WARNING]
> La [documentation Domibus](https://docs.edelivery.tech.ec.europa.eu/domibus/5.2/) signale, à la section *Private Keys and Certificates*, qu'un keystore PKCS#12 lu sous **Java 21** — la version qu'embarque l'image — peut échouer sur `Could not load key store: keystore password was incorrect`, alors que le mot de passe est correct. Le cas ne s'est pas produit ici, le keystore et le truststore étant produits et relus par le même Java 21. S'il survient, la documentation donne le remède : régénérer le store au format legacy, `keytool -J-Dkeystore.pkcs12.legacy -importkeystore -srckeystore … -deststoretype PKCS12`.

Le keystore et le truststore ont un seul mot de passe, partagé avec les clés privées qu'ils contiennent. Domibus ne sait pas les dissocier : les notes de version [5.1.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/DIGITAL/pages/905218215/Domibus+-+v5.1.9) rangent EDELIVERY-13917, « *Possibility to upload a keystore with a keystore password that is not the same as the password for the private keys* », parmi les **Known Issues** : la limitation n'est pas corrigée.

## Contournements supprimés par la montée depuis la 5.0.4

| Contournement de 5.0.4 | Ce qui l'a remplacé |
| --- | --- |
| Le keystore ne se téléversait pas ; il fallait déposer le fichier sur le disque de la passerelle puis demander sa relecture (`POST rest/keystore/resets`) | Le keystore et le truststore sont téléversés par la même API, sans écrire dans un répertoire du conteneur |
| Aucune route de santé : on testait la disponibilité sur `rest/application/name`, publique par accident | `rest/public/**` est la famille explicitement publique ; `wait_for_domibus.sh` interroge `rest/public/application/title` |
| Le keystore n'était pas lisible en REST : `diagnose_domibus.sh` ouvrait le fichier avec `keytool` dans le conteneur | `rest/internal/admin/keystore/list`, symétrique de celle du truststore |
| Les certificats de démonstration livrés avec l'image avaient expiré | Ceux de la 5.2 sont valides, mais ils restent publics et partagés par toutes les installations : on les régénère donc toujours |
| L'image écrasait le répertoire de configuration monté à son premier démarrage, ce qui obligeait à remplacer les certificats **après** ce démarrage | Toujours vrai, mais sans conséquence : plus rien n'a besoin d'être copié sur le disque de la passerelle |
| Domibus intégrait `gateway_truststore.jks` au démarrage et supprimait le fichier | Idem : le keystore et le truststore sont générés dans un répertoire temporaire et téléversés |

> [!IMPORTANT]
> Un poste installé avant cette montée doit repartir d'une base vide : le volume `shared_db_file_system` contient encore le schéma écrit par `domibus-mysql8:5.0.4`, que le WAR 5.2 ne sait pas lire. Le symptôme est une `Fault` au premier appel du plugin WS :
>
> ```
> JDBC exception executing SQL [select … from WS_PLUGIN_TB_MESSAGE_LOG …]
> [Unknown column 'wle1_0.MESSAGE_ENTITY_ID' in 'field list']
> ```
>
> `docker compose down --volumes` efface le volume ; reprenez ensuite le [README](../README.md) depuis le démarrage de MySQL, puis relancez `scripts/configure_domibus.sh` : le keystore, le truststore, le PMode et le Plugin User sont dans la base. Ajouter la colonne à la main ne suffit pas : le plugin WS référence désormais les messages par leur identifiant d'entité, et le reste du schéma a changé en conséquence. La CI ne rencontre pas ce cas, chaque exécution partant d'un runner vierge.

La montée a aussi permis de sortir de `domibus/`, répertoire non versionné et recréé à chaque réinitialisation, les réglages dont le dépôt dépend : niveaux de journalisation et mode de sécurité sont désormais déclarés dans `docker-compose.yml`, via `LOGGER_LEVEL_*` et `SERVER_INIT_PROPERTIES`.

## Lire les routes d'administration à la source

La console n'expose ni OpenAPI ni documentation : la documentation technique 5.2 ne cite **aucune** route `rest/**`. Elles ne sont donc pas garanties, mais on peut les vérifier dans le code plutôt que de les tester à l'aveugle : [le code de Domibus](https://code.europa.eu/edelivery/domibus) est public, et les contrôleurs `Core/Domibus-MSH/src/main/java/eu/domibus/web/rest/*Resource.java`, au tag de la version visée, les déclarent toutes.

C'est ainsi qu'on a découvert le principal changement de cette montée : la 5.2 préfixe chaque route par le rôle qu'elle exige (`rest/public/…`, `rest/internal/user/…`, `rest/internal/admin/…`). Aucune des routes utilisées en 5.0.4 n'est restée identique.

Seules les routes `ext/**` sont contractuelles et documentées. L'application n'en utilise aucune : elle ne communique avec la passerelle que par le plugin WS, et le point d'accès de son correspondant vient du Data Service Directory (voir [oots_context.md](oots_context.md)).

La même méthode dit si un plugin tourne sur une version donnée : la réponse se lit dans le POM de l'artefact et dans le comparatif des deux tags du dépôt public, sans déployer le plugin pour voir. C'est ainsi qu'a été tranché le cas du plugin REST ci-dessous.

## Évolutions possibles

| Piste | Apport |
| --- | --- |
| Adopter le **Domibus REST Plugin**, que l'image installe déjà | Du JSON au lieu du SOAP, voir la section suivante |
| Le profil de sécurité `ecdsa` | Annoncé, non disponible : seul `rsa` existe en 5.2.2 |

## Le Domibus REST Plugin

L'image `domibus-tomcat10:5.2.2-JEE10` installe le [Domibus REST Plugin](https://docs.edelivery.tech.ec.europa.eu/domibus/5.2/#restplugin) : `domibus-default-rest-plugin-1.0.0.3.jar` est copié dans `./domibus/plugins/lib`, et l'image MySQL crée ses tables `REST_PLUGIN_TB_*` sur une base neuve (`rest-plugin-mysql.sql`, qu'elle n'exécute pas sur une base existante : lors de la reprise d'un serveur, on l'exécute à la main). En 5.2, il ne pouvait pas tourner : son [POM](https://ec.europa.eu/digital-building-blocks/artifact/repository/eDelivery/eu/domibus/domibus-rest-plugin/1.0/domibus-rest-plugin-1.0.pom) déclare `domibus 5.2.1-JEE10` comme parent, et dépend d'une API du cœur que la 5.2 n'avait pas. Ce blocage n'existe plus en 5.2.2.

L'application n'utilise pas ce plugin et communique avec la passerelle par le plugin WS, qui sait déjà la notifier (voir [domibus_context.md](domibus_context.md#comment-oots-france-utilise-domibus)). Passer au plugin REST apporterait du confort (du JSON au lieu du SOAP, une enveloppe de moins à construire), mais obligerait à réécrire `app/parsers/`, `DomibusClient` et leurs spécifications.

> [!IMPORTANT]
> Sur une base neuve de la 5.2.2, le filtre du plugin REST est placé **avant** celui du plugin WS, sans critère de routage ; sur une base reprise de la 5.2, il est en dernier. En tête, il prend tous les messages entrants et le plugin WS n'est plus notifié. L'échange AS4 aboutit pourtant (le journal montre un `ACKNOWLEDGED` puis un `RECEIVED`), mais `listPendingMessages` ne renvoie rien et la requête se termine sur un 504 ; seul le `pluginType` du message reçu révèle la cause. `scripts/configure_domibus.sh` replace donc `backendWSPlugin` en tête à chaque exécution, par l'API `rest/internal/admin/messagefilters`, ce que fait aussi la page « Message Filter » de la console.

> [!IMPORTANT]
> Après toute montée de version, lancez le test de bout en bout : il exerce la chaîne réelle, alors que la suite unitaire simule le transport, et dit en une exécution si le contrat est respecté. Voir [test_e2e.md](test_e2e.md).
