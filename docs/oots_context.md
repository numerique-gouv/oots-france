# Contexte OOTS — comprendre le projet

> Ce document donne à un humain ou à un agent LLM le contexte nécessaire pour travailler sur ce dépôt sans connaissance préalable d'OOTS. Pour la brique eDelivery (Domibus), voir [domibus_context.md](domibus_context.md). **Un sigle ou un terme inconnu se cherche dans le [glossaire](glossaire.md)**, qui les définit tous en une phrase.

## Qu'est-ce qu'OOTS ?

Le **Once-Only Technical System** (OOTS) est le système technique européen d'échange automatisé et transfrontalier de justificatifs entre administrations, prévu par le règlement Portail Numérique Unique / *Single Digital Gateway* (**SDG**) — [règlement (UE) 2018/1724](https://eur-lex.europa.eu/legal-content/FR/TXT/HTML/?uri=CELEX:32018R1724), applicable depuis décembre 2023. C'est l'équivalent européen du « dites-le-nous une fois » : un usager qui accomplit une démarche dans un État membre peut faire venir directement ses justificatifs depuis l'administration d'un autre État membre, sans les fournir lui-même.

### Cinématique type

1. Hans, citoyen belge, s'inscrit en master dans une université néerlandaise, qui lui demande sa licence obtenue en France.
2. Hans s'authentifie sur le site de l'université via **eIDAS** avec son identité numérique belge.
3. Le système OOTS néerlandais (*Evidence Requester*) interroge les **Common Services** pour savoir quelle institution française fournit ce justificatif et à quel point d'accès **eDelivery** envoyer la requête.
4. La requête arrive au système OOTS français (côté *Evidence Provider* — ce dépôt), qui interroge le fournisseur de données français (ex. API Diplômes).
5. OOTS France affiche le document dans un espace de prévisualisation (*Preview Space*) et recueille le consentement de Hans avant de transmettre le justificatif à l'université néerlandaise.

Le sens inverse fonctionne aussi : un fournisseur de service français demande un justificatif étranger via l'*Evidence Requester* français.

## L'écosystème technique

| Composant | Rôle |
| --- | --- |
| **[eDelivery](https://ec.europa.eu/digital-building-blocks/sites/spaces/DIGITAL/pages/467110114/eDelivery)** | Couche logique d'échange sécurisé entre États membres, fondée sur le standard [AS4](https://docs.oasis-open.org/ebxml-msg/ebms/v3.0/profiles/AS4-profile/v1.0/AS4-profile-v1.0.html) (SOAP chiffré et signé). Elle transporte les messages OOTS d'un pays à l'autre. |
| **Domibus** | Implémentation d'eDelivery (webapp Java financée par la Commission européenne) utilisée par la France et la plupart des États membres. Voir [domibus_context.md](domibus_context.md). |
| **Evidence Requester** | Composant national qui construit et envoie les requêtes de justificatifs vers les autres États membres, pour le compte d'un fournisseur de service national, puis restitue le document (ou l'erreur) reçu. |
| **Evidence Provider** | Terme des TDD pour l'organisation qui détient le justificatif, inscrite au DSD. Côté français, c'est le système qui écoute eDelivery, interprète les requêtes venues d'ailleurs, interroge les fournisseurs de données nationaux, recueille le consentement de l'usager (*Preview Space*) et renvoie le justificatif. Synonyme employé par l'équipe : « Evidence Responder » (le `responderRole` du PMode désigne, lui, un rôle de transport AS4). |
| **Common Services** | Les trois annuaires centraux alimentés par les États membres — **EB**, **DSD** et **SR**, définis au [glossaire](glossaire.md) —, interrogés avant d'émettre une requête pour savoir quel justificatif demander, à qui, et sous quelle forme il reviendra. La Commission en tient une instance, un État membre peut tenir la sienne ([chapitre 3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916)) : chaque requête part à celle que désigne son pays (`CommonServicesInstance`). |
| **[eIDAS](https://eur-lex.europa.eu/legal-content/FR/TXT/HTML/?uri=CELEX:32014R0910)** | *electronic IDentification, Authentication and trust Services* : l'authentification transfrontalière des usagers ([règlement (UE) 910/2014](https://eur-lex.europa.eu/legal-content/FR/TXT/HTML/?uri=CELEX:32014R0910), révisé par [(UE) 2024/1183](https://eur-lex.europa.eu/eli/reg/2024/1183/oj) — « eIDAS 2 » et le *wallet*). OOTS réutilise l'identité eIDAS pour que l'État qui fournit le document identifie la bonne personne. |

Chaque État membre implémente lui-même les deux côtés, *Evidence Requester* et *Evidence Provider*. L'interopérabilité est garantie par les [**Technical Design Documents (TDD)**](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/overview), la spécification exhaustive publiée par la Commission : structure des messages, comportements attendus, règles de validation.

### Le modèle des quatre coins

Un message eDelivery traverse quatre coins. Pour une requête de justificatif :

| Coin | Rôle | Dans ce dépôt |
| --- | --- | --- |
| `C1` | émetteur d'origine : l'autorité compétente pour le compte de laquelle la demande est faite | le **requêteur**, c'est-à-dire le fournisseur de service |
| `C2` | la passerelle qui émet | Domibus FR |
| `C3` | la passerelle qui reçoit | le Domibus du pays sollicité |
| `C4` | destinataire final : l'organisation qui détient le justificatif | l'*Evidence Provider*, inscrit au DSD |

Les coins qualifient le trajet d'un message : sur la réponse, ils s'inversent. L'*Evidence Requester* agit pour le compte de C1 et confie le message à C2.

Les identités de C1 et C4 voyagent dans les propriétés ebMS `originalSender` et `finalRecipient`, que `EbmsHeaderBuilder` renseigne : sur la requête, le requêteur puis le fournisseur visé ; sur les réponses, où les coins s'inversent, le `finalRecipient` puis l'`originalSender` de l'entête de la requête reçue, recopiés tels quels — valeur et `type` —, sans rien lire des corps ([README](../README.md#la-validation-croisée) pour ce que cette décision coûte quand l'entête et le corps de la requête divergent).

### Identifier une organisation

Un identifiant d'organisation ne veut rien dire seul : il faut dire de quel répertoire il provient. Ce **schéma d'identifiant** accompagne l'identifiant partout où il apparaît — le `type` des propriétés ebMS ci-dessus, le `schemeID` des `sdg:Identifier` du payload RegRep. Les TDD n'en admettent que deux formes :

