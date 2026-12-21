# Contexte Domibus — comprendre la brique eDelivery

> Ce document explique ce qu'est Domibus, comment il est configuré ici et comment OOTS-France s'en sert. Les autres sujets sont traités ailleurs :
>
> | Pour… | Voir |
> | --- | --- |
> | le contexte métier OOTS, le modèle « quatre coins » | [oots_context.md](oots_context.md) |
> | un sigle ou un terme du domaine (DSD, EDM, requêteur…) | [glossaire.md](glossaire.md) |
> | installer Domibus et le configurer en une commande | [README](../README.md) |
> | refaire cette configuration à la main dans l'interface (Plugin User, certificats, PMode) | [configurer_domibus_via_l_interface.md](configurer_domibus_via_l_interface.md) |
> | les propriétés de `domibus.properties`, l'API des plugins, la sécurité | [Documentation technique Domibus 5.2](https://docs.edelivery.tech.ec.europa.eu/domibus/5.2/) |

## Qu'est-ce que Domibus ?

[Domibus](https://ec.europa.eu/digital-building-blocks/wikis/display/DIGITAL/Domibus) est une application web Java (Tomcat), libre et financée par la Commission européenne, qui implémente **eDelivery**. Elle joue le rôle de **point d'accès AS4** (*access point*) : elle signe, chiffre, transmet, reçoit et accuse réception des messages ebMS3/AS4, et garantit l'auditabilité des échanges. La grande majorité des États membres OOTS l'utilisent, et bénéficient donc du support technique de la Commission.

Domibus occupe les positions C2 et C3 du modèle « quatre coins » : il transporte les messages. L'application OOTS-France reste du côté métier (elle agit pour le compte de C1 ou de C4 selon le sens de l'échange) et ne parle jamais AS4 directement ; elle soumet et récupère ses messages auprès de son Domibus local, qui assure le transport transfrontalier.

Version utilisée ici : **5.2.2-JEE10** (images Docker officielles déclarées dans `docker-compose.yml`), sur Tomcat 10.1, Java 21 et MySQL 8.4. Le choix de cette version et ce qu'elle a changé sont expliqués dans [versions_domibus.md](versions_domibus.md).

## Concepts clés

