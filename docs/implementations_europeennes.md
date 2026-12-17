# Implémentations européennes — ce que les autres ont publié

> Ce document recense le code et les artefacts d'OOTS publiés ailleurs, par la Commission, par les États membres et par des éditeurs, avec pour chaque source son éditeur, son contenu et sa licence. Pour la spécification elle-même et ses artefacts machine (schémas, Schematron, listes de codes), voir [carte_des_tdd.md](carte_des_tdd.md).

Cette liste sert à lever les ambiguïtés des TDD. Quand un paragraphe reste ambigu, mieux vaut voir comment quelqu'un d'autre l'a compris que le relire. Une deuxième implémentation des mêmes règles Schematron, un PMode réel d'un point d'accès étranger, un message qui a vraiment circulé entre deux États membres répondent à des questions que le wiki laisse ouvertes. Ces sources ne font pas autorité face aux TDD ; elles montrent ce qui a été compris, et par qui.

La liste exclut deux choses. D'abord ce qui précède les TDD : les pilotes à grande échelle dont OOTS est issu ont publié des piles entières, mais elles ne suivent pas la spécification en vigueur, et un lecteur venu y chercher une réponse y trouverait un précédent périmé. Ensuite, toute comparaison avec ce dépôt : le document décrit ce que les autres ont publié, sans le rapporter à l'état de ce dépôt, qui change.

## Le tableau d'ensemble