| Forme | Usage |
| --- | --- |
| `urn:cef.eu:names:identifier:EAS:[Code]` | un code de la liste [EAS](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/codelists/External/EAS.gc), qui désigne le répertoire d'entreprises d'où sort l'identifiant |
| `urn:oasis:names:tc:ebcore:partyid-type:unregistered:[Code]` | repli pour une organisation hors de tout répertoire listé, suivi d'un code pays |

**Les organisations françaises sont identifiées par leur SIRET**, soit le code EAS **`0009`** (`IdentifierScheme`), hors le fournisseur, dont le schéma est de la configuration. Rien n'était à demander à la Commission pour cela : la liste EAS contient déjà les répertoires français — `0002` pour SIRENE, `0009` pour SIRET. Les identifiants eux-mêmes sont de la configuration : l'identité du fournisseur est définie par `FRENCH_PROVIDER_ID` et `FRENCH_PROVIDER_ID_SCHEME` (voir [deploiement.md](deploiement.md)), et les inscriptions des fournisseurs de service sont indexées par le SIRET de chacun.

> [!NOTE]
> Deux identités n'ont pas encore de SIRET : la plateforme intermédiaire `OOTSFRANCE`, déclarée en second agent de chaque requête, et les points d'accès eDelivery. Ces derniers ne sont d'ailleurs pas des organisations : une passerelle a un identifiant de passerelle (`AP_FR_01`, de type `urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR` dans le PMode).

### Les messages échangés