- **PMode** (*Processing Mode*) : le fichier de configuration central. Sans PMode chargé, Domibus rejette tout message.
- **Partie** (*party*) : une passerelle identifiée dans le PMode par un `partyId`, un `partyIdType` et un endpoint **MSH** (*Message Service Handler*), l'URL où elle reçoit les messages AS4. Nos correspondants (les autres États membres) sont des parties.
- **Keystore / truststore** : le keystore contient les clés privées avec lesquelles notre Domibus signe et déchiffre ; le truststore contient les certificats des parties auxquelles on fait confiance.
- **Mode de sécurité et alias** : depuis 5.1, Domibus sait décrire la cryptographie d'une *leg* par un profil nommé, et le PMode la désigne ainsi (`profile="rsa"`) ; les attributs `policy` et `signatureMethod` du schéma 5.2 ne sont gardés que pour importer d'anciens PMode. La passerelle du dépôt **n'active pas les profils de sécurité** (`domibus.security.profiles.active=false`), parce que le truststore que la Commission publie sur le Technical Support Dashboard contient **un alias simple par partie**, en minuscules : `ap_fr_01`, `ap_es_01`, `oots_test_platform`…, et de même en production, `ap_mt_prod`, `ec-oots-lcm` (relevés le 2026-09-23). Or les profils cherchent le certificat d'un correspondant sous `<partie>_rsa_sign` et `<partie>_rsa_encrypt` (lu dans `SecurityProfileServiceImpl` du WAR 5.2 livré avec le dépôt). Chargé tel quel avec les profils, ce truststore ne donne aucun certificat pour aucune partie : les profils sont désactivés pour cette seule raison. Le [chapitre 4.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931) n'impose pas les profils et admet un certificat unique : son § 6, qui fixe la version du protocole à `1.15`, note que « *for initial deployment, the same certificate will be used for signing and encryption* ». Son § 4.2 en fait un « *MUST* » pour l'eDelivery AS4 1.16, en raison des limites de certains logiciels de point d'accès. Les profils accepteraient aussi ce certificat, rangé sous deux alias. La sécurité de message de l'[eDelivery AS4 1.15](https://ec.europa.eu/digital-building-blocks/sites/display/DIGITAL/eDelivery+AS4+-+1.15) est `rsa-sha256`, `aes128-gcm` et `rsa-oaep`, celle que Domibus applique avec ou sans profils. Sans profils, un seul alias par partie :

  | Fichier | Alias | Rôle |
  | --- | --- | --- |
  | keystore | `AP_FR_01`, celui que `domibus.security.key.private.alias` nomme dans `docker-compose.yml` | notre clé privée, qui signe et déchiffre |
  | truststore | le nom de la partie au PMode | le certificat du correspondant, qui vérifie sa signature et chiffre vers lui |

  Les alias d'un keystore Java ne distinguent pas la casse : `ap_fr_01` désigne la partie `AP_FR_01`. Un alias absent fait échouer la signature ou le chiffrement, sans autre symptôme qu'un message jamais acquitté. `scripts/generate_certificates.sh` produit les deux entrées du poste de développement ; sur un serveur, les correspondants sont dans le truststore du Technical Support Dashboard, voir [deploiement.md](deploiement.md#raccorder-la-passerelle-à-lacceptation).

  > [!IMPORTANT]
  > **Renommer la partie rend obsolètes le keystore et le truststore**, puisque son nom est l'alias des deux ; il faut aussi renommer `domibus.security.key.private.alias` dans `docker-compose.yml`, qui donne ce nom à la JVM. `scripts/configure_domibus.sh` lit le nouveau nom dans `DOMIBUS_SENDER_ID` de `.env.oots`, mais ce qu'il charge par défaut ne connaît que l'ancien : le PMode d'exemple ne déclare que `AP_FR_01`, et `scripts/generate_certificates.sh` ne génère qu'une clé `AP_FR_01`. Sous un autre nom, le script refuse le PMode et ne charge pas le keystore. Après un renommage, relancez-le donc avec un PMode et des stores faits pour le nouveau nom, par `PMODE_FILE` et `KEYSTORE_TRUSTSTORE_DIR` ; `scripts/generate_certificates.sh`, renommé lui aussi, en génère dans un répertoire, une fois supprimés le keystore et le truststore qu'il [refuse d'écraser](configurer_domibus_via_l_interface.md#configurer-les-certificats).
- **Référence au certificat de signature** : notre passerelle joint son certificat à chaque message qu'elle signe, dans un `wsse:BinarySecurityToken` X509v3 que la signature désigne par `DirectReference` (`domibus.security.signature.keyIdentifier` dans `docker-compose.yml`). Sans profils, Domibus 5.2 construit la politique WS-Security de ces seules propriétés et ignore le fichier que l'attribut `policy` du PMode nomme ; or sa valeur par défaut, `IssuerSerial`, ne désigne le certificat que par son émetteur et son numéro de série, sans le joindre. Un correspondant qui applique la politique `eDeliveryAS4Policy_BST` du PMode du Technical Support Dashboard refuse alors tout message en `EBMS:0103` « *X509Token: An incorrect X.509 Token Type is detected* » ; c'est arrivé avec la Pologne le 2026-10-07. Le § 3.2.6 de l'[eDelivery AS4 1.15](https://ec.europa.eu/digital-building-blocks/sites/display/DIGITAL/eDelivery+AS4+-+1.15) laisse le choix de la référence, mais note que « *BinarySecurityToken is the most widely implemented option for security token references in AS4 implementations* ». Le chiffrement garde `IssuerSerial` pour désigner le certificat du correspondant, et `pkipath` reste à `false` : le jeton contient le certificat seul, sans sa chaîne.
- **MPC** (*Message Partition Channel*) : la file dans laquelle les messages attendent d'être récupérés, avec sa politique de rétention.
- **Utilisateur console vs Plugin User** : les comptes « Users » servent à l'interface web d'administration ; les comptes « Plugin Users » servent aux applications clientes (comme OOTS-France) pour s'authentifier sur les API. Les deux jeux d'identifiants sont indépendants.
- **Plugins** : Domibus expose ses messages aux applications métier via des plugins — ici le **WS plugin** (SOAP, namespace `http://eu.domibus.wsplugin/`). Les plugins JMS et filesystem existent mais ne sont pas utilisés ; il existe aussi un plugin REST, que l'image 5.2.2 installe et que l'application n'utilise pas (voir [versions_domibus.md](versions_domibus.md#le-domibus-rest-plugin)).
- **Filtres de message** (*message filters*) : une liste ordonnée qui décide quel plugin est notifié d'un message entrant. Le premier filtre dont les critères de routage correspondent l'emporte, et un filtre sans critère correspond à tout. L'image 5.2.2 installe le plugin REST à côté du plugin WS : `scripts/configure_domibus.sh` replace `backendWSPlugin` en tête à chaque exécution, ce que fait aussi la page « Message Filter » de la console : voir [versions_domibus.md](versions_domibus.md#le-domibus-rest-plugin).

## Comment OOTS-France utilise Domibus

Tout passe par `DomibusClient` (la liste des parties du PMode, par `DomibusPartiesClient`), en HTTP Basic avec les identifiants du Plugin User (`oots_ci`, `DomibusClient::LOGIN`, et `DOMIBUS_PASSWORD`).

| Canal | Opération | Usage |
| --- | --- | --- |
| SOAP `…/services/wsplugin/submitMessage` | `submitMessage` | Soumettre un message ebMS sortant (requête ou réponse de justificatif) |
| SOAP `…/services/wsplugin/listPendingMessages` | `listPendingMessages` | Lister les messages entrants en attente (filtrables par `conversationId`) |
| SOAP `…/services/wsplugin/retrieveMessage` | `retrieveMessage` | Récupérer un message entrant par son `messageID` |
| SOAP `…/services/wsplugin/getMessageErrors` | `getMessageErrors` | Lire les erreurs que la passerelle a consignées en tentant d'envoyer une requête émise, une par tentative |
| SOAP `…/services/wsplugin/getStatusWithAccessPointRole` | `getStatusWithAccessPointRole` | Lire le statut d'un message de test que la France a envoyé, rôle `SENDING` |
| SOAP `…/services/wsplugin/getMessageErrorsWithAccessPointRole` | `getMessageErrorsWithAccessPointRole` | Lire les erreurs d'un message de test vers `AP_FR_01` elle-même, rôle `SENDING` : vers toute autre partie, elles se lisent par `getMessageErrors`, sans rôle, pour obtenir le refus que le correspondant signale sous `RECEIVING` |
| REST `GET …/ext/party` | — | Lister les parties du PMode chargé, par pages de cent (`pageStart` est un décalage, `pageSize` vaut dix si on ne dit rien) |
| REST `GET …/ext/truststore/entries` | — | Lister les certificats du truststore chargé, leur alias et leur sujet, d'une seule liste, sans pagination ; ouverte à `ROLE_ADMIN` et `ROLE_AP_ADMIN` ([`TruststoreExtResource`](https://code.europa.eu/edelivery/domibus/-/blob/5.2.2-JEE10/Core/Domibus-MSH-ext-services-delegate/src/main/java/eu/domibus/ext/rest/TruststoreExtResource.java)) |

**La passerelle appelle l'application** : le plugin WS pousse une notification vers `POST /domibus/notifications` dès qu'un message arrive pour nous, et à chaque changement de statut d'un message, ce qui indique entre autres qu'une requête émise n'a pas atteint son destinataire (voir [plus bas](#échec-de-remise-dune-requête)). La route accuse réception et met le traitement en file ; le travail de fond appelle alors `retrieveMessage` et oriente le message selon son action ebMS. Les enveloppes SOAP sortantes sont des gabarits d'`app/templates/` ; les réponses sont lues en XPath par `app/parsers/`.

> [!IMPORTANT]
> Avant de déboguer :
>
> - **`retrieveMessage` consomme le message** : une fois récupéré, il n'est plus « pending » et disparaît de la file. Un second appel ne le retrouve donc pas.
> - **`DomibusClient` ne rejoue un appel à la passerelle que s'il n'est pas parti** : chaque appel, plugin WS comme lectures REST, abandonne après 30 s sans rien recevoir, qu'il s'agisse de la connexion ou de la réponse (`DomibusClient::TIMEOUT`). Il retente deux fois, après 0,5 s puis 1 s, une connexion refusée ou qui ne s'établit pas. Un `POST` parti n'est jamais rejoué, que la réponse tarde ou que la connexion se coupe : un `submitMessage` accepté produit un message ebMS, qu'un second envoi doublerait, et un `retrieveMessage` qui a répondu a effacé son message ; le ramassage périodique redemande ce que la passerelle conserve encore. Les lectures REST (`GET`) sont rejouées sur toute coupure. Chaque nouvelle tentative écrit un avertissement au journal applicatif, qui nomme l'opération (le chemin de l'URL), le rang de la tentative et la cause ; une réponse française dont on ignore si la passerelle l'a acceptée a sa propre ligne au [journal des échanges](journal_des_echanges.md#les-quatre-types-dexploitation).

C'est le [*Push to Backend*](https://docs.edelivery.tech.ec.europa.eu/domibus/5.2/#_push_to_backend) du plugin WS : la passerelle appelle `receiveSuccess` ou `messageStatusChange` sur une URL de l'application, en SOAP, et non par un webhook REST.

`scripts/configure_domibus.sh` le configure. L'adresse qu'il écrit est `http://web:<PORT_OOTS_FRANCE>/domibus/notifications` : le nom du service sur le réseau docker, et le port que `web` **écoute**, qui est aussi celui qu'il publie sur l'hôte. Le script le lit dans `.env`, à moins qu'on ne le lui passe.

> [!WARNING]
> **Une passerelle configurée sur un autre port perd les réponses sans que l'application le sache.** Le cas se présente dans un worktree, dont `scripts/worktree.sh` décale les ports : une passerelle configurée avant le décalage pousse ses notifications vers un port où plus rien n'écoute. La requête part, rien ne revient, et la page qui suit l'échange reste indéfiniment « en cours ». Seule la passerelle en garde une trace : les tentatives épuisées lèvent une alerte dans sa console d'administration, `wsplugin.push.alert.active` étant activée (voir plus bas). OOTS-France ne reçoit aucun appel, n'a donc rien à journaliser, et aucun de ses écrans ne montre cette alerte. Pour corriger la configuration, relancez `scripts/configure_domibus.sh notification` puis `docker compose restart domibus` ; `scripts/ci/diagnose_domibus.sh` compare l'adresse configurée à celle du `.env` et signale l'écart.

**L'application répond comme le prévoit le contrat du backend**, lu dans le source au tag [`5.2.2-JEE10`](https://code.europa.eu/edelivery/domibus/-/tree/5.2.2-JEE10) :

- **une notification qu'elle sait lire est acquittée** par le statut `200` et, en `application/soap+xml`, une enveloppe SOAP 1.2 au `Body` vide : toutes les opérations de `BackendInterface` sont requête/réponse, et leur message de sortie ne contient aucune part ([`BackendService.wsdl`](https://code.europa.eu/edelivery/domibus/-/blob/5.2.2-JEE10/Plugin-WS/Domibus-default-ws-plugin-backend-ws-stubs/src/main/resources/schemas/BackendService.wsdl)). La passerelle la marque alors `SENT`, sans reprise ni alerte (`WSPluginMessageSender`) ;
- **une notification qu'elle ne sait pas lire est refusée** par un `soap:Fault` SOAP 1.2 de code `env:Sender`, avec le statut `400` que le [binding HTTP de SOAP 1.2](https://www.w3.org/TR/soap12-part2/) (§ 7.5.2.2, Table 20) associe à ce code, et rien n'est mis en file ;
- **ce refus est rejoué quoi qu'on réponde** : toute exception du dispatch, quel qu'en soit le statut, passe par la reprise de la règle puis par `SEND_FAILURE` et l'alerte (`WSPluginMessageSender`, `catch (Throwable)` → `WSPluginBackendReliabilityService`). L'application répond donc toujours de la même façon.

> [!CAUTION]
> **Une réponse `text/html` fait considérer comme échouée une notification que l'application a traitée.** Le plugin appelle le backend par un `Dispatch.invoke` CXF bidirectionnel (`WSPluginDispatcher`), et CXF refuse une réponse `text/html` sans l'analyser. Un `head :ok` de Rails produit une telle réponse, car le plugin envoie `Accept: */*`, qu'Action Pack interprète comme `:html`. La passerelle rejoue alors la notification, et chaque rejeu d'un `receiveSuccess` rappelle `retrieveMessage` sur un message déjà effacé (`BUS-059`). `e2e.yml` vérifie après le scénario qu'aucune notification n'a échoué.

> [!IMPORTANT]
> **L'API ne permet pas de définir les règles.** `wsplugin.push.rules` est marquée non modifiable : elle n'existe que dans `plugins/config/ws-plugin.properties`, à l'intérieur du volume monté, et ne prend effet qu'au **redémarrage** de la passerelle. Les interrupteurs (`enabled`, `auth`) sont modifiables à chaud.
>
> La règle ne filtre volontairement **aucun destinataire** : les messages qui nous arrivent en ont deux différents (l'identifiant de la passerelle sur une requête entrante, celui du requêteur sur la réponse qui lui revient), et une règle par valeur en oublierait forcément un.

**Seul `retrieveMessage` marque un message comme téléchargé** : comme le PMode d'exemple définit `retention_downloaded="0"`, la passerelle n'efface le message qu'après sa récupération par l'application. `wsplugin.push.markAsDownloaded` n'y change rien : le plugin ne le lit que pour une notification `SUBMIT_MESSAGE` (`WSPluginMessageSender`, seule lecture dans `Plugin-WS` au tag `5.2.2-JEE10`), que la règle `oots` n'émet pas, et le script ne le définit pas.

Il reste le cron du répartiteur, `wsplugin.dispatcher.worker.cronExpression`, qui vaut **une minute** par défaut, ce qui explique la latence observée : elle ne vient pas du réseau. Le script le réduit à cinq secondes.

### Échec de remise d'une requête

Une requête que le point d'accès du correspondant refuse (son PMode ne connaît pas la France, il n'accepte pas sa signature) ou qu'il ne reçoit pas (il est injoignable) n'est pas abandonnée tout de suite. Domibus 5.2.2 consigne dans son *Error Log* le code ebMS de la tentative, passe le message en `WAITING_FOR_RETRY`, le rejoue autant que le PMode le prévoit, et ne le déclare `SEND_FAILURE` qu'une fois les reprises épuisées : un refus du distant n'abrège pas les reprises. À chaque changement, le plugin notifie `messageStatusChange`, qui ne contient que l'identifiant du message et son statut ; la cause se lit à part, par `getMessageErrors`. Ce comportement est lu dans le source au tag [`5.2.2-JEE10`](https://code.europa.eu/edelivery/domibus/-/tree/5.2.2-JEE10) (`UpdateRetryLoggingService`, `UserMessageLogDefaultService.updateUserMessageStatus`, `BackendService.xsd`) ; le détail est dans [OOTS-247](https://linear.app/pole-api/issue/OOTS-247).

Le code du refus n'apparaît pas toujours sous le rôle attendu. Un point d'accès Domibus refuse dans une **faute SOAP** : la passerelle consigne alors deux erreurs pour la même tentative. Le `eb:Error` reçu, sous le rôle `RECEIVING` (`FaultOutHandler#handleFault`), est horodaté par le signal du distant ; son propre `EBMS:0005` « *Error dispatching message to …* », sous `SENDING` (`MSHDispatcher#dispatch`, `ReliabilityChecker#handleEbms3Exception`), est horodaté par l'horloge de la passerelle. L'horodatage ne permet donc pas de départager les deux rôles. Un refus renvoyé dans un signal ordinaire est consigné sous `SENDING` avec le code du distant (levé par `ResponseHandler#getResponseStatus`, consigné par `ReliabilityChecker#handleEbms3Exception`). Le seul autre auteur du rôle `RECEIVING` est le `FaultInHandler` du côté qui reçoit : dans la boucle de bout en bout, où une passerelle est les deux correspondants, il consigne le refus qu'il renvoie lui-même. `getMessageErrors` renvoie les deux rôles ; la France retient la dernière erreur que le correspondant a signalée, et à défaut la dernière que la passerelle a consignée (`MessageErrorsParser#cause`). Constaté le 2026-10-06 sur le serveur d'acceptation : un `EBMS:0003` lituanien que la lecture du seul rôle `SENDING` ramenait à des `EBMS:0005`.

La règle ne s'applique qu'une fois par requête, ce qui suffit ici. `WAITING_FOR_RETRY` n'est notifié qu'au premier échec : les reprises laissent le statut inchangé, et `BackendNotificationService#notifyOfMessageStatusChange` ne notifie pas un statut qui ne change pas. Les deux entrées de cette première tentative sont alors déjà validées : chacune est écrite dans sa propre transaction (`ErrorLogServiceImpl#createErrorLog`, `REQUIRES_NEW`), pendant l'envoi, avant que `ReliabilityService#handleReliability` ne passe le message en `WAITING_FOR_RETRY` et ne notifie.

| Notification | Ce que la France en fait |
| --- | --- |
| `receiveSuccess` | Récupère le message et le traite (`ProcessIncomingMessageJob`) |
| `messageStatusChange` en `WAITING_FOR_RETRY`, sur une requête qu'elle a émise | Lit la cause des tentatives, définie au paragraphe précédent. Si c'est l'un des quatre codes par lesquels un point d'accès refuse un message à cause de sa configuration (`EBMS:0001`, `EBMS:0003`, `EBMS:0010`, `EBMS:0101`, `DeliveryError::CONFIGURATION_REFUSALS`), l'échange est clos en `failed` immédiatement, à titre **présumé** : une réponse du correspondant qui a corrigé son PMode pendant les reprises peut encore le régler. Pour tout autre code, dont `EBMS:0005`, la France attend le verdict |
| `messageStatusChange` en `SEND_FAILURE`, sur une requête qu'elle a émise | Clôt l'échange en `failed`, définitivement, et remplace la présomption qu'il avait : la sienne, ou celle du balayage d'expiration, dont l'`EDM:ERR:0005` attribuait un silence au correspondant qui n'avait rien reçu |
| Tout autre statut, et `sendSuccess`, `sendFailure`, `receiveFailure` | Accuse réception, et rien d'autre |

Aucune de ces deux clôtures n'a de code `EDM:ERR:*` : les huit du chapitre 4.5.3 sont ceux d'un serveur qui traite une requête. La raison affichée dans la console cite le code ebMS et le détail de cette cause, que l'équipe OOTS-France devrait sinon lire dans l'*Error Log*. L'échange se retrouve par l'identifiant que la passerelle a donné à la requête, conservé dans `Exchange#request_message_id`. Une notification sur un identifiant que la France ne rattache à aucune requête émise (une réponse qu'elle a elle-même envoyée, notamment) est consignée au journal applicatif, puis ignorée.

La France écoute `messageStatusChange` plutôt que `sendFailure`, car le plugin n'émet `sendFailure` que si l'`errorHandling` référencé par le leg du PMode définit `businessErrorNotifyProducer="true"` (faux dans le PMode d'exemple, et le PMode d'acceptation est celui de la Commission), et cette notification ne dit rien des tentatives. `messageStatusChange` est émis sans condition : la règle `oots` déclare donc les deux types `MESSAGE_STATUS_CHANGE,RECEIVE_SUCCESS`, et le PMode n'est pas touché.

### Messages de test

Le service de test du [chapitre 4.7 §3.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931) — service `http://docs.oasis-open.org/ebxml-msg/ebms/v3.0/ns/core/200704/service`, action `…/200704/test`, leg `testServiceCase` — permet à l'[espace d'administration](espace_administration.md#les-points-daccès) de tester un correspondant. D'après le source au tag [`5.2.2-JEE10`](https://code.europa.eu/edelivery/domibus/-/tree/5.2.2-JEE10), la passerelle :

- accepte le message de test du plugin WS comme n'importe quel message, et le soumet aux mêmes contrôles de PMode. La France lui donne pour `originalSender` et `finalRecipient` les valeurs que la passerelle donne à son propre message de test (`…:unregistered:C1` et `…:C4`, `testservicemessage.json`), et la charge utile et la conversation de ce même message (`<hello>world</hello>` en pièce jointe `cid:message`, conversation `1`, [`TestService.createSubmission`](https://code.europa.eu/edelivery/domibus/-/blob/5.2.2-JEE10/Core/Domibus-MSH/src/main/java/eu/domibus/core/message/testservice/TestService.java)) : un point d'accès qui refuse un message sans pièce jointe reçoit ainsi la même pièce jointe que celle de la console ;
- ne le rejoue pas (`UpdateRetryLoggingService`) : son statut est `ACKNOWLEDGED`, `ACKNOWLEDGED_WITH_WARNING` ou `SEND_FAILURE` dès la première tentative ;
- n'envoie aucune notification à son sujet : `messageStatusChange` n'est pas émis pour un message de test (`UserMessageLogDefaultService.updateUserMessageStatus`), et `domibus.message.test.notification` vaut `false`. Il faut donc **lire** le statut et les erreurs. Le statut se lit avec le rôle : tester `AP_FR_01` depuis la pile locale, où la passerelle est les deux correspondants, met deux fois le même identifiant dans sa base, et les formes sans rôle lèvent `DuplicateMessageException`. Les erreurs se lisent sans rôle, parce qu'un refus du correspondant est consigné sous `RECEIVING` (voir plus haut), et sous `SENDING` seulement quand la forme sans rôle est refusée ;
- efface son historique de tests vers une partie à chaque test lancé depuis sa console vers elle (`TestService.deleteSentHistory`), et `getStatus` répond alors `NOT_FOUND` : la France conserve donc elle-même le dernier test de chaque partie ;
- conserve sans le transmettre à l'application un message de test qu'un correspondant envoie à la France, comme l'[ebMS 3.0 Core §5.2.2.8](http://docs.oasis-open.org/ebxml-msg/ebms/v3.0/core/os/ebms_core-3.0-spec-os.html) le veut.

### Notification qui n'aboutit pas

La règle définit `retry=60;5;CONSTANT`, dont le format est documenté dans le fichier de propriétés livré : `retryTimeout;retryCount;(CONSTANT - SEND_ONCE)`. Cela fait cinq tentatives sur soixante minutes : une application arrêtée moins d'une heure ne perd rien.

Passé ce délai, la passerelle cesse d'essayer. Le message **reste récupérable** : seul notre `retrieveMessage` le marque comme téléchargé, et le PMode le conserve `retention_undownloaded="3600"` minutes, soit deux jours et demi. `CollectPendingMessagesJob` ne couvre que cette fenêtre, en redemandant la liste toutes les deux minutes.

> [!IMPORTANT]
> **`wsplugin.push.alert.active` vaut `false` par défaut**, et l'épuisement des tentatives ne produit alors aucune alerte. Le script l'active : l'alerte apparaît dans la console d'administration sans configuration supplémentaire. L'envoi par courriel demanderait en plus un SMTP et les adresses `domibus.alert.sender.email` et `domibus.alert.receiver.email`, `domibus.alert.mail.sending.active` étant lui aussi désactivé par défaut.

## Le PMode d'exemple

[`exemples/configuration_PMode_Domibus.xml`](../exemples/configuration_PMode_Domibus.xml) est le PMode à charger en développement. Il déclare une **unique partie, `AP_FR_01`, placée des deux côtés de l'échange** : notre Domibus dialogue donc avec lui-même, volontairement : on joue ainsi tout le cycle requête → réponse en local, sans seconde instance distante ni autre État membre. En conséquence, le même certificat auto-signé sert de keystore *et* de truststore, sous le même alias `AP_FR_01` (Domibus doit faire confiance à son propre certificat), et un message émis revient par la file d'entrée du même Domibus.

Le reste du fichier règle :

| Élément | Ce qu'il configure |
| --- | --- |
| `<mpcs>` | Rétention : `retention_downloaded="0"` (message téléchargé effacé aussitôt), `retention_undownloaded`, `retention_sent_success` et `retention_sent_failure` à `3600`, en **minutes**, soit 2,5 jours. Les **métadonnées** sont conservées après le message : `delete_message_metadata="false"` et `retention_metadata_offset="525600"` les gardent douze mois, comme l'impose l'article 17 ; le [journal des échanges](journal_des_echanges.md) les relie aux traces applicatives |
| `<parties>` | Le schéma de nommage OOTS des identifiants et l'endpoint MSH d'`AP_FR_01` (`http://localhost:8080/domibus/services/msh`). Le [chapitre 4.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931) permet la forme `urn:oasis:names:tc:ebcore:partyid-type:unregistered:[code pays]` et impose que le `PartyId` comme son `type` soient traités **en respectant la casse** |
| `<roles>` / `<meps>` / `<agreements>` | Rôles initiateur/répondeur, modèle d'échange « oneway » en « push », et un accord vide (champ imposé par le schéma) |
| `<properties>` | Rend obligatoires `originalSender` et `finalRecipient` sur chaque message (`fourCornersPropertySet`) |
| `<securities>` | Signature **et** chiffrement, décrits par le profil `rsa`, seulement par son nom : les alias viennent du mode de sécurité, voir « Mode de sécurité et alias » plus haut |
| `<errorHandlings>` | L'erreur est renvoyée en réponse, sans notification à quiconque d'autre |
| `<services>` / `<actions>` | Le service `queryManager` et ses actions `executeQueryRequest` / `executeQueryResponse` / `exceptionResponse` (les messages OOTS, cf. [oots_context.md](oots_context.md)), plus un `testService` de connectivité, que déclenche le bouton « avion en papier » de la console |
| `<as4>` | Fiabilité : `retry="12;4;CONSTANT"`, qui se lit `retryTimeout;retryCount;stratégie`, soit quatre reprises dans une fenêtre de douze minutes (`ReceptionAwareness.init`) ; détection des doublons, accusés de réception signés (non-répudiation) |
| `<splittingConfigurations>` | Découpage des gros messages : fragments de 20 Mo compressés, réassemblage sous 24 h |
| `<legConfigurations>` | Combine les éléments ci-dessus par type d'échange : `ootsRequestLeg`, `ootsResponseLeg` (sans compression, contrairement à la requête), `ootsErrorLeg`, `testServiceCase` |

## Spécificités de l'installation locale

Particularités que le README ne mentionne pas :

> [!IMPORTANT]
> **Deux URLs désignent le même Domibus.** Depuis le conteneur `web`, `DOMIBUS_BASE_URL` vaut `http://domibus:8080/domibus` (réseau interne docker) ; depuis un navigateur sur la machine hôte, la console est sur `http://localhost:${PORT_DOMIBUS}/domibus`. Les confondre est la cause la plus courante des erreurs de connexion.

- **Le répertoire `./domibus/`** est monté comme répertoire de configuration du conteneur (`/data/tomcat/conf/domibus`) : `domibus.properties`, `keystores/`, `plugins/`, `policies/`, `logback.xml`. Le fichier `.configured` indique que le script de premier démarrage de l'image a déjà tourné : Domibus ne refait donc pas son initialisation, même après recréation du conteneur.
- La configuration Domibus de **production** française (Ansible, durcissement système) se trouve hors de ce dépôt.

### Modifier une propriété

Les propriétés se règlent dans `domibus/domibus.properties` ; la [documentation Domibus 5.2](https://docs.edelivery.tech.ec.europa.eu/domibus/5.2/) en donne le sens.

> [!IMPORTANT]
> Ce répertoire est recréé par l'image à chaque réinitialisation : une propriété qu'on y modifie est perdue à la première réinitialisation. Pour conserver un réglage, déclarez-le dans `SERVER_INIT_PROPERTIES`, au service `domibus` de `docker-compose.yml` : l'image l'injecte dans la JVM, et il l'emporte alors sur le fichier.

### Lire les journaux

Le conteneur `domibus` tourne avec le pilote de journalisation `none` (voir `docker-compose.yml`), ses journaux étant assez verbeux pour saturer le disque en production : `docker compose logs domibus` ne renvoie donc rien. Ils restent lisibles dans le conteneur, et `make logs-domibus` les affiche en continu.

Le niveau de détail se règle dans `domibus/logback.xml`, relu automatiquement toutes les 10 secondes, sans redémarrage. Passer `org.apache.cxf` à `INFO` y fait apparaître les enveloppes SOAP échangées avec le WS plugin : c'est utile pour déboguer un rejet de message, mais très bavard.

> [!NOTE]
> Les variables `LOGGER_LEVEL_*` de `docker-compose.yml` ne sont lues qu'à la **création** de `./domibus` : elles ne fixent que les niveaux de départ d'une installation neuve.
