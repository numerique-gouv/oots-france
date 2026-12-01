# Carte des TDD — où trouver quoi

> Ce document est une **carte de navigation** dans les [Technical Design Documents](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/overview), la spécification d'OOTS. Il ne résume pas leur contenu : il dit quel chapitre répond à quelle question, où sont les artefacts machine, et quelles valeurs fixes reviennent partout. Pour savoir *quelle version viser*, voir [versions_tdd.md](versions_tdd.md) ; pour le contexte d'OOTS lui-même, [oots_context.md](oots_context.md) ; pour un sigle ou un terme, [glossaire.md](glossaire.md).

Les liens pointent vers la **v2.0.1 (juillet 2026)**, dernière livraison de la ligne 2.x. Les identifiants de page Confluence sont stables au sein d'une livraison ; ils changent à chaque nouvelle version publiée, et cette carte est donc à revérifier à ce moment-là.

> [!WARNING]
> **L'estampille de version en tête d'une page ne dit pas si son corps a été revu pour la livraison.** Le [4.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935) de la 2.0.1 porte `VERSION 1.2.0` / `MANDATORY`, exactement comme sa [v1.2.3](https://ec.europa.eu/digital-building-blocks/sites/pages/viewpage.action?pageId=920061695), là où le [4.5.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932961) et le [4.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931) portent `VERSION 2.0.1` — et son corps a pourtant bien été révisé : les quatre `returnurl` de la v1.2.3 y sont devenus quatre `ReturnLocation`. **C'est le corps de la page, ou le `.sch` de l'étiquette, qui dit la ligne d'un chapitre**, jamais son estampille : ne pas conclure d'un `VERSION 1.2.0` qu'on lit la page de l'ancienne ligne, ni d'une estampille inchangée que rien n'a bougé.

> [!IMPORTANT]
> **Le wiki se lit très bien dans un navigateur ; c'est à nos outils qu'il échappe.** Un agent qui interroge ce wiki par `WebFetch`, par `curl` ou par l'API REST en verra, selon la voie choisie, une page vide, une page sans sommaire, ou un chapitre entier qui « ne dit rien ». Rien de tout cela n'est vrai. Deux pièges, et leur contournement.
>
> **1. Le sommaire d'un chapitre est rendu en JavaScript.** Les pages d'accueil des chapitres n'ont pour tout contenu qu'un macro `rw-pagetree`, que le HTML servi laisse vide : la page du chapitre 4 ne mentionne aucun de ses dix sous-chapitres, et l'index de la version n'en lie aucun non plus. Dans un navigateur, la barre latérale les affiche tous. Pour les énumérer sans navigateur, l'API REST :
>
> ```sh
> curl -s 'https://ec.europa.eu/digital-building-blocks/sites/rest/api/content/973932908/child/page' | jq '.results[] | {id, title}'
> ```
>
> **2. Les chapitres de règles métier injectent leur contenu par un macro.** Quatre pages sont dans ce cas — [3.1.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932949) (DSD), [3.2.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932955) (EB), [4.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932928) (EDM) et [4.7.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932948) (en-tête ebMS) — et leur `body.storage` ne fait que quelques kilo-octets. **Le macro s'expand pourtant côté serveur** : `curl -L` sur l'URL de la page rend les 339 règles du 4.6, et `body.view` de l'API aussi. C'est `body.storage` qu'il ne faut pas demander.
>
> ```sh
> curl -sL 'https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932928' | grep -c 'R-EDM-'
> ```
>
> Les mêmes règles sont aussi publiées en Git, ce qui reste le plus commode pour les lire en masse : `OOTS-EDM/xlsx/html/<chapitre>.html` au tag de version.
>
> **Le réflexe** : avant d'écrire qu'un chapitre « ne dit rien » sur un sujet, vérifier par quelle voie on l'a lu. Un `WebFetch` qui ne rend rien d'un chapitre de règles n'est pas un chapitre muet, c'est un outil qui a résumé 500 Ko en trois phrases. C'est ainsi qu'on a retrouvé le 2.3 — *Representation* —, que rien ne signalait dans nos notes et qui porte deux `MUST`.

## Les six chapitres

| Chapitre | Ce à quoi il répond |
| --- | --- |
| [1 — Introduction, architecture haut niveau](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933) | Qui sont les acteurs, que fait chacun, quel est le déroulé d'un échange de bout en bout. Le seul chapitre à lire en entier avant tout le reste. |
| [2 — Identification, authentification, réconciliation](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932924) | Quels attributs d'identité voyagent, d'où ils viennent, comment le fournisseur retrouve la bonne personne dans ses registres. Trois sous-chapitres, détaillés ci-dessous. |
| [3 — Common Services](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932907) | Les trois annuaires centraux et leurs API : quel justificatif pour quelle démarche, quel fournisseur pour quel justificatif, quelle structure pour quel justificatif. |
| [4 — Échange de justificatifs](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932908) | Le format exact des messages, leurs règles de validation, leur transport, la prévisualisation, la journalisation. **C'est le chapitre que ce dépôt implémente.** |
| [5 — Modèles de données](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932910) | La méthode pour définir un justificatif structuré (et non un PDF opaque). |
| [6 — Guidance et recommandations UX](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932909) | Deux renvois vers des documents hors wiki. Rien de normatif. |

## Chapitre 2 — les sous-chapitres qui servent

La page du chapitre ne porte qu'un sommaire : tout son contenu est ici.

| Sous-chapitre | Ce qu'on y trouve |
| --- | --- |
| [2.1 — Identité et rapprochement des enregistrements](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932924) | Les attributs qui voyagent, les pays qui dérivent leur identifiant par destinataire, et le rapprochement dans les registres — dont le seuil est renvoyé six fois à la politique nationale. |
| [2.2 — Services de sécurité eID additionnels](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932937) | Ce qu'un État membre peut offrir au-delà de l'authentification elle-même. |
| [2.3 — Représentation](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932915) | Le cas où un tiers agit pour le sujet : les deux formes de représentant, et l'attribut sectoriel qui exprime l'étendue du pouvoir. Deux `MUST` que rien d'autre ne porte. |

## Chapitre 3 — les sous-chapitres qui servent

| Sous-chapitre | Ce qu'on y trouve |
| --- | --- |
| [3.1.4 — Interface de requête du DSD](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957) | L'appel REST qui donne les fournisseurs d'un type de justificatif dans un pays, et le format de sa réponse. |
| [3.1.7 — Règles métier du DSD](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932949) | Les règles que doivent respecter les objets publiés au DSD et les réponses qu'il rend. Contenu injecté par macro : voir l'encadré du haut. |
| [3.2.4 — Interface de requête de l'Evidence Broker](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932939) | Les deux appels REST : les exigences d'une démarche, puis les types de justificatif qui les satisfont. |
| [3.2.6 — Règles métier de l'Evidence Broker](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932955) | Idem pour l'Evidence Broker. Contenu injecté par macro. |
| [3.3 — Semantic Repository](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932920) | Le catalogue des actifs sémantiques et de leurs distributions, sur `code.europa.eu`. Aucun échange n'oblige à l'appeler ; il se consulte à la conception. |
| [3.4 — Distribution des Common Services](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) | Comment on **découvre** l'instance à interroger (enregistrements DNS NAPTR), et pourquoi mettre un cache devant. |
| [3.5.1 — Listes de codes communes](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932952) | Le catalogue des listes de codes, avec l'URL de chaque fichier Genericode. |
| [3.5.2 — Classifications propres à un État membre](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932945) | Les listes nationales servant à désigner le bon fournisseur (« dans quelle ville êtes-vous né ? »). |
| [3.6.2 — Interface de requête commune](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932954) | Ce qui vaut pour le DSD comme pour l'EB : en-tête `Accept-Version`, code HTTP toujours 200, et la **signature JWS détachée** des réponses. |
| [3.7 — Sécurité réseau et transport](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932927) | Versions de TLS, suites de chiffrement, profils de certificats. |
| [3.8 — Journalisation des Common Services](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932917) | Ce que l'opérateur d'un annuaire doit journaliser. |

## Chapitre 4 — les sous-chapitres qui servent

| Sous-chapitre | Ce qu'on y trouve |
| --- | --- |
| [4.3 — Exigences métier](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932929) | Ce que l'échange doit garantir, dont les exigences de sécurité du lien national qu'un fournisseur doit tenir. |
| [4.4 — Modèle de requête](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932919) | La liste des slots et leur cardinalité, la corrélation — `ConversationId` pour l'usager et sa session, `ExchangeId` pour un aller-retour — et les **délais d'expiration** T1/T2/T3. |
| [4.5.1 — Requête](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932961) | Slot par slot, avec exemple XML. La référence à ouvrir avant de toucher à `evidence_request.xml.erb`. |
| [4.5.2 — Réponse](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932951) | Idem pour la réponse, dont l'**empaquetage** introduit en 2.0 (justificatif principal + traductions, annexes, version lisible). |
| [4.5.3 — Réponse d'erreur](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932938) | Les huit exceptions, et le cas particulier qui redirige vers la prévisualisation. |
| [4.6 — Règles métier](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932928) | Les règles `R-EDM-*` citées dans le code, sous la forme dont les Schematron sont tirés. |
| [4.7 — Profilage eDelivery](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931) | Configuration AS4, routage, routage inverse, et la découverte dynamique par SMP (optionnelle en 2.0). |
| [4.7.1 — Guide de l'en-tête ebMS](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932953) | Les trois en-têtes complets en XML : requête, réponse, erreur. |
| [4.7.2 — Règles métier de l'en-tête ebMS](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932948) | Leurs contraintes formelles. |
| [4.8 — Journalisation des échanges](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932926) | Quoi journaliser, dans quel composant, et comment la non-répudiation se reconstitue. |
| [4.9 — Prévisualisation](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935) | Le déroulé en deux échanges, les contraintes sur les URL, le cycle de vie des liens. |
| [4.10 — Exemples de flux](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932922) | Informatif, mais c'est là qu'on voit un échange complet se dérouler. |

## Les artefacts machine

Le texte des chapitres vit sur le wiki ; **tout ce qui est exécutable vit dans Git**, dans [`oots/tdd/tdd_chapters`](https://code.europa.eu/oots/tdd/tdd_chapters), étiqueté par version (`2.0.1`).

| Répertoire | Contenu |
| --- | --- |
| [`OOTS-EDM/xsd/`](https://code.europa.eu/oots/tdd/tdd_chapters/-/tree/2.0.1/OOTS-EDM/xsd) | Les schémas XML, dont le profil `sdg` et la version corrigée du schéma d'en-tête ebMS3. |
| [`OOTS-EDM/sch/`](https://code.europa.eu/oots/tdd/tdd_chapters/-/tree/2.0.1/OOTS-EDM/sch) | Les règles Schematron, celles que joue `scripts/validate_schematron.sh`. |
| [`OOTS-EDM/codelists/`](https://code.europa.eu/oots/tdd/tdd_chapters/-/tree/2.0.1/OOTS-EDM/codelists) | Les listes de codes au format Genericode. |
| [`OOTS-EDM/xml/`](https://code.europa.eu/oots/tdd/tdd_chapters/-/tree/2.0.1/OOTS-EDM/xml) | Les messages d'exemple publiés avec la spécification. |

> [!WARNING]
> **La prose d'un chapitre et sa règle Schematron divergent parfois**, dans les deux sens : une règle `FATAL` peut n'exister que dans le `.sch` sans figurer au wiki, et une règle publiée au wiki peut y être plus étroite qu'elle ne l'est dans le fichier. Lire les deux avant de conclure sur ce qu'une règle exige, et signaler l'écart plutôt que de le trancher en silence.

**Les écarts relevés à ce jour** entre ce que les TDD publient sous trois formes : la prose et les tables des chapitres [4.5.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932961), [4.5.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932951), [4.5.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932938) et [4.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935), les règles Schematron — [`EDM-REQ-C.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-REQ-C.sch), [`EDM-REQ-S.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-REQ-S.sch), [`EDM-RESP-C.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-RESP-C.sch), [`EDM-RESP-S.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-RESP-S.sch), [`EDM-ERR-C.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ERR-C.sch) et [`EDM-ERR-S.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ERR-S.sch) —, et les XSD. Les `.sch` y sont cités à l'étiquette 2.0.1, sauf `R-EDM-ERR-S016` contre `S031`, écart de la seule 1.2.5, et `R-EDM-REQ-S045`, cité aux deux étiquettes. **C'est le `.sch` qui fait foi** partout où il tranche — il est la forme exécutable des règles, et celle que jouent les services de test de la Commission —, et **l'assertion prime son propre message**, qui n'est qu'une phrase à côté d'un test. Trois écarts échappent à cet arbitrage et portent chacun le leur, dit dans sa ligne : le titre d'`IsConformantTo`, qu'aucune assertion ne tranche ; le rôle de `R-EDM-ERR-C013`, où c'est le `.sch` qui se contredit lui-même ; et `R-EDM-ERR-S016` contre `S031`, deux assertions du même fichier que seule leur sévérité sépare.

| Où | Ce que dit la prose | Ce que disent les artefacts |
| --- | --- | --- |
| 4.5.1 §3.6.1, ligne `Gender` | Attribue `R-EDM-REQ-C124` et `C126` (profil eIDAS1), `C124` et `C125` (profil eIDAS2), au sexe de la **personne physique**. | Ces règles n'ont pour contexte qu'`AuthorizedRepresentative` : aucune ne contraint `sdg:Gender` sous un slot `NaturalPerson`. |
| 4.5.1 §3.6.2, ligne `LegalPersonIdentifier` | Cite `R-EDM-REQ-C050`. | La règle n'existe pas : les identifiants sautent de `C049` à `C051`. |
| 4.5.2 §3.3, ligne `Identifier` sous `IsAbout <<NaturalPerson>>` | Cite `R-EDM-RESP-C027`, `C028` et `C029`. | `C029` n'existe pas : les identifiants sautent de `C028` à `C030`. Les deux autres, elles, sont bien publiées et jugent l'identifiant eIDAS que la réponse recopie de la requête. |
| 4.5.2 §3.3, puce « Additional Metadata for MainEvidence », `sdg:IsConformantTo` | « *A reference to the EvidenceType, including the `EvidenceTypeClassification` identifier and optional `Title` and `Description`…* » — le titre y est donc facultatif. | Aucune assertion ne tranche : `R-EDM-RESP-S030` borne les enfants d'`IsConformantTo` sans en exiger un. Mais la table du même § donne `Title` en `1..n`, et l'[XSD `sdg` 2.0.1](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/xsd/sdg/SDG-GenericMetadataProfile-v2.0.1.xsd) le met en `minOccurs="1"` sous `EvidenceTypeType` comme sous `DataServiceEvidenceTypeType`. **La table et le schéma font foi** : la table est la spécification syntaxique, la prose son résumé. Ne pas confondre avec ce qui est réellement facultatif ici, l'élément `IsConformantTo` lui-même (`0..1`, `minOccurs="0"`) — c'est le conteneur, jamais le titre qu'il porte. |
| 4.5.2 §2.6, « *MainEvidence Requirement* » | « *At least one RegistryObject within the nested rim:RegistryObjectList MUST represent the Main Evidence* », puis, quatre lignes plus bas, « *Exactly one RegistryObject within the Evidence Package MUST be classified as MainEvidence* ». | `R-EDM-RESP-S047` n'exécute que le plancher, `count(…)>0` : un second objet classé `MainEvidence` n'enfreint aucune règle publiée, et le lecteur de réponse n'en consigne aucune. |
| 4.5.2 §2.1 et §2.6, la liste imbriquée | §2.1 : elle « *may be empty if no matching Evidence is available or if the user decides not to use any of them during preview* » ; §2.6 : elle « *MUST contain one or more (1..n) rim:RegistryObject elements* ». | `R-EDM-RESP-S047`, seule assertion qui tire là-dessus, refuse la liste imbriquée vide — le lecteur la consigne donc, malgré le §2.1. |
| 4.5.1 §3.6.3, `sdg:Gender` du représentant, et le message de [`R-EDM-REQ-C126`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-REQ-C.sch) | « *If the 'sdg:Identifier/@schemeID' is set to the value 'eidas', allowed values … are 'Male', 'Female' and 'Unspecified'* » — la phrase ne contraint qu'une **valeur**, et laisse donc l'élément facultatif. | L'assertion porte sur le `sdg:Person` et non sur le `sdg:Gender` : `sdg:Gender=('Male','Female','Unspecified')` est faux quand l'élément est absent, `() = (…)` ne valant jamais vrai. Un représentant identifié sous `eidas` **doit** donc porter un sexe. C'est l'assertion qui est appliquée, comme pour `C042`, dont le message admet `eidas2` et l'assertion non. |
| [`R-EDM-REQ-C091`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-REQ-C.sch), attributs sectoriels du représentant moral | « *MUST be one or more comma-separated values a value of the code list 'Procedures'* » — une règle par `sdg:AttributeValue`. | L'assertion n'est pas exécutable telle quelle au-delà d'un attribut : son `sch:let` lie `$attrval` à **tous** les `sdg:AttributeValue` du slot, et `tokenize()` prend une chaîne unique — deux attributs sectoriels donnent une erreur de type, pas un verdict. La France juge chaque valeur pour elle-même, ce qui coïncide avec l'assertion partout où elle s'exécute. Son jumeau `C081` diffère en plus : il compare la valeur **entière**, `or` étant l'opérateur le plus lâche de XPath, si bien que `T1,T3` l'enfreint là où son message parle de virgules. Ni l'un ni l'autre ne filtre sur l'URI `PowerOfRepresentationScope` que leurs messages nomment : leurs contextes s'arrêtent à `sdg:AttributeValue`. |
| [4.5.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932938), table du §2, ligne `status` | « *Structure: R-EDM-ERR-S005, R-EDM-ERR-S006, R-EDM-ERR-S007* ». | `R-EDM-ERR-S005` n'existe ni dans l'[`EDM-ERR-S.sch`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ERR-S.sch) ni au 4.6, d'aucune des deux étiquettes : les identifiants y sautent de `S004` à `S006`. La même table cite `EDM-ERR-C026` sans son préfixe `R-`. |
| [`R-EDM-ERR-C013`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ERR-C.sch), rôle | Le [4.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932928) la publie `Role FATAL` aux deux étiquettes. | Les deux `.sch` la portent `role='ERROR'` — le seul du corpus, dont toute autre assertion est `FATAL`, `CAUTION` ou `WARNING`. **C'est le rôle du chapitre qui s'applique** : un `.sch` qui contredit le texte qu'il exécute ne tranche pas, il se contredit, et la règle est consignée comme les cinquante-deux autres règles FATAL d'une réponse d'erreur. |
| 4.5.3 §2.1, code de l'`rs:AuthorizationExceptionType` | Le commentaire de l'exemple donne « *(@code 'EDM:ERR:0001')* ». | La prose du même § donne `EDM:ERR:0002`, et la liste [`EDMErrorCodes`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/codelist-include/EDMERRORCODES-CODELIST_code.sch) assortit ce code à ce type. `EdmException::AUTHORIZATION` dit `0002`, et `R-EDM-ERR-C015` exempte ce code-là de la sévérité ordinaire, ce qui n'aurait aucun sens du code de l'erreur d'authentification. |
| [`R-EDM-REQ-S045`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-REQ-S.sch) contre l'XSD `sdg`, enfants du `sdg:DataServiceEvidenceType` | Le schéma donne à `DataServiceEvidenceTypeType`, aux deux étiquettes, un `AccessService`, un `AuthenticationLevelOfAssurance` et autant de `sdg:Note` et de `sdg:EvidenceProviderClassification` qu'on veut — plus, en [1.2.0](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/1.2.5/OOTS-EDM/xsd/sdg/SDG-GenericMetadataProfile-v1.2.0.xsd), l'`EvidenceProviderJurisdictionDetermination`. | La règle n'admet que `sdg:Identifier`, `sdg:EvidenceTypeClassification`, `sdg:Title`, `sdg:Description` et `sdg:DistributedAs`, et **compte** : la somme de ces cinq contre `count(child::*)`. Une requête valide au schéma portant l'un des autres est donc refusée. Le `.sch` fait foi, comme dit plus haut. Conséquence à connaître : les deux libellés que `C092` mesure en plus à la 1.2.5 — `sdg:JurisdictionContext` et `sdg:JurisditionLevel` — n'habitent que sous cette détermination, donc aucune requête que `S045` admet ne les atteint. |
| [4.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935) @ 2.0.1, étape 10-11 | « *presenting a clickable hyperlink, derived from the "PreviewLocation" and "PreviewMethod" as described in section 4 below* » — le chapitre nomme donc encore un slot `PreviewMethod`. | [`R-EDM-ERR-S027` @ 2.0.1](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ERR-S.sch) refuse en `FATAL` tout slot d'une `rs:Exception` autre que trois : `count(rim:Slot[@name!='Timestamp' and @name!= 'PreviewLocation' and @name!='PreviewDescription']) = 0`. La seule autre occurrence du mot dans les `.sch` de cette étiquette est la note de version « *Removed PreviewMethod* ». **C'est le `.sch` qui fait foi** : une `rs:Exception` qui suivrait le chapitre serait refusée. Le comptage des deux pages tranche la bascule que ni l'une ni l'autre n'explique — la [v1.2.3](https://ec.europa.eu/digital-building-blocks/sites/pages/viewpage.action?pageId=920061695) dit `PreviewMethod` neuf fois, `returnurl` quatre fois et `ReturnLocation` jamais ; la 2.0.1 dit `ReturnLocation` quatre fois, `returnurl` jamais et `PreviewMethod` cette seule fois. |
| [4.9 §2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935), étapes 15-17 contre 19-20, l'exception d'une identité qui ne correspond pas | Les étapes 15-17 font envoyer `rs:AuthorizationExceptionType` quand l'identité ré-authentifiée ne correspond pas, sans code ; les étapes 19-20, pour le même contrôle d'usurpation, « *an Exception of type AuthenticationExceptionType, "Failed Authentication", error code EDM:ERR:0001* ». | Aucun artefact ne tranche. La France répond `rs:AuthenticationExceptionType`, `EDM:ERR:0001`, la seule des deux formes à nommer un code, pour une identité discordante comme pour une identification échouée (`EvidenceProvision::PreviewAnswers`). |
| Les deux pages 4.9, nom du slot de description de la prévisualisation | Toutes deux l'appellent `PreviewLocationDescription`, quatre fois chacune, et ne lui donnent jamais d'autre nom. | Aucun `.sch` ne publie ce nom : `R-EDM-ERR-S015`, `S024`, `S027` et `C020` nomment le slot `PreviewDescription`, et `S027` ferme sur ce nom-là la liste des slots admis. **C'est le `.sch` qui fait foi**, le nom d'un slot étant ce qu'un message porte littéralement — un `PreviewLocationDescription` serait refusé comme slot inconnu. |
| [`R-EDM-ERR-S016`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/1.2.5/OOTS-EDM/sch/EDM-ERR-S.sch) contre `S031`, dans la seule 1.2.5 | `S016` est `CAUTION` et dit du slot `PreviewMethod` qu'il « *MAY be present* » : à la lire seule, le slot est facultatif. | `S031`, `FATAL` dans le même fichier, l'exige dès qu'une `PreviewLocation` est là. Les deux ne se contredisent que dans leurs phrases, et l'arbitrage habituel ne tranche pas — les deux sont des assertions du même `.sch` : **c'est `S031` qui fait foi**, une `CAUTION` ne refusant rien. Le slot est donc facultatif sans `PreviewLocation` et obligatoire avec elle. La 2.0 retire les quatre règles de ce slot avec lui. |
| [`R-EDM-ERR-C006`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ERR-C.sch) et [`R-EDM-RESP-C009`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-RESP-C.sch) @ 2.0.1, `sdg:AdminUnitLevel2` de l'agent fournisseur | Leur message dit « *The value of the 'AdminUnitLevel2' CAN be coded using the code list 'Nuts'* » — un verbe qui n'oblige à rien. | Les deux assertions sont `FATAL` et n'admettent que cette liste : `some $code in $NUTS_code satisfies .=$code`. **L'assertion prime son message**, et c'est elle qui est appliquée — `R-EDM-ERR-C006` aux **deux** lignes, le 4.6 la publiant FATAL des deux côtés là où l'`EDM-ERR-C.sch` de la 1.2.5 ne l'exécute pas ([versions_tdd.md](versions_tdd.md#ce-que-la-ligne-dun-message-change-à-ce-que-la-france-en-refuse) dit pourquoi). |
| Le message de [`R-EDM-ebMS-019` @ 2.0.1](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/EDM-ebMS.sch) | « *There must be one eb:Property/@name that uses 'originalSender', one that uses 'finalRecipient' and one that uses 'ExchangeId'.* » — trois propriétés. | L'assertion en compte quatre, `SpecificationId` avec les trois autres : `count(eb:Property[@name='originalSender']) = 1 and count(eb:Property[@name='finalRecipient']) = 1 and count(eb:Property[@name='ExchangeId']) = 1 and count(eb:Property[@name='SpecificationId']) = 1`. **L'assertion prime son message** : c'est elle qui est opposée à tout en-tête 2.0 reçu, et `R-EDM-ebMS-018` compte d'ailleurs, lui, quatre `eb:Property` tout court. |

> [!TIP]
> Cloner le dépôt sur l'étiquette de version (`git clone --depth 1 --branch 2.0.1 https://code.europa.eu/oots/tdd/tdd_chapters.git`) évite de naviguer dans l'interface web pour lire un schéma ou une liste de codes. Seul l'accès au registre d'images `code.europa.eu:4567` est parfois bloqué ; le clone HTTPS, lui, passe.

`tdd_chapters` n'est qu'un projet du groupe [`oots`](https://code.europa.eu/oots), qui héberge aussi les implémentations de la Commission. Elles sont inventoriées dans [implementations_europeennes.md](implementations_europeennes.md), avec le code et les artefacts publiés par les États membres.

## Les valeurs fixes qu'on recherche sans cesse

Rassemblées ici parce qu'elles sont dispersées dans quatre sous-chapitres et qu'on les recherche à chaque fois.

**Les identifiants de requête REST** (chapitres [3.1.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957) et [3.2.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932939)), passés en paramètre `queryId` d'un `GET «base»/rest/search` :

| Service | `queryId` | Paramètres |
| --- | --- | --- |
| EB — exigences d'une démarche | `urn:fdc:oots:eb:ebxml-regrep:queries:requirements-by-procedure-and-jurisdiction` | `procedure-id`, `country-code`, `return-incomplete` (tous facultatifs) |
| EB — types de justificatif pour une exigence | `urn:fdc:oots:eb:ebxml-regrep:queries:evidence-types-by-requirement-and-jurisdiction` | `requirement-id` (obligatoire), `country-code` |
| DSD — fournisseurs pour un type de justificatif | `urn:fdc:oots:dsd:ebxml-regrep:queries:dataservices-by-evidencetype-and-jurisdiction` | `evidence-type-classification` et `country-code` (obligatoires), `specification`, plus les valeurs de classification fournies par l'usager |

**Le gabarit DNS de découverte** des instances (chapitre [3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916)) — un enregistrement NAPTR dont la valeur porte l'URL de base du service :

```
<code-pays>.<eb|dsd>.v<majeure>.cs.<acc|prod>.oots.tech.ec.europa.eu
```

> [!IMPORTANT]
> **L'URL de base ne se déduit pas du gabarit, elle se résout.** En production l'enregistrement rend `https://query.cs.oots.tech.ec.europa.eu/<eb|dsd>/`, qui ne porte aucun segment `prod` ; en acceptation, `https://query.cs.acc.oots.tech.ec.europa.eu/<eb|dsd>/`. Le segment du service est dans l'enregistrement, pas ajouté par l'appelant. Les enregistrements ne sont pas génériques : `v9`, ou un code pays inexistant, ne résolvent rien.

**Les valeurs figées des messages** (chapitres [4.5.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932961) et [4.7.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932953)) :

| Où | Valeur |
| --- | --- |
| `query:ResponseOption/@returnType` | `LeafClassWithRepositoryItem` |
| `query:Query/@queryDefinition` | `DocumentQuery` |
| `eb:Service` (et son `type`) | `QueryManager`, type `urn:oasis:names:tc:ebcore:ebrs:ebms:binding:1.0` |
| `eb:Action` | `ExecuteQueryRequest`, `ExecuteQueryResponse`, `ExceptionResponse` |
| `eb:Role` des deux parties | `http://sdg.europa.eu/edelivery/gateway` |
| Type MIME du corps RegRep | `application/x-ebrs+xml` |
| Schéma de classification de l'empaquetage | `urn:fdc:oots:classification:edm` |

**Les en-têtes de l'interface commune** (chapitre [3.6.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932954)), que les deux services partagent :

| En-tête | Valeur |
| --- | --- |
| `Accept` (obligatoire) | `application/x-ebrs+xml` |
| `Accept-Version` | `oots-cs:v2.0` — sans lui, la réponse revient à la forme v1.0, sans slot `SpecificationIdentifier` ; `oots-cs:v1.2` en repli, une fois, à l'instance qui refuse la 2.0 par `EB:ERR:0003` ou `DSD:ERR:0003` ([versions_tdd.md](versions_tdd.md#la-version-de-linterface-des-annuaires)) |
| `oots-response-sig` (en réponse) | la signature JWS détachée, dont le contenu signé est l'en-tête `digest` |

> [!IMPORTANT]
> **Le code HTTP ne dit rien** : succès comme refus arrivent en `200`, et la spécification impose de lire le corps quel que soit le code. Ce qui tranche est `query:QueryResponse/@status`, et un refus se nomme dans le `code` de son `rs:Exception`.

Les préfixes d'URI du Semantic Repository suivent tous la même forme, `https://sr.oots.tech.ec.europa.eu/<famille>/…` : `requirements/`, `evidencetypeclassifications/<pays>/`, `datamodels/`, `codelists/`. **L'environnement d'acceptation, lui, emploie `sr.acc.oots.tech.ec.europa.eu`** : un identifiant relevé sur l'un ne vaut pas sur l'autre.

> [!IMPORTANT]
> En v2.0, le préfixe des modèles de données est `datamodels/` ; la v1.0 employait `distributions/`. Une entrée DSD lue en v1.0 et réutilisée en v2.0 doit être réécrite.