Les messages métier OOTS sont des documents XML au format de registre [**OASIS ebXML RegRep 4.0**](https://docs.oasis-open.org/regrep/regrep-core/v4.0/regrep-core-rim-v4.0.html) (namespaces `rim`, `rs`, `query`) enrichis du profil SDG (`sdg`, `http://data.europa.eu/p4s`), transportés dans des enveloppes [**ebMS3**](https://docs.oasis-open.org/ebxml-msg/ebms/v3.0/core/ebms_core-3.0-spec.html) au profil **AS4**. C'est le format des messages que construisent `app/builders/` et leurs gabarits.

Les messages échangés sont les suivants :

- `ExecuteQueryRequest` : requête de justificatif (`query:QueryRequest`) — contient la démarche (`Procedure`), le bénéficiaire (personne physique identifiée via eIDAS), le requêteur, le fournisseur visé et le type de justificatif demandé ;
- `ExecuteQueryResponse` : réponse contenant le justificatif en pièce jointe ;
- `ExceptionResponse` : réponse d'erreur RegRep ; le cas particulier `EDM:ERR:0002` (`rs:AuthorizationExceptionType`, sévérité `PreviewRequired`), accompagné du slot `PreviewLocation`, sert à rediriger l'usager vers le *Preview Space* du pays fournisseur.

L'identifiant de spécification des messages vient de `EdmSpecification`, qui connaît les **deux** versions que la France écrit ; il est placé dans le slot `SpecificationIdentifier` de chaque message et, en 2.0 seulement, dans la propriété ebMS `SpecificationId`. Quelle version viser, comment elle se choisit et ce qui sépare les deux lignes : [versions_tdd.md](versions_tdd.md).

Les messages produits se valident contre les règles Schematron officielles avec `scripts/validate_schematron.sh` (voir [README](../README.md#validation-des-messages-contre-les-règles-des-tdd)).

## Spécifications et documentation officielles

- [OOTSHUB](https://ec.europa.eu/digital-building-blocks/wikis/display/OOTS/OOTSHUB+Home) — portail du projet à la Commission européenne.
- [Technical Design Documents (TDD)](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/overview) — la spécification de référence. Chapitres principaux : architecture haut niveau, identité et eID, DSD, Evidence Broker, Semantic Repository, listes de codes, API des Common Services, et l'**EDM**, qui définit les requêtes, les réponses, les erreurs et la prévisualisation — c'est lui que référence l'identifiant de spécification des messages. S'y ajoutent les schémas XML et les règles Schematron de validation.
- [Historique des versions des TDD](https://ec.europa.eu/digital-building-blocks/sites/display/TDD/OOTS+Technical+Design+Documents+Releases) — chaque version est archivée avec son changelog.

Pour retrouver rapidement le chapitre qui traite d'une question, et les schémas, règles Schematron et listes de codes publiés avec lui : [carte_des_tdd.md](carte_des_tdd.md). Pour le code et les artefacts publiés ailleurs contre cette même spécification — par la Commission, par les États membres, par des éditeurs : [implementations_europeennes.md](implementations_europeennes.md).

Les trois messages sont alignés sur la **v2.0** (`oots-edm:v2.0`) et validés contre ses règles Schematron. Le versionnement, la cohabitation des versions sur le réseau et les préalables restant à lever sont traités dans [versions_tdd.md](versions_tdd.md).

## Histoire et état du projet

Ce dépôt est le prototype **OOTS France**, développé jusqu'à fin 2024 par la DINUM (direction interministérielle du numérique). Le projet a alors été mis en **hibernation**, les budgets étant réorientés vers le *wallet* eIDAS 2. À retenir :

- Le code couvre les échanges requête/réponse de justificatifs dans les deux sens (côté requêtant et côté fournisseur), conformes aux TDD au moment de l'arrêt.
- Depuis juillet 2026, le projet a repris : l'hibernation est terminée. La reprise a commencé par l'environnement de développement local — certificats de démonstration régénérés et Domibus configuré en boucle sur lui-même (voir [domibus_context.md](domibus_context.md)).

> [!IMPORTANT]
> Le système n'est pas homologué. En production, les fonctionnalités de requêtage restent verrouillées par la variable d'environnement `EVIDENCE_REQUEST_ENABLED` (interrupteur vérifié par `EvidenceRequestsController`) : ne pas l'activer sans homologation préalable.

## Ce que fait concrètement ce dépôt

Application **Ruby on Rails** qui joue les deux rôles nationaux d'OOTS en s'appuyant sur un Domibus adjacent. Le code et les commentaires sont en anglais, parce que le vocabulaire des TDD l'est ; la documentation et les scénarios Cucumber restent en français (voir [CLAUDE.md](../CLAUDE.md#language-english-code-french-prose)).

Le protocole OOTS fonctionne de bout en bout pour la démarche de test « vérification système » (`procedureCode=00`) — construction et lecture des messages ebMS/RegRep, dialogue avec Domibus dans les deux sens, et envoi du justificatif au demandeur. Il ne reste à faire que les raccordements au monde réel, que [Ce que ne fait pas encore ce dépôt](#ce-que-ne-fait-pas-encore-ce-dépôt) énumère.

### Côté Evidence Requester (la France demande un justificatif)

**Le contrat lui-même — routes, paramètres, corps, réponses, refus, jetons et envoi — est décrit dans [`docs/openapi.yml`](openapi.yml)**, une description OpenAPI 3.1 en français qui en est la seule description : l'application la sert à `GET /api/v1/openapi.json` et la rend en Swagger UI à `/api/docs`, et la suite confronte chaque réponse des routes à ce fichier. Ce qui suit décrit le traitement et les chapitres sur lesquels il repose.

1. Un fournisseur de service [inscrit](espace_administration.md#inscrire-un-fournisseur-de-service) appelle `POST /api/v1/evidence_requests` (`EvidenceRequestsController`), avec un corps JSON et le jeton du bénéficiaire dans l'en-tête `Authorization: Bearer`, et nulle part ailleurs. Chaque refus des cinq routes du contrat comporte un `code` stable et une phrase en français : un motif, un code, le même sur les cinq routes. La table qui lie chaque code à son statut est `RendersContractRefusals::REFUSALS`. Quand l'interrupteur `EVIDENCE_REQUEST_ENABLED` est coupé, les cinq routes refusent. Le jeton et l'interrupteur sont vérifiés avant les paramètres : un appelant non inscrit ne sait pas si ses paramètres étaient valides.

   La démarche doit être l'une de celles que l'inscription déclare, sinon rien n'est émis : le [chapitre 1 §7.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933) veut que les portails ne demandent que « *pieces of evidence that are lawful in the context of the electronic procedure that the user is executing* ». Si l'appelant ne dit rien de la prévisualisation, elle est proposée : la requête émise a alors `PossibilityForPreview` à vrai, car le [chapitre 4.5.1 §2.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932961) rend ce slot obligatoire sans lui donner de valeur par défaut. La prévisualisation n'est refusée que sous une démarche dont l'inscription déclare une dispense de prévisualisation, avec sa base légale : « *The flag is set by the ER, when such an exemption is required for the execution of the specific procedure* ».

   Sans exigence nommée, la requête contient la première exigence pour laquelle l'Evidence Broker publie un type dans le pays, et sans type nommé, le premier type publié. Si l'appelant les nomme, la requête contient ceux-là, et la demande est refusée plutôt que de se replier sur d'autres : l'[exigence 26 du chapitre 1 §2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933) laisse le choix du type à l'usager. Une requête contient une exigence : le [chapitre 4.5.1 §3.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932961) n'en permet plusieurs ensemble que si un seul type de justificatif les prouve toutes.

   Un format nommé est un code de la liste [`OOTSMediaTypes`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/codelists/OOTS/OOTSMediaTypes-CodeList.gc), que [`R-EDM-REQ-C033`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-REQ-C.sch) impose au `sdg:Format`. La requête demande la première distribution de ce format que le Data Service Directory publie pour le service retenu, avec sa langue et son modèle de données, et un format qu'il n'y publie pas est refusé sans repli, selon le [chapitre 4.5.1 §3.5](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932961) : « *only distributions which the data service is able to provide can be requested* ». Sans format nommé, la requête demande la distribution que le glossaire dit retenue par défaut, le PDF d'abord.

   Les réponses de l'usager aux questions qu'un `DSD:ERR:0005` pose avant que le DSD puisse désigner le fournisseur ([chapitre 3.1.4 §4.4.3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957)) vont à la requête au DSD, un paramètre par question. La requête émise reprend chaque classification de la réponse du DSD avec la valeur de l'usager dans son slot `EvidenceProviderClassification`. Si le DSD répond encore `DSD:ERR:0005` avec ces réponses, la demande est refusée en `502`, car la panne n'est pas dans la requête.

   Le jeton est un [**JWE**](https://datatracker.ietf.org/doc/html/rfc7516) chiffré avec la clé publique que `GET /auth/public_keys` publie sous `use: enc`. Choisissez cette clé par son `use` ([RFC 7517 §4.2](https://datatracker.ietf.org/doc/html/rfc7517#section-4.2)) et non par sa place, car la route publie à côté la clé de signature de l'envoi. Le jeton est ouvert par `BeneficiaryToken`, avec la clé privée que fournit `PRIVATE_KEY_JWK_BASE64`. Le JWS qu'il contient nomme dans son `iss` le SIRET du fournisseur de service, et sa signature est vérifiée avec le JWKS publié à l'adresse des clés que son inscription déclare. Deux jeux de clés distincts interviennent donc : celui d'OOTS-France pour ouvrir l'enveloppe, celui du fournisseur pour authentifier son contenu. La signature du jeton n'atteste que l'émetteur, jamais son droit d'agir pour le bénéficiaire déclaré.

   Ce JWKS est gardé en cache cinq minutes. Un jeton qui nomme un `kid` absent du cache le fait relire tout de suite, pour qu'une clé tout juste publiée soit acceptée, mais au plus une fois par minute et par adresse de clés, que cette relecture aboutisse ou non. La relecture a lieu avant la vérification de la signature : sans cette limite, n'importe quel appelant pourrait faire interroger le serveur de clés d'un inscrit à chaque demande. Pendant cette minute, le jeton est vérifié avec les clés en cache, donc refusé si sa clé n'y est pas.

   Le jeton ne sert qu'une fois : son `jti` est gardé par `PresentedToken`, que l'appel ait abouti ou non. Le chapitre 1 §7.9 veut le maillon national protégé « *at a level that is equivalent to or better than that provided by eDelivery Message Exchange* ».

   Le niveau de garantie du jeton est transmis tel quel : c'est la responsabilité du requêteur, au [chapitre 4.5.1 §3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932961), que le niveau écrit dans la requête soit celui de l'authentification réellement effectuée, ce qui interdit toute valeur par défaut. L'identifiant eIDAS a la forme que [`R-EDM-REQ-C040`](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932928) impose, et le sexe s'écrit dans le vocabulaire de FranceConnect+, que `BeneficiaryToken` traduit ([glossaire](glossaire.md)).
2. L'organisateur `EvidenceRequest::Fetch` résout démarche → type de justificatif → fournisseur en interrogeant les **Common Services réels** — l'Evidence Broker puis le Data Service Directory, découverts par DNS et dont les réponses signées sont vérifiées (`app/clients/common_services_*.rb`, façade `Directories::CommonServices`). Le DSD rend du même coup le point d'accès du correspondant, puisqu'OOTS n'emploie pas de SMP. La requête ebMS/RegRep est ensuite construite (`EvidenceRequestBuilder`) et soumise à Domibus (`DomibusClient`).
3. Il n'attend pas la réponse, qui revient sur une autre connexion, par un répartiteur qui tourne à son propre rythme. Un `Exchange` est ouvert et l'appelant reçoit tout de suite un `202` avec son identifiant : c'est la corrélation que décrit le [chapitre 4.10](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932922). Il reçoit aussi l'identifiant de conversation, celui de l'usager et de sa session, qu'il peut avoir fourni lui-même pour rattacher deux demandes successives.

   Les deux identifiants sont transmis parce que le [chapitre 4.4 §4.3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932919) donne à chacun son rôle (l'`ExchangeId`, qu'OOTS introduit « *to correlate all messages belonging to a single Evidence Request-Response exchange* », et le `ConversationId`, dont les messages « *MUST relate to that user* »), et parce que le [chapitre 1 §7.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933) veut qu'un maillon national « *include all data elements required for enabling logging for end-to-end correlation* ». Sans eux, un fournisseur qui traite deux usagers en même temps ne saurait pas à qui revient quoi.

   Quand la réponse arrive, le justificatif est envoyé au fournisseur de service à l'adresse de réception que son inscription déclare (`EvidenceForwarder`), dans le format que l'échange a demandé : les octets de la partie MIME de ce type, tels qu'ils sont arrivés, la conversion de format revenant au portail ([chapitre 1 §4.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933)). Chaque envoi a un en-tête `Oots-Signature`, un JWS signé avec la clé `DELIVERY_SIGNING_KEY_JWK_BASE64`, que `GET /auth/public_keys` publie sous `use: sig` à côté de la clé de chiffrement (`DeliverySignature`). Le [chapitre 1 §7.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933) exige l'authenticité du maillon national et en laisse la forme à l'État membre. Le fournisseur vérifie la signature avec cette clé, l'empreinte avec le corps reçu, et l'échange et la conversation signés avec ceux de l'adresse ; sinon, un envoi signé pour un échange pourrait être rejoué sous un autre.

   Un envoi resté sans réponse, ou qui reçoit `502`, `503` ou `504`, est retenté deux fois : il peut donc arriver plus d'une fois pour un même échange, et la [description du contrat](openapi.yml) dit ce que le fournisseur doit en faire. Chaque nouvelle tentative écrit au journal applicatif l'échange, le numéro de la tentative et la cause, jamais l'adresse du fournisseur. Un fournisseur qui ne reconnaît pas l'échange refuse l'envoi, et OOTS-France prend acte du refus. Le [chapitre 4.10 §4.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932922), informatif, veut que l'événement soit consigné pour investigation ; demander au fournisseur de refuser est une décision de ce dépôt, que le §4.1 ne demande pas.

   Dans tous les cas, envoyé ou non, le justificatif est **gardé** (`HeldEvidence`), chiffré par `ActiveRecord::Encryption` sous la clé du journal des échanges, vingt-quatre heures après son arrivée, et l'échange est `delivered` dès cette arrivée. Une inscription peut ne déclarer aucune adresse de réception. Un envoi que l'adresse déclarée refuse ou qui ne l'atteint pas, après les tentatives du même traitement, n'est pas repris plus tard et aboutit au même état. Une réponse qui n'a pas de partie du format demandé n'est pas envoyée, et l'échange se termine en échec.

   Jusqu'à l'expiration, l'état de l'échange contient `heldUntil`, et `GET /api/v1/evidence_requests/:exchange/document` (`HeldEvidencesController`, `EvidenceRequest::Withdraw`) rend le justificatif à chaque appel. Il le rend au fournisseur de service, qui le récupère avec un jeton d'appel **sans** claim `exchange` quand il ne lui a pas été envoyé, et à l'usager, à qui la carte de demande l'ouvre avec le jeton d'appel que le portail génère pour son échange : « *Any evidences that are returned in response are made available to the specific procedure end-user that issued the query for those evidences* » ([chapitre 1 §4.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933)). La récupération ne l'efface pas ; après l'expiration, il n'est plus rendu, et `EraseHeldEvidencesJob` l'efface. Le chiffrement au repos et la durée sont des décisions de ce déploiement : le chapitre 1 §7.9 ne dit rien d'un justificatif qu'une plateforme intermédiaire garde, et son §7.7 décrit une plateforme qui « *stores and makes available, on request* » des justificatifs. Les réponses et les refus de la route sont décrits dans [`openapi.yml`](openapi.yml).

   L'état de l'échange se relit à `GET /api/v1/evidence_requests/:exchange`, avec un **jeton d'appel** (`CallToken`) : signé avec la même clé que le jeton du bénéficiaire, non chiffré puisqu'il ne nomme personne, sans `jti` puisqu'une lecture ne change rien, et avec un claim facultatif qui le restreint à un échange. L'état n'est rendu qu'à l'inscrit qui a ouvert l'échange, et seulement pour un échange que la France a demandé : tout autre identifiant reçoit le même refus qu'un échange inconnu. Ces refus ne vont pas au journal des échanges, car une lecture n'est ni un échange ni une demande refusée.

   Quand le fournisseur répond dès la première requête par une liste sans justificatif (aucun ne correspond, [chapitre 4.9 §2, étape 4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935)), rien n'est envoyé : l'échange est `unmatched`, sans code d'erreur, et le portail doit en informer l'usager ([4.10 §2.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932922)).
4. Quand le fournisseur demande que l'usager voie d'abord le justificatif (l'erreur `EDM:ERR:0002` du [chapitre 4.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935), que l'appelant autorise sauf s'il refuse la prévisualisation), l'échange passe en `preview_required`. Son état rend alors l'adresse de l'espace de prévisualisation et ses descriptions, une par langue, dont le portail fait sa page de départ ([4.9 §5](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935)).

   Le portail confirme ensuite par `POST /api/v1/evidence_requests/:exchange/preview` (`PreviewConfirmationsController`), avec un jeton neuf envoyé comme celui de la demande, dont l'`iss` est le SIRET qui a ouvert l'échange (l'échange n'a pas gardé le bénéficiaire). Il renvoie aussi les réponses aux questions du DSD que contenait la première requête, car l'échange n'en a gardé que les questions, une réponse pouvant décrire le sujet, ainsi que la page où reprendre la démarche. `EvidenceRequest::ConfirmPreview` émet la seconde requête de l'étape 12 : le même contenu que la première sauf `IssueDateTime`, repris de ce que l'échange a gardé à l'ouverture (`request_basis`, rien de personnel), un `@id` neuf sous les mêmes `ExchangeId` et `ConversationId`, plus `PreviewLocation` et, en 2.0, `ReturnLocation`. La réponse `202` contient de quoi présenter le lien (`PreviewLink`) ; pour la ligne 1.2, l'adresse de retour est transmise dans le corps d'un `POST` ou d'un `PUT`, ou dans la requête d'un `GET`.

   L'adresse de retour est un relais de la France, `/retour/<uuid>` (`ReturnsController`, `EvidenceRequest::ReturnToProcedure`). Ouverte dès l'émission de la seconde requête et pendant T3, elle n'affiche aucune page (au plus un refus en texte brut, sur une adresse inconnue ou expirée) et redirige l'usager vers la page du portail, avec l'échange et la conversation en plus. Le portail, qui a la session, doit vérifier que c'est bien le même usager. L'échange se termine ensuite comme le premier : `delivered`, `failed`, ou `declined` quand la seconde réponse contient une liste vide. T2 et T3 côté requêteur (`ResponseDeadline::REQUESTER_REDIRECTION` et `REQUESTER_DECISION`, 15 et 41 minutes) remplacent alors T1 dans le balayage d'expiration.
5. Avant toute demande, le portail peut lire ce que les annuaires publient pour sa démarche dans un pays : `GET /api/v1/resolution` (`ResolutionsController`, `PortalResolution::Resolve`), sans jeton, sans ouvrir d'échange et sans rien inscrire au journal des échanges. Le journal de l'article 17 trace des échanges et des demandes refusées, et cette lecture n'est ni l'un ni l'autre ; seul un type pour lequel le DSD a échoué laisse une ligne dans le log applicatif. Cette route répond aux exigences 24, 26 et 27 du [chapitre 1 §2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933) : faire choisir à l'usager le type de justificatif, et lui nommer le fournisseur « *before any request is made* ».

   La réponse rend chaque exigence de la démarche avec les combinaisons que le pays publie, chacune avec tous ses types (le [chapitre 3.2.2 §2.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932944) les veut tous fournis), et pour chaque type son fournisseur, nommé par `sdg:Publisher`, ou les questions d'un `DSD:ERR:0005` ([chapitre 3.1.4 §4.4.3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957)). Les valeurs d'une question `codelist` sont lues pour cette réponse. Le fournisseur rendu est celui qu'une demande faite avec les mêmes paramètres viserait, la lecture passant par la même méthode de façade (`Directories::CommonServices#data_service`).

   Comme elle n'a pas de jeton, la route limite ses appels à soixante par minute et par adresse cliente (`CountsCalls::LIMIT`, `request.remote_ip`, qui lit le `X-Forwarded-For` du `nginx` frontal). Au-delà, elle refuse avant de lire le moindre paramètre, sans interroger aucun annuaire ([`openapi.yml`](openapi.yml) décrit le refus) : sinon, ce qui n'est pas en cache, un refus d'annuaire (`CommonServicesQuery`) ou les valeurs d'une question `codelist` (`ClassificationValuesClient`), serait relu à chaque appel.

   Les appels de la carte de demande ne passent pas par HTTP (`RequesterContract::IN_PROCESS`) et ne sont pas comptés ici. La carte les compte elle-même, navigateur par navigateur : soixante par minute pour tous ses gestes, y compris la demande et la confirmation d'une prévisualisation, et trois cents pour la relecture des états (`Card::StatesController::STATE_LIMIT`), qu'une carte en attente fait toutes les deux secondes. Au-delà, chacune de ses routes répond `429` avec `Retry-After`, sans appeler le contrat. Le compteur est stocké dans `Rails.cache`, le `:file_store` en production ; les quatre autres routes de `/api/v1` n'ont pas de limite.

Un portail qui ne veut pas construire d'écran pose la [carte de demande](glossaire.md) dans sa page. Il inclut le script de chargement et sa feuille de style, servis à des adresses qui ne changent jamais (`<OOTS_FRANCE_URL>/card/v1.2.0/loader.js`, et `loader.css` à côté), et les épingle par leur empreinte SHA-384 ([Subresource Integrity](https://www.w3.org/TR/SRI/)). Le script définit l'élément `<oots-request-card procedure="…" token-route="…">`, qui accepte aussi `requirement`, `lang`, `country` et `exchange`, facultatifs, et le remplace par une iframe servie sous `/card/v1/` (`Card::`). Le script transmet aussi à l'iframe les deux attributs de la démonstration, `specification` et `requirement-outside-procedure`.

L'iframe est un client des quatre routes du contrat et d'elles seules, que le serveur de ses pages appelle dans son propre processus, par le routeur de l'application (`RequesterContract`). Les routes, les contrôleurs, les jetons et les refus sont ceux d'un appel HTTP, et une requête de la carte n'a pas besoin d'un second thread du serveur. Une requête de la carte arrête de lire des états après quinze secondes (`BuildsRequestCards::READING_BUDGET`) et montre les échanges qu'elle n'a pas lus comme si le contrat n'avait pas répondu.

La carte s'ouvre dans le pays que nomme `country`, ou sinon dans celui du déploiement ; un code absent de sa liste l'ouvre aussi sur la France, et laisse une ligne au journal ([OOTS-493](https://linear.app/pole-api/issue/OOTS-493)). Le script transmet ce pays à la carte sous `defaultCountry`. Dans la carte, `country` reste le pays choisi par l'usager, et le lien de rechargement rouvre la carte sur le pays du portail. L'usager en choisit un autre dans sa liste, puis le document et ses réponses aux questions du DSD. Elle nomme le type et le fournisseur au-dessus de « Demander le document ». Ce qu'elle montre à l'usager, état par état, est décrit là où la [démarche de démonstration](espace_administration.md#la-démarche-de-démonstration) la pose comme un portail.

Un portail qui a une politique de sécurité du contenu y autorise l'origine d'OOTS-France sous `script-src`, `style-src` et `frame-src`, comme le faux portail et la démarche de démonstration. La carte ne peut être affichée en iframe que par les origines que déclarent les inscriptions de la démarche (`frame-ancestors`, ajouté à la politique de chaque page), et ne ramène l'usager, après la prévisualisation, qu'à la page qui l'a posée, avec `oots_exchange` en plus. Pour une page d'une autre origine, la carte répond par sa page « OOTS n'est pas disponible », que toute origine peut afficher. Cette page n'a ni liste de pays ni bouton, et elle indique au script de chargement pourquoi la carte ne s'affiche pas ([OOTS-499](https://linear.app/pole-api/issue/OOTS-499)).

Tant que la carte n'est pas prête, l'élément affiche à sa place un emplacement de la même forme au repos : sa bordure, son ombre, le contour de ses lignes et un indicateur de chargement. La feuille le dessine avant même que le script s'exécute, et le script de chargement l'annonce aux lecteurs d'écran par une région `role="status"` (« Chargement de la demande du document… », écrit dans le script en français et en anglais, comme le titre de l'iframe). La carte le remplace à la même hauteur, sans rien déplacer autour.

Le contenu que le portail a mis dans l'élément, son champ de fichier, reste caché dès le premier affichage. Il n'apparaît, sous la carte, qu'à une issue sans document, ou quand la carte ne s'est pas annoncée prête dans les dix secondes. La carte ne propose pas elle-même d'autre moyen de fournir le justificatif : si le portail veut en offrir un à l'usager ([chapitre 1 §2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933), exigence 11 : « *The user shall be permitted to submit evidence by means other than the technical system* »), il le place hors de la carte. La feuille de style, liée dans le `<head>` de la page, le cache tant que le script n'a pas défini l'élément, par la règle `oots-request-card:not(:defined)`, que l'intégrateur n'a pas à écrire, et qui réaffiche le champ au bout de dix secondes dans un navigateur dont le script n'a pas pu s'exécuter. Rien ne clignote, parce qu'une feuille du `<head>` s'applique avant le premier affichage, quel que soit l'ordre du script.

Sans JavaScript, l'élément n'est jamais défini : le portail met le même champ dans un `<noscript>` à côté de l'élément. Le composant ajoute au formulaire qui l'entoure un champ caché `oots_exchange`, avec les identifiants des échanges qu'il suit séparés par une espace, et émet sur l'élément `oots:state` (`exchange`, `status`, et `awaitingUser: true` tant que le document attend l'accord de l'usager sur l'espace de prévisualisation), `oots:received` (`exchange`, `conversation`, `format`) et `oots:no-document` (`status` : `declined`, `unmatched`, `deferred`, `failed` ou `unavailable`). Avec `unavailable`, `reason` donne la cause, que le script écrit aussi dans la console du navigateur ; le guide d'intégration (`/developpeurs/integration`) en donne les quinze valeurs.

La carte n'a aucune clé : chaque jeton vient de la route de jeton du portail, que [`docs/openapi.yml`](openapi.yml) décrit. Elle garde vingt-quatre heures, par échange, ce qu'elle a demandé ([journal_des_echanges.md](journal_des_echanges.md) dit quoi), pour se recharger dans l'état de la demande quand le portail lui redonne `exchange`.

Le faux portail de `/fake_portal`, sur un poste de développement et dans les suites seulement, pose la carte depuis une autre origine, avec le script de chargement `v1.2.0`, autour d'un champ de fichier, à côté de sa route de jeton et de son adresse de réception. Il sert à tester ce que la démonstration ne couvre pas : le champ réaffiché à une issue sans document, le `<noscript>`, le formulaire soumis avec `oots_exchange` et les événements.

La [démarche de démonstration](espace_administration.md#la-démarche-de-démonstration) appelle ce contrat comme n'importe quel client. Sa page des justificatifs pose la carte de demande comme le portail d'un fournisseur de service, avec le script de chargement `v1.2.0`, une carte par exigence, et la carte appelle le contrat dans le processus, avec les mêmes jetons et les mêmes contrôles que pour n'importe quel portail ; sa route de jeton relit de même l'état d'un échange pour savoir s'il est celui de sa carte. Seule différence : son jeton du bénéficiaire contient `fakeFranceConnect` quand le faux FranceConnect+ a identifié l'usager. Le contrat ne tient compte de cette mention que pour ses inscriptions, et elle fait ré-authentifier l'usager par le faux ([eidas_context.md](eidas_context.md#ce-que-ce-dépôt-en-fait-aujourdhui)).

La France lit en HTTP les clés publiques de la démarche, comme celles de tout requêteur. Elle les relit au démarrage puis toutes les deux minutes et demie (`KeySetWarmer`), en même temps que ses propres clés, pour qu'une requête n'ait pas à le faire. Pour les clés d'un autre requêteur, quand le cache expire, une seule requête les relit pendant que les autres utilisent les clés périmées (`JwksFetcher::RACE_CONDITION_TTL`).

La console, la version publique de la démarche et les deux démarches d'exemple sont **inscrites en base** comme tout fournisseur de service, par `Demo::Registrations`, que lance `rails demo:register` (lui-même lancé par `make database`, `scripts/update_server.sh` et les seeds). La console est inscrite sous son propre SIRET (`00000000000003`, que `Demo::Entrance::CONSOLE` fixe, distinct d'`FRENCH_PROVIDER_ID` : elle joue C1 quand celui-ci joue C4) et sous le nom « Université de démonstration » ; sa [version publique](espace_administration.md#la-version-publique) sous `00000000000004` (`Demo::Entrance::PUBLIC`) et sous le nom « Démonstration publique d'OOTS-France »; la [démarche d'exemple](espace_administration.md#la-démarche-dexemple) sous `00000000000008` (`Demo::Entrance::EXAMPLE`), sous le nom « DREETS de démonstration (OOTS-France) » et sous la seule démarche `AM1` ; le [portail belge simulé](espace_administration.md#la-démarche-dexemple) sous `00000000000010` (`Demo::Entrance::BELGIAN_EXAMPLE`), sous le nom « Administration belge de démonstration (OOTS-France) » et sous la seule démarche `AM1`.

La console et la version publique déclarent toutes les démarches qu'une requête admet, les deux démarches d'exemple `AM1` seule. Les quatre inscriptions sont faites sans dispense ni utilisateur ProConnect nommé, avec l'origine de `OOTS_FRANCE_URL` pour seule origine, et les mêmes adresses : les clés à `<adresse>/demo/auth/public_keys`, publiées à partir de `DEMO_SIGNING_KEY_JWK_BASE64`, et la réception à `<adresse>/demo/oots/document`. L'adresse est cette origine ou, sans TLS, sur la pile locale et en intégration continue, `http://web:<PORT_OOTS_FRANCE>` : un nom de service plutôt que `localhost`, car l'envoi est fait par le worker, qui tourne dans un autre conteneur.

Les cartes de la démarche ajoutent, sur la résolution comme sur la demande, deux paramètres absents de la description, faits pour ses seuls écrans, que le script de chargement transmet à l'iframe :

- **`specification`**, la version que le membre de l'équipe OOTS-France a choisie en ouvrant la démarche, `oots-edm:v1.2` ou `oots-edm:v2.0` — le nom et les valeurs du paramètre de la requête au DSD du [chapitre 3.1.4 §4.2.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957) ; un écran par version. Une démarche n'a pas à le poser, la version étant celle que la France retient sur ce que le point d'accès retenu annonce ([versions_tdd.md](versions_tdd.md#comment-une-version-est-annoncée-dans-les-échanges)). S'il est posé, il est accepté ou refusé en `422 unannounced_specification` selon ce que ce point d'accès annonce (la résolution nomme un tel type sous le statut `unannounced_specification` sans le proposer), et refusé en `422 specification_invalid` s'il n'est aucune des deux valeurs ;
- **`requirementOutsideProcedure`**, un booléen, que seule une carte ajoutée pose : l'exigence nommée en `requirementId` se résout alors par la seule seconde requête de l'Evidence Broker, dans `countryCode`, sans que l'annuaire ait à la lier à `procedureCode`. Le [chapitre 3.2.4 §4.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932939) fait partir cette requête « *on a requirement that is known to the Procedure Portal* », et sa réponse contient l'exigence entière, que la requête émise déclare. Il est refusé en `422`, avant qu'aucun annuaire soit interrogé, sans `requirementId` (`parameter_missing`), et sous un `procedureCode` qui n'est ni de la liste `Procedures` ni `00` (`unknown_procedure`, selon [`R-EDM-REQ-C003`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-REQ-C.sch), que la première requête ne vérifie plus à sa place) ; une exigence que l'annuaire ne connaît pas (`EB:ERR:0002`) ou pour laquelle il ne publie aucun type dans ce pays est refusée en `422` sous son propre nom, et sur la demande une valeur qui n'est pas un booléen JSON en `422 parameter_invalid` ; la résolution, elle, ne regarde que sa présence dans la chaîne de requête. Sans lui, une exigence que l'annuaire ne lie pas à la démarche reste refusée.

`procedureCode` est la démarche que le membre de l'équipe OOTS-France a choisie après la version. Chaque carte a sa [route de jeton](glossaire.md) (`Admin::Demo::TokensController`), qui signe le jeton du bénéficiaire en ES256, sous l'`iss` du SIRET de son entrée, sur l'identité que FranceConnect+ a attestée, et le chiffre pour la clé `use: enc` qu'elle lit à `/auth/public_keys`, jamais pour une clé qu'elle dériverait elle-même. Ce jeton contient en `reference` le parcours et l'exigence de la carte, que le contrat rend avec l'état de l'échange : la démarche apprend ainsi, sans route à elle, quels échanges ses cartes ont ouverts. La carte ne pose jamais `preview` ni `conversationId` : chaque demande a sa conversation, générée par OOTS-France, ce que le [chapitre 4.7 §2.5.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931) permet : « *MAY be assigned by the Online Procedure Portal or its Intermediary Platform* ». La démarche n'a ni restriction de démarche ni dispense.

L'usager y demande explicitement l'usage d'OOTS ([chapitre 1 §3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933)), sur une carte qui lui nomme le fournisseur et le type de justificatif que la résolution rend dans le pays qu'il y a choisi (l'exigence 27 du même chapitre, et l'étape 16 de son §10.1). Ce geste fait partir la requête, le [chapitre 4.5.1 §2.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932961) liant l'`IssueDateTime` à son instant.

Enfin, elle remplit les deux rôles d'un vrai fournisseur de service. Elle reçoit le justificatif sur `POST /demo/oots/document`, dont elle vérifie l'en-tête `Oots-Signature` avec la clé `use: sig` de `/auth/public_keys` (`200` à un envoi qui se vérifie, `401` à un qui ne se vérifie pas, `503` tant que ce jeu de clés n'est pas lisible), sans rien garder : l'usager ouvre le justificatif depuis la carte, tant qu'OOTS-France le garde. La carte relit l'état de ses échanges à `GET /api/v1/evidence_requests/:exchange` avec le jeton d'appel que la route de jeton génère, sous l'`iss` de son entrée et restreint par `exchange` à un échange de cette carte dans ce parcours. La démarche ne lit jamais la table `exchanges`, pourtant présente dans la même base.

### Côté Evidence Provider (un autre pays demande un justificatif à la France)

Domibus appelle `POST /domibus/notifications` dès qu'un message arrive pour la France (*push to backend* du plugin WS, voir [domibus_context.md](domibus_context.md)). La route accuse réception aussitôt et met le traitement en file ; `IncomingMessage::Process` récupère alors le message et l'aiguille sur son action ebMS. La réponse à une `ExecuteQueryRequest` dépend du **type de justificatif demandé**, et non de la démarche (`R1` mise à part, toujours différée : `ServedEvidenceType`, décision d'[OOTS-253](https://linear.app/pole-api/issue/OOTS-253) du 2026-10-07). Un fournisseur détient un type, et le « *Object not found* » du [chapitre 4.5.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932938) dit qu'il n'en détient pas :

- « FR - Student status (MESRI) », le **statut étudiant**, sous n'importe quelle démarche, `R1` mise à part (toujours différée) : la France rapproche l'usager chez [API Particulier](https://particulier.api.gouv.fr/catalogue/mesri/statut_etudiant) par son [identité pivot](glossaire.md) (`ApiParticulierClient`, `PivotIdentity`) et sert, émis par le ministère de l'Enseignement supérieur et de langue `FR`, la distribution que la requête demande ([4.5.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932951)) : l'objet `data` rendu, en `application/json`, à une requête qui demande le JSON, seul ou avec le PDF ; l'attestation PDF qu'API Particulier génère elle-même, QR code compris, à une requête qui ne demande que le PDF (`StudentStatus::DATA`, `StudentStatus::ATTESTATION`) ; une liste vide si le registre ne connaît pas la personne, `EDM:ERR:0008` ou `EDM:ERR:0005` s'il échoue ou si l'attestation ne peut pas être obtenue, `EDM:ERR:0007` à une requête qui ne demande ni l'un ni l'autre, `EDM:ERR:0004` pour une personne morale. Une requête qui ne contient pas le sexe, ou pas la commune de naissance par son code du COG, passe d'abord par l'espace de prévisualisation : le rapprochement s'y fait au retour de l'identification, sur l'identité que FranceConnect+ certifie, `gender` et `birthplace` compris ;
- l'un des trois types de test qu'elle sert d'un document, « FR - Test Evidence Type », « FR - Test Evidence Type for abroad » et « FR - Test with preview, without reauthentication » (pour lequel l'espace de prévisualisation ne ré-authentifie pas l'usager, voir [eidas_context.md](eidas_context.md#ce-que-ce-dépôt-en-fait-aujourdhui)), sous n'importe quelle démarche : une `ExecuteQueryResponse` complète, qui reprend les données de la requête (bénéficiaire, requêteur, type de justificatif) et contient un vrai PDF en pièce jointe, un justificatif de démonstration généré au moment de la réponse, qui indique le type demandé, l'usager et l'instant de sa production, pour passer les cas de test de la Commission ;
- démarche `R1`, l'**enregistrement d'une naissance**, quel que soit le type : une réponse de statut `Unavailable`, qui annonce le justificatif pour plus tard sans rien joindre ([chapitre 4.5.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932951)) ;
- tout autre type : une erreur `ObjectNotFoundException`, faute de fournisseur de données raccordé.

### Cartographie du code

```
app/models/          Objets de valeur du domaine (ActiveModel), dont
                     Declaration, ce que la France publie aux annuaires, lu
                     d'eux. Enregistrements tenus en base, que CLAUDE.md
                     § Layered design énumère ; Exchange, l'état d'un
                     aller-retour, en déclare les transitions légales
app/gateways/        Ce qu'on demande à un annuaire et ce que devient son
                     refus : directories/ tient l'annuaire des requêteurs et
                     la façade des annuaires centraux
app/presenters/      Ce qu'un écran dit d'une chose, sans requête ni params
app/builders/        Constructeurs des messages sortants, rendant les gabarits
app/templates/       Gabarits ERB des messages RegRep/ebMS et des enveloppes SOAP
app/parsers/         Lecture Nokogiri des messages entrants, par URI d'espace de
                     noms et jamais par préfixe ; et les claims que FranceConnect+
                     rend à la démarche de démonstration
app/clients/         Frontières HTTP : Domibus, jeu de clés du requêteur,
                     retransmission du justificatif, FranceConnect+
app/interactors/     Étapes unitaires ; app/organizers/ les enchaîne
app/jobs/            Travaux de fond GoodJob : traitement d'un message, et les
                     travaux récurrents que config/schedule.yml planifie
app/errors/          Hiérarchie d'exceptions et codes EDM
app/controllers/     Requête, état d'un échange, récupération du justificatif gardé,
                     JWKS, notifications de la passerelle, admin/ pour l'espace
                     d'administration et provider_space/ pour l'espace du
                     fournisseur de service
app/views/           Les pages HTML : le site public (accueil, justificatifs
                     disponibles, /raccorder, /developpeurs et son guide
                     d'intégration, espace du fournisseur de service,
                     démonstration), la prévisualisation, la carte de demande
                     qu'encadre un portail, et l'espace d'administration
app/helpers/         Aides de vue des pages
app/components/      ViewComponent, pour ce que le DSFR ne fournit pas
app/filters/         Ce qu'une page dérive de ses paramètres de requête
app/forms/           Ce qu'un formulaire a saisi, vérifié avant que rien n'agisse
app/assets/          Feuilles de style et images que Propshaft sert
app/javascript/      Contrôleurs Stimulus des pages et de la carte de demande,
                     servis par importmap ; card_loader/, le script de
                     chargement versionné de la carte, que
                     Card::LoaderEndpoint sert tel quel ;
                     api_documentation.js, qui monte Swagger UI sur
                     /api/docs, servi par Propshaft
app/middleware/      Ce que Rack appelle hors des contrôleurs : les pages
                     d'erreur du site (exceptions_app), et le middleware qui
                     refuse, sous le contrat requêteur, un chemin illisible
app/lib/             Settings (seule porte sur l'environnement), PublicAddress
                     (les adresses publiques du déploiement, composées de ses
                     routes), horloge, UUID, jeu de clés publiques, production
                     des messages spécimens
spec/                RSpec, miroir de app/, avec fabriques FactoryBot et les
                     messages de référence figés dans spec/fixtures/
features/            Scénarios Cucumber de bout en bout, en Gherkin français,
                     joués contre un vrai Domibus (voir test_e2e.md)
kits/node/           Le kit serveur Node d'un fournisseur de service, client du
                     contrat requêteur, et ses deux serveurs d'exemple ; hors de
                     l'application et de son image
```

## Ce que ne fait pas encore ce dépôt

Les manques portent sur les raccordements au monde réel, et non sur le protocole lui-même : l'identité de l'usager, que la France n'authentifie pas elle-même ; les fournisseurs de données nationaux, un seul justificatif réel étant fourni ; le point d'accès, qui est encore une passerelle de démonstration ; et l'homologation de sécurité. État macro chapitre par chapitre, avec le projet qui suit chaque manque : [reste_à_faire.md](reste_à_faire.md).

Une partie du dépôt ne figure pas dans cet inventaire, car aucun chapitre ne la demande : l'**espace d'administration**, par lequel l'équipe OOTS-France suit l'état des échanges et les jobs de fond. Il observe, et n'écrit que ce que demandent la démarche de démonstration, les tests de connectivité, la publication d'un justificatif français et la trace des personnes qui lisent le journal — voir [espace_administration.md](espace_administration.md).

## Glossaire

Les sigles et les termes du domaine — DSD, EDM, ebMS3, requêteur, bouchon… — sont définis en une phrase chacun, avec la classe qui les incarne, dans [glossaire.md](glossaire.md). Ceux qui appartiennent à la passerelle plutôt qu'à OOTS — PMode, WS plugin, keystore — sont dans [domibus_context.md](domibus_context.md#concepts-clés).