| Source | Qui | Contenu | Langage | Licence |
| --- | --- | --- | --- | --- |
| [`oots/tdd/oots_ex`](https://code.europa.eu/oots/tdd/oots_ex) | Commission | Bibliothèque client et serveur de l'échange de justificatifs | Python | EUPL 1.2 |
| [`oots/common-services/*`](https://code.europa.eu/oots/common-services) | Commission | Les trois annuaires centraux et leurs bibliothèques partagées | Java, JS | EUPL 1.2 |
| [`oots/tdd/oots-bridge-monorepo`](https://code.europa.eu/oots/tdd/oots-bridge-monorepo) | Commission | Le pont générique et son portail de démarche | TypeScript | non déclarée |
| [`slovak-egov/oots-poc`](https://github.com/slovak-egov/oots-poc) | Slovaquie | Une capture de Projectathon (messages réellement échangés, PMode de tous les participants) et une façade de recherche EB + DSD | Java | *aucune* |
| [`Governikus/SDG-shared-commons`](https://github.com/Governikus/SDG-shared-commons) | Governikus (DE) | Marshalling de l'EDM et validation Schematron | Java | MIT |
| [`noots/public`](https://gitlab.opencode.de/noots/public) | Allemagne | L'architecture du système once-only national et ses API de raccordement | — | non déclarée |
| [`diggsweden/sdg-intermediation-*`](https://github.com/diggsweden/sdg-intermediation-eu) | Suède | Les deux API nationales, en OpenAPI | — | CC0 1.0 |
| [`nordic-institute/harmony-access-point`](https://github.com/nordic-institute/harmony-access-point) | NIIS | Passerelle AS4 conforme | Java | EUPL |

Il existe aussi des dépôts nationaux de documentation, sans code : [`AgID/sdg_it_architype`](https://github.com/AgID/sdg_it_architype) (Italie, spécifications d'intégration en `.docx` et `.pdf`), [`italia/design-UX-cittadini-once-only-docs`](https://github.com/italia/design-UX-cittadini-once-only-docs) (Italie, recommandations UX pour le *once only*, seul travail public sur ce que voit l'usager), les trois dépôts [`ICTU/GBO`](https://github.com/ICTU/GBO), [`GBO-PSA`](https://github.com/ICTU/GBO-PSA) et [`GBO-GO`](https://github.com/ICTU/GBO-GO) (Pays-Bas, architecture et conception globale du *Gemeenschappelijke Bronontsluiting*, actifs) et [`amagovpt/OOTS`](https://github.com/amagovpt/OOTS) (Portugal, un site de communauté).

## Ce que publie la Commission

Le groupe [`oots`](https://code.europa.eu/oots) de `code.europa.eu` rassemble une trentaine de projets sous [EUPL 1.2](https://interoperable-europe.ec.europa.eu/collection/eupl/eupl-text-eupl-12), ouverts depuis [janvier 2025](https://ec.europa.eu/digital-building-blocks/sites/spaces/OOTS/pages/940311132/European+Commission+announces+Once-Only+Technical+System+as+an+open-source+software). On y distingue trois familles de projets, plus `tdd/tdd_chapters`, qui contient les artefacts de la spécification (voir [carte_des_tdd.md](carte_des_tdd.md#les-artefacts-machine)).

### `oots_ex` — l'échange de justificatifs, des deux côtés

Une bibliothèque Python (Flask, gevent, CPython 3.11+) qui joue les deux rôles, demandeur et fournisseur.

| Module | Ce qu'il fait |
| --- | --- |
| `oots.ex.dataservice` | Construction et lecture des requêtes et des réponses |
| `domibus_ws` | Dialogue avec la passerelle Domibus |
| `schematron.py` | Validation d'un message contre les règles publiées |
| `cs_discovery.py` | Découverte DNS des Common Services par enregistrements NAPTR |
| `crossvalidate.py` | Cohérence entre plusieurs artefacts XML d'un même échange |

C'est aussi le code derrière le **Simulateur**, l'instance de démonstration que la Commission propose au [catalogue des services réutilisables](https://ec.europa.eu/digital-building-blocks/sites/spaces/OOTS/pages/852426825/Catalogue+of+reusable+services).

> [!TIP]
> `cs_discovery.py` est la seule implémentation publique de la découverte NAPTR décrite au [chapitre 3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916).

> [!WARNING]
> Le dépôt se déclare *unsupported* et *provided as-is*. Lisez-le pour trancher une ambiguïté, mais ne l'utilisez pas comme dépendance.

### `common-services` — les trois annuaires centraux

Le code des services que les États membres interrogent : bibliothèques partagées (`cs-data-bindings`, `cs-jades-sig` pour la signature JAdES, `cs-log`, `db-util`, `common-services-xml`) et interfaces d'administration (`cs-sr-ui`, `cs-um-ui`, `tsd-ui`, `ee-app`). On y lit la forme exacte d'une réponse du DSD ou de l'Evidence Broker, signature détachée comprise.

### `oots-bridge-monorepo` — le pont et le portail de démarche

Node.js, TypeScript, Next.js et Fastify, en monorepo Nx : un **pont** générique et un **portail de démarche**, c'est-à-dire les deux composants qui, dans le modèle des quatre coins, s'adressent à un Evidence Requester. Le dépôt est actif (août 2026). Ses déclinaisons sectorielles sont dans des dépôts voisins : [`emrex_bridge`](https://code.europa.eu/oots/tdd/emrex_bridge) pour les diplômes, [`eucaris-bridge`](https://code.europa.eu/oots/tdd/eucaris-bridge) pour les véhicules.

## Slovaquie — un Projectathon sur GitHub

[`slovak-egov/oots-poc`](https://github.com/slovak-egov/oots-poc) (Java/Spring, 2023-2024) contient une façade REST et une capture de Projectathon.

**`oots-evidence-finder`** est une façade REST au-dessus de l'Evidence Broker et du Data Service Directory, qui déroule la cascade complète : les pays, puis les démarches d'un pays, puis les exigences d'une démarche, puis les types de justificatif qui les satisfont, puis les fournisseurs de ce type. Livrée avec son `docker-compose.yml` et une spécification Swagger.

**`doc/podklady/October Projectathon/`** est encore plus utile : c'est une capture de Projectathon de 489 fichiers, la seule trace publique d'un événement dont le reste est dans un espace fermé (voir plus bas).

| Ce qu'on y trouve | Ce que c'est |
| --- | --- |
| `pmode_export/` — les PMode de tous les points d'accès participants, `AP_FR_01.xml` compris, plus `gateway_truststore.jks`, `tls_truststore.jks` et `clientauthentication.xml` | La configuration Domibus **réelle** d'une vingtaine d'États membres : identifiants de parties, endpoints MSH, routage, truststores |
| `Evidence_Requests_Responses/TC01…TC05/` — douze échanges complets entre pays (`cz-sk`, `hu-sk`, `sk-cz`, `sk-at`, `sk-de`, `sk-be`) | Pour chacun : le `submitMessage.xml` envoyé à la passerelle, l'enveloppe `message.xml` telle qu'émise, la requête, la réponse, l'archive récupérée sur Domibus et le justificatif PDF. Des messages qui ont réellement circulé, pas des exemples rédigés pour la spécification |
| `Common_Service_Requests/` — une collection Postman, et les fichiers `EB1/EB2/DSD-request.url` avec leurs réponses | Les URL de requête exactes de l'Evidence Broker et du DSD, et ce que ces annuaires ont vraiment répondu |

> [!WARNING]
> Le dépôt n'a **aucune licence** et son README fait une ligne. En l'absence de licence, le droit d'auteur s'applique par défaut : on peut le lire, pas en copier le code ni les fichiers. La documentation est en slovaque.

> [!IMPORTANT]
> Cette capture date d'octobre 2023 et vaut pour l'EDM **v1.x**. Un message qui y est valide peut ne plus l'être sous la version courante : les TDD font foi.

## Les Projectathons : peu de matériel public

Les [Projectathons](https://ec.europa.eu/digital-building-blocks/sites/display/OOTS/Projectathons) sont les événements où les États membres branchent leurs systèmes les uns sur les autres et enchaînent les tests pair-à-pair pendant plusieurs jours. C'est là que se règlent les questions d'interopérabilité que la spécification seule ne permet pas de trancher, ce qui en fait en principe la meilleure source.

En pratique, elle est presque entièrement fermée. Les tests se déroulent sur la plateforme **Gazelle**, et le matériel (jeux de données, résultats, enregistrements) est dans un espace collaboratif réservé aux équipes accréditées par leur coordinateur national. Très peu de choses sont publiques :

- le [*Projectathon Playbook*](https://ec.europa.eu/digital-building-blocks/sites/download/attachments/645595199/Once-Only_Technical_System_Projectathon_Playbook_v4.00.pdf) (PDF), qui décrit le déroulé, les rôles et les cas de test attendus ;
- les [services de test](https://ec.europa.eu/digital-building-blocks/sites/spaces/OOTS/pages/787775546/Testing+Services) de la Commission, dont un validateur hébergé qui confronte un message aux XSD, aux règles Schematron et aux listes de codes ;
- et la capture slovaque ci-dessus.

> [!TIP]
> Le validateur est bâti sur l'[Interoperability Test Bed](https://github.com/ISAITB/gitb) de la Commission, dont les briques sont publiées sous EUPL, notamment le [validateur XML](https://github.com/ISAITB/xml-validator) générique. Les *ressources* de configuration propres à OOTS ne sont pas publiées : appelez le service hébergé, il n'y a pas d'image à reconstruire.

## Allemagne

Deux sources indépendantes : un éditeur qui publie sa bibliothèque, et l'État qui conçoit son raccordement en public.

### Governikus — validation et marshalling de l'EDM

[`Governikus/SDG-shared-commons`](https://github.com/Governikus/SDG-shared-commons) (MIT, 2023) publie un module `sdg-edm` : marshalling JAXB des personnes et des mandataires (`PersonMarshaller`, `LegalPersonMarshaller`, `AgentMarshaller`) et un `SdgSchematronValidator` accompagné des **XSLT compilés** de toutes les règles (`evidence_request`, `evidence_response`, `evidence_exception`, `dsd_query_response`, `dsd_lcm_submit`, `eb_query_response`, `eb_getfr_query_response`, `cs_lcm_error`). Chaque règle vient avec son test dans `SdgSchematronValidatorTest`, qui montre ce que l'auteur a tenu pour conforme.

> [!IMPORTANT]
> Le dépôt date de mai 2023 et cible l'EDM v1.x : son schéma embarqué est un `SDG-GenericMetadataProfile-v0.99-SNAPSHOT.xsd`. Les XSLT sont utiles pour la méthode et pour les règles inchangées, mais pas comme référence de conformité v2.0.

### NOOTS — le raccordement national, conçu en public

L'Allemagne a construit un système once-only national, le [NOOTS](https://www.fitko.de/foederale-koordination/noots), par lequel passe tout raccordement de ses administrations à l'EU-OOTS, via un composant dit *Intermediäre Plattform*. Première version en production en janvier 2026.

Le programme est conçu sur [openCoDE](https://gitlab.opencode.de), la forge publique allemande, dans le groupe [`noots/public`](https://gitlab.opencode.de/noots/public) :

- [`ad-noots/Architektur`](https://gitlab.opencode.de/noots/public/ad-noots/Architektur) publie l'état de l'architecture **à chaque fin de sprint**, décisions d'architecture comprises, avec un processus de consultation ouvert ;
- [`ad-noots/sak-apis`](https://gitlab.opencode.de/noots/public/ad-noots/sak-apis) spécifie les deux API du *Sicherer Anschlussknoten*, le nœud de raccordement : une API consommateur et une API fournisseur, cette dernière avec un mode où le fournisseur reçoit passivement. C'est la solution allemande pour raccorder un détenteur de données, publiée au fil de sa rédaction ;
- [`dm-noots/noots-datenmanagementkonzept`](https://gitlab.opencode.de/noots/public/dm-noots/noots-datenmanagementkonzept) contient le concept de gestion des données, publié par la FITKO.

> [!WARNING]
> Le NOOTS est le système **national**, distinct de l'EU-OOTS : ses API ne sont pas celles des TDD. Les documents sont marqués comme préliminaires : interfaces, modèles et paramètres peuvent encore changer. Aucune licence n'est déclarée sur `sak-apis`.

## Suède — les contrats d'interface

La DIGG publie en CC0 les deux API qui encadrent son OOTS national, sous forme d'OpenAPI :

- [`sdg-intermediation-eu`](https://github.com/diggsweden/sdg-intermediation-eu) : l'API par laquelle un service national **demande** un justificatif à l'étranger ;
- [`sdg-intermediation-se`](https://github.com/diggsweden/sdg-intermediation-se) : l'API que les **fournisseurs de justificatifs suédois** doivent implémenter ;
- [`sdg-authorization`](https://github.com/diggsweden/sdg-authorization) : des exemples OAuth2 / OpenID Connect pour l'autorisation entre ces composants (sans licence déclarée).

Ce sont des contrats, pas des implémentations ; le découpage en deux API, l'une tournée vers l'Europe, l'autre vers l'intérieur du pays, est lui-même une décision de conception publiée.

## Briques transverses conformes

Le [catalogue des services réutilisables](https://ec.europa.eu/digital-building-blocks/sites/spaces/OOTS/pages/852426825/Catalogue+of+reusable+services) de la Commission liste les composants utilisables tels quels. Deux concernent le transport AS4 :

- [Harmony eDelivery Access](https://edelivery.digital/) ([`nordic-institute/harmony-access-point`](https://github.com/nordic-institute/harmony-access-point), EUPL) : passerelle AS4 du NIIS, l'institut qui maintient [X-Road](https://x-road.global/), activement développée ;
- [phase4](https://github.com/phax/phase4) (Apache 2.0) : bibliothèque AS4 de Philip Helger, qui aborde le transport autrement puisque ce n'est pas un serveur.

## Travaux individuels

Petits, sans garantie de suite, mais actifs en 2026 et parfois seuls sur leur sujet.

- [`AndreyShapovalovVN/pyRegRep`](https://github.com/AndreyShapovalovVN/pyRegRep) (MIT, Python) : lecture et écriture de RegRep 4, avec de vraies requêtes et réponses EDM pour jeu d'essai. Assez petit pour être lu en entier.
- [`AndreyShapovalovVN/EvidenceAuthorizationFromEIDAS`](https://github.com/AndreyShapovalovVN/EvidenceAuthorizationFromEIDAS) (EUPL 1.2, Python) : le passage d'une authentification eIDAS aux attributs d'identité transmis dans la requête. C'est le seul code public sur ce sujet.
- [`nicklas1988/oots-codelist`](https://github.com/nicklas1988/oots-codelist) (Java, Quarkus) : les listes de codes Genericode servies par une API REST, bâti sur les listes de la **v1.1.2**.
- [`APTITUDE-Consortium/wp2-trust-specifications`](https://github.com/APTITUDE-Consortium/wp2-trust-specifications) (Apache 2.0) : les profils du cadre de confiance d'un grand projet pilote européen en cours. Le projet sort du cadre d'OOTS mais traite d'un sujet voisin : à qui faire confiance, et sur quelle preuve.

## Ce qu'on ne trouve pas

Aucun État membre en production n'a publié le code de sa mise en œuvre. Plusieurs ont dépassé le stade du prototype depuis 2025 (les [annonces de mise en service](https://ec.europa.eu/digital-building-blocks/sites/spaces/OOTS/pages/565379323/OOTSHUB+Home) se succèdent sur l'OOTSHUB), sans qu'aucun dépôt correspondant apparaisse. Ce qu'on trouve d'eux, quand on trouve quelque chose, est de la documentation d'architecture ou un contrat d'interface.

Les États qui ont livré ne publient pas leur mise en œuvre, et ceux qui publient n'ont publié qu'un prototype ou des spécifications. À ce jour, seule la Commission publie un code OOTS complet sous licence libre.

## Refaire la recherche

Cet inventaire date d'**août 2026** et vieillira. Pour le refaire, relancez les requêtes ci-dessous, qui couvrent trois angles complémentaires.

**Les forges publiques**, interrogeables par API GitLab. Celle de la Commission héberge OOTS, celle de l'Allemagne le NOOTS. D'autres États en ouvriront.

```sh
curl -s 'https://code.europa.eu/api/v4/groups/oots/projects?include_subgroups=true&per_page=100&order_by=last_activity_at' \
  | jq -r '.[] | "\(.path_with_namespace)\t\(.last_activity_at[:10])"'
curl -s 'https://gitlab.opencode.de/api/v4/groups/noots%2Fpublic/projects?include_subgroups=true&per_page=100' \
  | jq -r '.[] | "\(.path_with_namespace)\t\(.last_activity_at[:10])"'
```

**La recherche de code GitHub**, sur un terme que seul l'EDM emploie. C'est l'angle le plus productif : il a trouvé à lui seul l'Allemagne, la Slovaquie et les Pays-Bas.

```sh
for terme in '"sr.oots.tech.ec.europa.eu"' '"urn:fdc:oots"' '"oots-edm"' \
             '"EvidenceRequester" "EvidenceProvider"' '"DataServiceEvidenceType"' \
             '"urn:oasis:names:tc:ebcore:ebrs:ebms:binding:1.0"'; do
  gh api -X GET search/code -f q="$terme" -f per_page=80 --jq '.items[].repository.full_name'
done | sort -u
```

**Les organisations publiques connues**, filtrées sur leurs descriptions ; c'est ainsi qu'on trouve `Fedict`, `ICTU`, `diggsweden`, `AgID`, `italia`, `digst`, `e-gov`, `ria-ee`, `minbzk`, `VNG-Realisatie` :

```sh
gh api 'orgs/<org>/repos?per_page=100&sort=pushed' \
  --jq '.[] | select((.name + " " + (.description // "")) | test("sdg|oots|once.?only|evidence|edelivery";"i")) | .full_name'
```

La recherche de **dépôts** par mot-clé est inexploitable : `oots` ramène des centaines de *romhacks* d'*Ocarina of Time*, et `once only` des bibliothèques de mémoïsation. Un nom prometteur ne garantit pas le contenu : [`Fedict/sdg-playground`](https://github.com/Fedict/sdg-playground) traite des obligations d'information et de retour usager du règlement, pas de l'échange de justificatifs, et [`fsteimke/xsltng-docs`](https://github.com/fsteimke/xsltng-docs) n'apparaît que parce qu'un document OOTS y sert d'exemple à des feuilles DocBook. Enfin, l'absence de dépôt public d'une organisation nationale ne prouve rien : plusieurs agences ont créé la leur sur GitHub et n'y ont rien ouvert, ce qui laisse penser que quelque chose y est peut-être privé.

Pour trouver du matériel de Projectathon, le mot lui-même est inutile : `projectathon` sur GitHub ramène presque uniquement les Projectathons de la santé (l'initiative allemande d'informatique médicale et ceux d'IHE). Cherchez plutôt un fragment du **contenu** attendu :

```sh
gh api -X GET search/code -f q='"AP_FR_01"' --jq '.items[].repository.full_name' | sort -u
```

Un identifiant de point d'accès suffit à trouver le dépôt slovaque, dont rien dans le nom ni la description n'annonçait une capture de 489 fichiers. Une fois un dépôt national trouvé, listez son arbre complet avant de conclure : ici, le répertoire `doc/` contenait ce qu'on cherchait.
